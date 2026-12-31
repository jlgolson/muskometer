import Foundation

enum GainSummaryFormatter {
    static func todaysGainLossLabel(for amount: Double) -> String {
        if amount > 0 { return "Today's Gain" }
        if amount < 0 { return "Today's Loss" }
        return "Today's Gain/Loss"
    }

    /// Section title above the day’s paper P&L: “Combined today” only when multiple holdings.
    static func todaySectionTitle(holdingCount: Int) -> String {
        holdingCount > 1 ? "Combined today" : "Today"
    }

    static func paperChangeLabel(for amount: Double) -> String {
        if amount > 0 { return "Paper gain" }
        if amount < 0 { return "Paper loss" }
        return "Paper gain/loss"
    }

    static func format(
        _ snapshot: GainsSnapshot,
        profile: TrackedPersonProfile,
        parity: MergerParityPresentation? = nil,
        isStale: Bool = false
    ) -> String {
        let combined = CurrencyFormatter.formatCurrency(snapshot.combinedPaperGain)
        let percent = CurrencyFormatter.formatPercent(snapshot.combinedPercentChange)
        var text = "Muskometer — \(profile.displayName)"
        if snapshot.holdings.count == 1, let holding = snapshot.holdings.first {
            text += " (\(holding.symbol))"
        }
        text += " · \(paperChangeLabel(for: snapshot.combinedPaperGain)) \(combined) (\(percent))"

        if snapshot.holdings.count > 1 {
            text += "\n" + snapshot.holdings
                .map { "\($0.symbol) \(CurrencyFormatter.formatCurrency($0.paperGain))" }
                .joined(separator: " / ")
        }
        if let parity {
            text += "\nIf Tesla had SpaceX's market cap, TSLA would be \(CurrencyFormatter.formatPrice(parity.impliedTSLAPrice))"
        }
        text += isStale ? "\nStale quotes · " : "\n"
        text += MarketStatusFormatter.quoteAsOfLabel(for: snapshot)
            ?? MarketStatusFormatter.asOfLiveLabel(date: snapshot.lastUpdated)
        return text
    }
}
