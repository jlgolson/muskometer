import SwiftUI

/// Branded share card rendered to PNG for pasting into Messages and other apps.
struct ShareCardView: View {
    let snapshot: GainsSnapshot
    let profile: TrackedPersonProfile
    var intradaySamples: [GainSample] = []
    var parity: MergerParityPresentation? = nil
    var isStale = false

    private let background = Color(red: 0.09, green: 0.09, blue: 0.1)
    private let surface = Color(red: 0.14, green: 0.14, blue: 0.16)
    private let muted = Color(red: 0.71, green: 0.73, blue: 0.79)
    private let accentSurface = Color(red: 0.16, green: 0.22, blue: 0.36)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            ownershipBlock
            combinedBlock
            if let parity {
                parityBlock(parity)
            }
            holdingsBlock
            footer
        }
        .padding(20)
        .frame(width: 360, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(background)
        }
        .foregroundStyle(.white)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Muskometer")
                .font(.system(size: 22, weight: .bold, design: .rounded))

            Text(profile.displayName)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(muted)
        }
    }

    private var ownershipBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(profile.possessiveName) Ownership")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(muted)

            Text(CurrencyFormatter.formatMarketValue(snapshot.combinedMarketValue))
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var combinedBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot.holdings.count > 1 ? "Combined change since previous close" : "Change since previous close")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(muted)

            Text(CurrencyFormatter.formatCurrency(snapshot.combinedPaperGain))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(gainColor(for: snapshot.combinedPaperGain))

            Text(CurrencyFormatter.formatPercent(snapshot.combinedPercentChange))
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(gainColor(for: snapshot.combinedPaperGain))

            HStack(spacing: 6) {
                if isStale {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("Stale quotes")
                } else {
                    Circle()
                        .fill(snapshot.isQuotable ? gainPositive : muted)
                        .frame(width: 6, height: 6)
                    Text(MarketStatusFormatter.sessionStatusLabel(for: snapshot.tradingSession))
                }
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(isStale ? Color.yellow : muted)

            if !intradaySamples.isEmpty {
                GainSparklineView(samples: intradaySamples)
                    .environment(\.colorScheme, .dark)
                    .padding(.top, 4)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(accentSurface)
        }
    }

    private func parityBlock(_ presentation: MergerParityPresentation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("If Tesla had SpaceX's market cap")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(muted)

            Text(CurrencyFormatter.formatPrice(presentation.impliedTSLAPrice))
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()

            Text(
                "SPCX \(CurrencyFormatter.formatMarketValue(presentation.spcxMarketCap)) · TSLA \(CurrencyFormatter.formatMarketValue(presentation.tslaMarketCap))"
            )
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var holdingsBlock: some View {
        VStack(spacing: 10) {
            ForEach(snapshot.holdings) { holding in
                holdingRow(holding)
            }
        }
    }

    private func holdingRow(_ holding: HoldingGain) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(holding.symbol)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text("\(CurrencyFormatter.formatShareCount(holding.shareCount)) \(holding.optionCount > 0 ? "shares + options" : "shares")")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(muted)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(CurrencyFormatter.formatPrice(holding.quote.currentPrice))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text(CurrencyFormatter.formatPercent(holding.percentChange))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(gainColor(for: holding.percentChange))
                }
            }

            metricRow(
                label: "\(profile.possessiveName) Stake",
                value: CurrencyFormatter.formatMarketValue(holding.marketValue)
            )

            metricRow(
                label: GainSummaryFormatter.paperChangeLabel(for: holding.paperGain),
                value: CurrencyFormatter.formatCurrency(holding.paperGain),
                valueColor: gainColor(for: holding.paperGain)
            )
        }
        .padding(12)
        .background(cardBackground)
    }

    private func metricRow(label: String, value: String, valueColor: Color = .white) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(muted)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(valueColor)
        }
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("muskometer.org")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.45, green: 0.62, blue: 1.0))

            Spacer(minLength: 8)

            Text(footerAsOfText)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(muted)
                .multilineTextAlignment(.trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footerAsOfText: String {
        MarketStatusFormatter.quoteAsOfLabel(for: snapshot)
            ?? MarketStatusFormatter.asOfLiveLabel(date: snapshot.lastUpdated)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(surface)
    }

    private var gainPositive: Color {
        Color(red: 0.298, green: 0.878, blue: 0.420)
    }

    private var gainNegative: Color {
        Color(red: 1, green: 0.52, blue: 0.52)
    }

    private func gainColor(for amount: Double) -> Color {
        if amount > 0 { return gainPositive }
        if amount < 0 { return gainNegative }
        return .white
    }
}
