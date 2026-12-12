import Foundation

struct HoldingsSyncResult: Sendable {
    let sharesBySymbol: [String: Int64]
    let syncedAt: Date
    let sourceDescription: String
    let asOfBySymbol: [String: String]
    let checkedAt: Int64?
    let optionShares: [String: Int64]

    init(sharesBySymbol: [String: Int64], syncedAt: Date, sourceDescription: String, asOfBySymbol: [String: String] = [:], checkedAt: Int64? = nil, optionShares: [String: Int64] = [:]) {
        self.sharesBySymbol = sharesBySymbol
        self.syncedAt = syncedAt
        self.sourceDescription = sourceDescription
        self.asOfBySymbol = asOfBySymbol
        self.checkedAt = checkedAt
        self.optionShares = optionShares
    }
}

enum HoldingsSyncError: LocalizedError {
    case invalidResponse
    case noFilingsFound(personName: String)
    case networkError(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Could not parse SEC EDGAR response."
        case .noFilingsFound(let personName):
            return "No recent Form 4 filings found for \(personName)."
        case .networkError(let underlying):
            return underlying.localizedDescription
        }
    }
}

protocol HoldingsSyncServiceProtocol: Sendable {
    func syncHoldings() async throws -> HoldingsSyncResult
}

#if !SEC_TOOL
struct PublishedHoldingsService: HoldingsSyncServiceProtocol {
    let profile: TrackedPersonProfile
    let force: Bool
    var store = HoldingsFeedStore.shared

    func syncHoldings() async throws -> HoldingsSyncResult {
        let entry = try await store.position(for: profile, force: force)
        let dates = entry.asOf.keys.sorted().map { "\($0) \(entry.asOf[$0]!)" }.joined(separator: " · ")
        let checked = Date(timeIntervalSince1970: Double(entry.checkedAt))
        let source = "\(entry.source) · \(dates) · Checked \(checked.formatted(date: .abbreviated, time: .omitted))"
        return HoldingsSyncResult(sharesBySymbol: entry.shares, syncedAt: .now, sourceDescription: source,
                                  asOfBySymbol: entry.asOf, checkedAt: entry.checkedAt, optionShares: entry.optionShares ?? [:])
    }
}

/// Company totals are optional and come from the same validated file.
struct PublishedOutstandingService: IssuerOutstandingSyncServiceProtocol {
    func fetchOutstanding(for specs: [TrackedHoldingSpec]) async -> [String: IssuerOutstandingFact] {
        let symbols = Set(specs.map(\.symbol))
        guard let feed = await HoldingsFeedStore.shared.cached else { return [:] }
        return feed.outstanding.filter { symbols.contains($0.key) }.mapValues {
            IssuerOutstandingFact(shares: $0.shares, periodEnd: $0.periodEnd, filed: $0.filed)
        }
    }
}
#endif
