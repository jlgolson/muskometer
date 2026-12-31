import SwiftUI

struct StockRowView: View {
    let holding: HoldingGain
    var possessiveName = "Elon's"
    var showsLiveQuote = true
    var animateValues = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(holding.symbol)
                        .font(.system(.headline, design: .rounded, weight: .semibold))

                    Text("\(CurrencyFormatter.formatShareCount(holding.shareCount)) \(holding.optionCount > 0 ? "shares + options" : "shares")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    priceText(CurrencyFormatter.formatPrice(holding.quote.currentPrice))
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .monospacedDigit()

                    percentText(CurrencyFormatter.formatPercent(holding.percentChange))
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(percentColor)
                }
            }

            metricRow(label: "\(possessiveName) Stake", value: CurrencyFormatter.formatMarketValue(holding.marketValue))

            HStack {
                Text(showsLiveQuote ? GainSummaryFormatter.todaysGainLossLabel(for: holding.paperGain)
                                    : GainSummaryFormatter.paperChangeLabel(for: holding.paperGain))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                gainText(CurrencyFormatter.formatCurrency(holding.paperGain))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(gainColor)
            }
        }
        .padding(12)
        .muskometerGlassCard(cornerRadius: MuskometerGlass.compactCornerRadius)
    }

    @ViewBuilder
    private func priceText(_ text: String) -> some View {
        if animateValues {
            Text(text)
                .contentTransition(.numericText())
                .animation(.smooth(duration: 0.25), value: holding.quote.currentPrice)
        } else {
            Text(text)
        }
    }

    @ViewBuilder
    private func percentText(_ text: String) -> some View {
        if animateValues {
            Text(text)
                .contentTransition(.numericText())
                .animation(.smooth(duration: 0.25), value: holding.percentChange)
        } else {
            Text(text)
        }
    }

    @ViewBuilder
    private func gainText(_ text: String) -> some View {
        if animateValues {
            Text(text)
                .contentTransition(.numericText())
                .animation(.smooth(duration: 0.25), value: holding.paperGain)
        } else {
            Text(text)
        }
    }

    private func metricRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .monospacedDigit()
        }
    }

    private var gainColor: Color {
        if holding.paperGain > 0 {
            return Color("GainPositive")
        }
        if holding.paperGain < 0 {
            return Color("GainNegative")
        }
        return .primary
    }

    private var percentColor: Color {
        if holding.percentChange > 0 {
            return Color("GainPositive")
        }
        if holding.percentChange < 0 {
            return Color("GainNegative")
        }
        return .secondary
    }
}
