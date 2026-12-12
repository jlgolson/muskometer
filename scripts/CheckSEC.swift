import Foundation

/// EDGAR requires contact information even when run outside an app bundle.
enum AppVersion { static let short = "1.0" }

@main
struct CheckSEC {
    static func main() async {
        do {
            if CommandLine.arguments.dropFirst().first == "--validate" {
                let files = CommandLine.arguments.dropFirst(2)
                var prior: HoldingsFeed?
                for file in files {
                    prior = try HoldingsFeed.decode(Data(contentsOf: URL(fileURLWithPath: file)), previous: prior)
                }
                guard prior != nil else { throw HoldingsFeed.Failure.invalid }
                return
            }

            let profile = TrackedPersonProfile.musk
            let result = try await SECHoldingsSyncService(profile: profile).syncHoldings()
            guard Set(result.sharesBySymbol.keys) == profile.expectedSymbols else {
                throw HoldingsFeed.Failure.invalid
            }
            let facts = await IssuerOutstandingSyncService().fetchOutstanding(for: profile.holdingSpecs)
            let position = HoldingsFeed.Position(shares: result.sharesBySymbol, asOf: result.asOfBySymbol,
                                                 source: "Form 4", checkedAt: Int64(Date.now.timeIntervalSince1970),
                                                 optionShares: result.optionShares)
            let feed = HoldingsFeed(version: HoldingsFeed.currentVersion, generatedAt: position.checkedAt, people: [profile.id: position],
                                    outstanding: facts.mapValues {
                HoldingsFeed.Outstanding(shares: $0.shares, periodEnd: $0.periodEnd, filed: $0.filed)
            })
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            FileHandle.standardOutput.write(try encoder.encode(feed))
            print()
        } catch {
            FileHandle.standardError.write(Data("SEC check failed. \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
