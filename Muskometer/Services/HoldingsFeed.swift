import Foundation

/// Shared by the publisher, app and standalone widget. Only numeric holdings
/// cross the trust boundary. Names, tickers, ordering and URLs stay local.
struct HoldingsFeed: Codable, Sendable {
    struct Position: Codable, Sendable {
        let shares: [String: Int64]
        let asOf: [String: String]
        let source: String
        let checkedAt: Int64
        // Already included in shares. Zero means the grant was fully exercised.
        var optionShares: [String: Int64]? = nil
    }
    struct Outstanding: Codable, Sendable {
        let shares: Int64
        let periodEnd: String
        let filed: String
    }

    // Require separate Alphabet quotes and a verified option breakdown.
    static let currentVersion = 3
    let version: Int
    let generatedAt: Int64
    let people: [String: Position]
    let outstanding: [String: Outstanding]
    static let sizeLimit = 32_768

    enum Failure: LocalizedError {
        case invalid, stale
        var errorDescription: String? {
            switch self {
            case .invalid: "Couldn’t verify the holdings file. Previous counts kept."
            case .stale: "The holdings file is out of date. Previous counts kept."
            }
        }
    }

    static func decode(_ data: Data, previous: HoldingsFeed? = nil, now: Date = .now) throws -> HoldingsFeed {
        guard data.count <= sizeLimit, let feed = try? JSONDecoder().decode(Self.self, from: data),
              feed.version == currentVersion, feed.generatedAt >= (previous?.generatedAt ?? 0),
              feed.generatedAt <= Int64(now.timeIntervalSince1970) + 900,
              Set(feed.people.keys) == Set(TrackedPersonProfile.registry.map(\.id)),
              Set(feed.outstanding.keys).isSubset(of: TrackedPersonProfile.musk.expectedSymbols)
        else { throw Failure.invalid }

        let day = Date.ISO8601FormatStyle().year().month().day()
        func valid(_ value: String, through timestamp: Int64) -> Bool {
            guard let date = try? day.parse(value) else { return false }
            return day.format(date) == value && date.timeIntervalSince1970 <= Double(timestamp)
        }
        for profile in TrackedPersonProfile.registry {
            let old = previous?.people[profile.id]
            guard let entry = feed.people[profile.id],
                  entry.checkedAt >= (old?.checkedAt ?? 0), entry.checkedAt <= feed.generatedAt,
                  Set(entry.shares.keys) == profile.expectedSymbols, Set(entry.asOf.keys) == profile.expectedSymbols,
                  ["Form 4", "Form 3", "Form 5", "Estimate", "Proxy", "Schedule 13G/A", "Schedule 13G"].contains(entry.source),
                  entry.shares.values.allSatisfy({ (0...100_000_000_000).contains($0) })
            else { throw Failure.invalid }
            let grants = profile.holdingSpecs.filter { $0.defaultOptionCount > 0 }
            let optionShares = entry.optionShares ?? [:]
            guard Set(optionShares.keys) == Set(grants.map(\.symbol)) else { throw Failure.invalid }
            for spec in grants {
                guard let units = optionShares[spec.symbol], let total = entry.shares[spec.symbol],
                      units >= 0, units <= total, units <= spec.defaultOptionCount else { throw Failure.invalid }
            }
            for (symbol, date) in entry.asOf {
                guard valid(date, through: entry.checkedAt), date >= (old?.asOf[symbol] ?? "") else {
                    throw Failure.invalid
                }
            }
        }
        for fact in feed.outstanding.values {
            guard (1...100_000_000_000).contains(fact.shares), fact.periodEnd <= fact.filed,
                  valid(fact.periodEnd, through: feed.generatedAt), valid(fact.filed, through: feed.generatedAt)
            else { throw Failure.invalid }
        }
        return feed
    }
}

#if !SEC_TOOL
/// One bounded last-good document per sandbox, independent of the selected
/// person. Concurrent widget instances share one request.
actor HoldingsFeedStore {
    static let shared = HoldingsFeedStore()
    static let url = URL(string: "https://raw.githubusercontent.com/jlgolson/muskometer/holdings-data/holdings.json")!
    private static let cacheKey = "holdingsFeed.v3"
    private static let attemptKey = "holdingsFeedAttempt.v3"
    private let defaults: UserDefaults
    private let download: @Sendable () async throws -> Data
    private(set) var cached: HoldingsFeed?
    private var inFlight: Task<HoldingsFeed, Error>?

    init(defaults: UserDefaults = .standard,
         download: @escaping @Sendable () async throws -> Data = { try await HoldingsFeedStore.fetch() }) {
        defaults.removeObject(forKey: "holdingsFeed.v2")
        defaults.removeObject(forKey: "holdingsFeedAttempt.v2")
        defaults.removeObject(forKey: "holdingsFeed.v1")
        defaults.removeObject(forKey: "holdingsFeedAttempt.v1")
        self.defaults = defaults
        self.download = download
        cached = defaults.data(forKey: Self.cacheKey).flatMap { try? HoldingsFeed.decode($0) }
    }

    func position(for profile: TrackedPersonProfile, force: Bool = false, now: Date = .now) async throws -> HoldingsFeed.Position {
        let last = defaults.double(forKey: Self.attemptKey)
        let elapsed = now.timeIntervalSince1970 - last
        let feed: HoldingsFeed
        if let inFlight {
            feed = try await inFlight.value
        } else if !force, (0..<86_400).contains(elapsed) {
            guard let cached else { throw HoldingsFeed.Failure.invalid }
            feed = cached
        } else {
            defaults.set(now.timeIntervalSince1970, forKey: Self.attemptKey)
            let request = Task { [download, cached] in
                let data = try await download()
                let updated = try HoldingsFeed.decode(data, previous: cached, now: now)
                guard now.timeIntervalSince1970 - Double(updated.generatedAt) < 7 * 86_400 else {
                    throw HoldingsFeed.Failure.stale
                }
                self.defaults.set(data, forKey: Self.cacheKey)
                self.cached = updated
                return updated
            }
            inFlight = request
            defer { inFlight = nil }
            feed = try await request.value
        }
        guard let entry = feed.people[profile.id],
              entry.checkedAt == feed.generatedAt,
              now.timeIntervalSince1970 - Double(entry.checkedAt) < 7 * 86_400 else {
            throw HoldingsFeed.Failure.stale
        }
        return entry
    }

    private static func fetch() async throws -> Data {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        let (bytes, response) = try await MuskometerNetworking.ephemeralSession.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url,
              http.expectedContentLength <= HoldingsFeed.sizeLimit else {
            bytes.task.cancel()
            throw HoldingsFeed.Failure.invalid
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < HoldingsFeed.sizeLimit else {
                bytes.task.cancel()
                throw HoldingsFeed.Failure.invalid
            }
            data.append(byte)
        }
        return data
    }
}
#endif
