import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Per-person catalog mirrored into the App Group for WidgetKit.
/// Widgets pick a person via Edit Widget; the menu bar selection stays independent.
struct WidgetCatalog: Codable, Equatable, Sendable {
    var people: [String: WidgetPersonPayload]
    /// Last person shown in the menu bar (informational only; widgets do not follow this).
    var menuletPersonID: String
    var publishedAt: Date

    static let empty = WidgetCatalog(people: [:], menuletPersonID: "musk", publishedAt: .distantPast)
}

struct WidgetPersonPayload: Codable, Equatable, Sendable {
    var personID: String
    var displayName: String
    var possessiveName: String
    var tagline: String
    var holdings: [WidgetHoldingSpec]
    var snapshot: WidgetSnapshotPayload?
    /// Full-density intraday samples (Yahoo 5m / live appends), capped like the menu bar store (400).
    var sparklineSamples: [GainSample]
    var manualHoldings: Bool? = nil
    var holdingsCheckedAt: Int64? = nil
    var ownershipBasis: Int? = HoldingsFeed.currentVersion

    mutating func updateHoldings(from entry: HoldingsFeed.Position?) {
        guard manualHoldings != true else { return }
        let profile = TrackedPersonProfile.profile(for: personID)
        if ownershipBasis != HoldingsFeed.currentVersion,
           let old = profile.priorInclusiveShares, holdings.first?.shareCount == old {
            holdings = profile.widgetDefaults
            holdingsCheckedAt = nil
            snapshot = nil
            sparklineSamples = []
        }
        ownershipBasis = HoldingsFeed.currentVersion
        if let entry {
            guard entry.checkedAt > (holdingsCheckedAt ?? 0) else { return }
            holdingsCheckedAt = entry.checkedAt
        }
        var revised = holdings
        for index in revised.indices {
            let symbol = revised[index].symbol
            if let count = entry?.shares[symbol] {
                revised[index].shareCount = count
                revised[index].optionCount = entry?.optionShares?[symbol] ?? 0
            } else if manualHoldings == nil, personID == "musk" {
                // An old App Group catalog can outlive the gross award policy.
                let count = revised[index].shareCount
                revised[index].shareCount = symbol == "TSLA" ? TSLAHoldings.migrateStoredShareCount(count)
                    : SPCXHoldings.migrateStoredShareCount(count)
            }
        }
        guard revised != holdings else { return }
        holdings = revised
        snapshot = nil
        sparklineSamples = []
    }

    static let placeholder = WidgetPersonPayload(
        personID: "musk",
        displayName: "Elon Musk",
        possessiveName: "Elon's",
        tagline: "What's Elon up to today?",
        holdings: TrackedPersonProfile.musk.widgetDefaults,
        snapshot: WidgetSnapshotPayload(
            combinedPaperGain: 1_200_000_000,
            combinedPercentChange: 1.8,
            combinedMarketValue: 650_000_000_000,
            lastUpdated: .now,
            isQuotable: true,
            lines: [
                WidgetHoldingLine(symbol: "TSLA", displayName: "Tesla", paperGain: 800_000_000, percentChange: 2.1),
                WidgetHoldingLine(symbol: "SPCX", displayName: "SpaceX", paperGain: 400_000_000, percentChange: 1.2)
            ]
        ),
        sparklineSamples: densePlaceholderSparklineSamples
    )

    /// ~5m spacing across a regular session so Widget Gallery previews match menulet density.
    private static var densePlaceholderSparklineSamples: [GainSample] {
        let start = Date.now.addingTimeInterval(-6.5 * 60 * 60)
        let count = 78
        return (0..<count).map { index in
            let t = Double(index) / Double(count - 1)
            let wave = sin(t * .pi * 2.4) * 0.15 + t
            return GainSample(
                timestamp: start.addingTimeInterval(Double(index) * 5 * 60),
                combinedPaperGain: wave * 1_200_000_000
            )
        }
    }
}

struct WidgetHoldingSpec: Codable, Equatable, Sendable {
    var symbol: String
    var displayName: String
    var shareCount: Int64
    var optionCount: Int64? = nil
}

extension TrackedPersonProfile {
    var widgetDefaults: [WidgetHoldingSpec] {
        holdingSpecs.map {
            WidgetHoldingSpec(symbol: $0.symbol, displayName: $0.displayName, shareCount: $0.defaultShareCount, optionCount: $0.defaultOptionCount)
        }
    }
}

struct WidgetHoldingLine: Codable, Equatable, Sendable {
    var symbol: String
    var displayName: String
    var paperGain: Double
    var percentChange: Double
}

struct WidgetSnapshotPayload: Codable, Equatable, Sendable {
    var combinedPaperGain: Double
    var combinedPercentChange: Double
    var combinedMarketValue: Double
    var lastUpdated: Date
    var isQuotable: Bool
    var lines: [WidgetHoldingLine]
}

/// Legacy single-person payload, retired after the app publishes a file.
struct WidgetSharedPayload: Codable, Equatable, Sendable {
    var personID: String
    var displayName: String
    var possessiveName: String
    var tagline: String
    var holdings: [WidgetHoldingSpec]
    var snapshot: WidgetSnapshotPayload?
    var sparklineSamples: [GainSample]
    var publishedAt: Date
}

enum WidgetBridge {
    static let catalogKey = "widgetCatalog"
    static let legacyPayloadKey = "widgetSharedPayload"
    /// Current AppIntent-configurable widget. Bumped from `MuskometerTodayWidget`
    /// so macOS treats pre–AppIntent / pre-density Desktop instances as obsolete
    /// (those still showed “Open Muskometer for today’s chart” with no Edit Widget).
    static let kind = "MuskometerTodayWidget.person"
    /// Match `IntradayGainSampleStore.maxSampleCount` — never downsample below the menu bar.
    static let maxSparklineSamples = 400

    private struct SavedSnapshot: Codable {
        let personID: String
        let ownershipBasis: Int
        let holdings: [WidgetHoldingSpec]
        let snapshot: WidgetSnapshotPayload
    }

    /// A standalone widget has no app catalog to fall back to. Keep one total
    /// and its breakdown per person in the extension sandbox, never a chart.
    /// Serialize updates because multiple sizes can finish out of order.
    @MainActor
    static func standaloneSnapshot(
        for person: WidgetPersonPayload,
        refreshed: WidgetSnapshotPayload?,
        crossedSession: Bool = false,
        defaults: UserDefaults = .standard
    ) -> WidgetSnapshotPayload? {
        // A quote can succeed just before the chart request crosses the
        // open or close. Show that observation without caching it as final.
        if crossedSession, let refreshed { return refreshed }
        guard person.ownershipBasis == HoldingsFeed.currentVersion,
              let profile = TrackedPersonProfile.registry.first(where: { $0.id == person.personID }),
              profile.holdingSpecs.map(\.symbol) == person.holdings.map(\.symbol) else { return refreshed }
        let key = "widgetSnapshot.\(profile.id)"
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode(SavedSnapshot.self, from: data),
           saved.personID == profile.id, saved.ownershipBasis == HoldingsFeed.currentVersion {
            guard let refreshed else {
                guard saved.holdings == person.holdings,
                      saved.snapshot.lines.map(\.symbol) == person.holdings.map(\.symbol) else { return nil }
                return saved.snapshot
            }
            // A delayed request using old counts must not evict newer data.
            if saved.snapshot.lastUpdated > refreshed.lastUpdated { return refreshed }
        }
        guard let refreshed, refreshed.lines.map(\.symbol) == person.holdings.map(\.symbol) else { return nil }
        let saved = SavedSnapshot(personID: profile.id, ownershipBasis: HoldingsFeed.currentVersion,
                                  holdings: person.holdings, snapshot: refreshed)
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: key)
        }
        return refreshed
    }

    static func loadCatalog(group: AppGroup? = AppGroup.shared) -> WidgetCatalog {
        guard let group else { return .empty }
        let decoder = JSONDecoder()
        let file = (try? Data(contentsOf: group.catalogURL)).flatMap {
            try? decoder.decode(WidgetCatalog.self, from: $0)
        }
        // Older builds could fall back to suite-only writes while a stale file still existed.
        if let data = group.legacyDefaults?.data(forKey: catalogKey),
           let previous = try? decoder.decode(WidgetCatalog.self, from: data) {
            if let file, file.publishedAt >= previous.publishedAt { return file }
            return previous
        }
        if let file { return file }
        if let data = group.legacyDefaults?.data(forKey: legacyPayloadKey),
           let legacy = try? decoder.decode(WidgetSharedPayload.self, from: data) {
            let person = WidgetPersonPayload(
                personID: legacy.personID,
                displayName: legacy.displayName,
                possessiveName: legacy.possessiveName,
                tagline: legacy.tagline,
                holdings: legacy.holdings,
                snapshot: legacy.snapshot,
                sparklineSamples: Array(legacy.sparklineSamples.suffix(maxSparklineSamples))
            )
            return WidgetCatalog(
                people: [legacy.personID: person],
                menuletPersonID: legacy.personID,
                publishedAt: legacy.publishedAt
            )
        }
        return .empty
    }

    static func personPayload(
        id: String,
        expectedSymbols: Set<String>,
        group: AppGroup? = AppGroup.shared
    ) -> WidgetPersonPayload? {
        // A decodable catalog can still contain another person's holdings or duplicate
        // tickers. The chart requires exactly one entry per configured symbol.
        guard var person = loadCatalog(group: group).people[id], person.personID == id,
              !expectedSymbols.isEmpty, person.holdings.count == expectedSymbols.count,
              Set(person.holdings.map(\.symbol)) == expectedSymbols,
              person.holdings.allSatisfy({ $0.shareCount >= 0 && (0...$0.shareCount).contains($0.optionCount ?? 0) }) else { return nil }
        if person.ownershipBasis != HoldingsFeed.currentVersion {
            let profile = TrackedPersonProfile.profile(for: id)
            for index in person.holdings.indices {
                let holding = person.holdings[index]
                guard let spec = profile.holdingSpecs.first(where: { $0.symbol == holding.symbol }),
                      spec.defaultOptionCount > 0 else { continue }
                person.holdings[index].optionCount = holding.shareCount == spec.defaultShareCount ? spec.defaultOptionCount : 0
                person.snapshot = nil
                person.sparklineSamples = []
            }
        }
        if let snapshot = person.snapshot,
           snapshot.lines.count != expectedSymbols.count || Set(snapshot.lines.map(\.symbol)) != expectedSymbols {
            person.snapshot = nil
        }
        return person
    }

    /// Publishes every tracked person (holdings + full sparkline) so each widget instance can pick independently.
    @discardableResult
    static func publishCatalog(
        people: [WidgetPersonPayload],
        menuletPersonID: String,
        invalidatingSnapshotsFor invalidatedIDs: Set<String> = [],
        group: AppGroup? = AppGroup.shared,
        reloadTimelines: Bool = true
    ) -> Bool {
        guard let group else { return false }
        // Startup and person switches can publish before the first quote arrives.
        // A saved total is useful offline only for the same person and exact holdings.
        let previous = loadCatalog(group: group).people
        var map: [String: WidgetPersonPayload] = [:]
        for var person in people {
            if person.snapshot == nil, !invalidatedIDs.contains(person.personID),
               let saved = previous[person.personID], saved.personID == person.personID,
               saved.holdings == person.holdings {
                person.snapshot = saved.snapshot
            }
            if person.sparklineSamples.count > maxSparklineSamples {
                person.sparklineSamples = Array(person.sparklineSamples.suffix(maxSparklineSamples))
            }
            map[person.personID] = person
        }
        let catalog = WidgetCatalog(
            people: map,
            menuletPersonID: menuletPersonID,
            publishedAt: .now
        )
        guard let data = try? JSONEncoder().encode(catalog),
              group.writeCatalogData(data) else { return false }

        // A failed write must leave both the last usable catalog and its migration path intact.
        if let defaults = group.legacyDefaults {
            for key in [catalogKey, legacyPayloadKey] where defaults.object(forKey: key) != nil {
                defaults.removeObject(forKey: key)
            }
        }
        #if canImport(WidgetKit)
        if reloadTimelines {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
        #endif
        return true
    }

    static func todaysSparklineSamples(from samples: [GainSample], now: Date = .now) -> [GainSample] {
        guard !samples.isEmpty, let day = easternCalendar().dateInterval(of: .day, for: now) else {
            return []
        }
        return Array(samples.filter { $0.timestamp >= day.start && $0.timestamp < day.end }
            .suffix(maxSparklineSamples))
    }

    static func easternCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = EasternTimeZone.americaNewYork
        return calendar
    }

    static func snapshot(
        from quotes: [StockQuote],
        holdings: [WidgetHoldingSpec],
        at date: Date,
        session: TradingSession
    ) -> WidgetSnapshotPayload? {
        let quoteBySymbol = Dictionary(quotes.map { ($0.symbol, $0) }, uniquingKeysWith: { _, newer in newer })
        var lines: [WidgetHoldingLine] = []
        lines.reserveCapacity(holdings.count)
        var combinedGain = 0.0
        var priorCloseValue = 0.0
        var marketValue = 0.0

        for holding in holdings {
            guard let quote = quoteBySymbol[holding.symbol] else { return nil }
            let valuation = HoldingValuation(symbol: holding.symbol, shareCount: holding.shareCount,
                                             optionCount: holding.optionCount ?? 0)
            let gain = valuation.gain(from: quote.previousClose, to: quote.currentPrice)
            let prior = valuation.value(at: quote.previousClose)
            combinedGain += gain
            priorCloseValue += prior
            marketValue += valuation.value(at: quote.currentPrice)
            lines.append(
                WidgetHoldingLine(
                    symbol: holding.symbol,
                    displayName: holding.displayName,
                    paperGain: gain,
                    percentChange: prior > 0 ? gain / prior * 100 : 0
                )
            )
        }

        let percent = priorCloseValue > 0 ? (combinedGain / priorCloseValue) * 100 : 0
        return WidgetSnapshotPayload(
            combinedPaperGain: combinedGain,
            combinedPercentChange: percent,
            combinedMarketValue: marketValue,
            lastUpdated: date,
            isQuotable: session.isQuotable,
            lines: lines
        )
    }

    static func snapshotPayload(from snap: GainsSnapshot) -> WidgetSnapshotPayload {
        WidgetSnapshotPayload(
            combinedPaperGain: snap.combinedPaperGain,
            combinedPercentChange: snap.combinedPercentChange,
            combinedMarketValue: snap.combinedMarketValue,
            lastUpdated: snap.lastUpdated,
            isQuotable: snap.isQuotable,
            lines: snap.holdings.map {
                WidgetHoldingLine(
                    symbol: $0.symbol,
                    displayName: $0.displayName,
                    paperGain: $0.paperGain,
                    percentChange: $0.percentChange
                )
            }
        )
    }
}
