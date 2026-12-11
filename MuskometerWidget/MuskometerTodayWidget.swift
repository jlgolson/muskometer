import WidgetKit
import SwiftUI
import AppIntents

/// Desktop widget for today’s paper P/L.
///
/// Density follows HIG glanceability:
/// - **systemSmall** — brand + person, P/L dominant
/// - **systemMedium** — person + P/L/percent + full-density sparkline
/// - **systemLarge** — holdings breakdown + dominant day’s sparkline (no scrub / no swing caption)
///
/// Each widget instance picks its own person via Edit Widget (`MuskometerWidgetConfigurationIntent`).
struct MuskometerTodayWidget: Widget {
    let kind = WidgetBridge.kind

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: MuskometerWidgetConfigurationIntent.self,
            provider: MuskometerTimelineProvider()
        ) { entry in
            MuskometerWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetAtmosphereBackground()
                }
        }
        .configurationDisplayName("Today’s Paper P/L")
        .description("Glance today’s paper gain or loss. Control-click the widget → Edit Widget → choose Person (each widget can track someone different).")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct MuskometerTimelineEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPersonPayload
    let isPlaceholder: Bool

    static var placeholder: MuskometerTimelineEntry {
        MuskometerTimelineEntry(date: .now, payload: .placeholder, isPlaceholder: true)
    }
}

struct MuskometerTimelineProvider: AppIntentTimelineProvider {
    typealias Intent = MuskometerWidgetConfigurationIntent

    func placeholder(in context: Context) -> MuskometerTimelineEntry {
        .placeholder
    }

    func snapshot(
        for configuration: MuskometerWidgetConfigurationIntent,
        in context: Context
    ) async -> MuskometerTimelineEntry {
        if context.isPreview {
            return .placeholder
        }
        return await makeEntry(for: configuration.person)
    }

    func timeline(
        for configuration: MuskometerWidgetConfigurationIntent,
        in context: Context
    ) async -> Timeline<MuskometerTimelineEntry> {
        let entry = await makeEntry(for: configuration.person)
        let next = nextRefreshDate(
            after: entry.date,
            quotable: entry.payload.snapshot?.isQuotable == true
        )
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func makeEntry(for person: WidgetPersonOption) async -> MuskometerTimelineEntry {
        var payload = basePayload(for: person)
        let holdings = payload.holdings
        let fallbackSparkline = payload.sparklineSamples

        async let quoteTask: WidgetSnapshotPayload? = refreshSnapshot(holdings: holdings)
        async let sparkTask: [GainSample] = hydrateSparkline(holdings: holdings, fallback: fallbackSparkline)

        let refreshed = await quoteTask
        let sparkline = await sparkTask

        if let refreshed {
            payload.snapshot = refreshed
        }
        payload.sparklineSamples = WidgetBridge.todaysSparklineSamples(
            from: sparkline,
            snapshot: payload.snapshot
        )
        return MuskometerTimelineEntry(date: .now, payload: payload, isPlaceholder: false)
    }

    private func basePayload(for person: WidgetPersonOption) -> WidgetPersonPayload {
        if let stored = WidgetBridge.personPayload(id: person.personID) {
            return stored
        }
        // Defaults when the app hasn’t published this person yet (still refreshable via Yahoo).
        return defaultPayload(for: person)
    }

    private func defaultPayload(for person: WidgetPersonOption) -> WidgetPersonPayload {
        WidgetPersonPayload(
            personID: person.personID,
            displayName: person.displayName,
            possessiveName: person.possessiveName,
            tagline: person.tagline,
            holdings: person.defaultHoldings,
            snapshot: nil,
            sparklineSamples: []
        )
    }

    private func refreshSnapshot(holdings: [WidgetHoldingSpec]) async -> WidgetSnapshotPayload? {
        let symbols = holdings.map(\.symbol)
        guard !symbols.isEmpty else { return nil }
        do {
            let service = YahooFinanceStockPriceService()
            let quotes = try await service.fetchQuotes(for: symbols)
            let now = Date.now
            let session = MarketHoursService().currentSession(at: now)
            return WidgetBridge.snapshot(from: quotes, holdings: holdings, at: now, session: session)
        } catch {
            return nil
        }
    }

    /// Prefer Yahoo 5m day-chart hydration (same path as the menu bar) for full sparkline density.
    private func hydrateSparkline(
        holdings: [WidgetHoldingSpec],
        fallback: [GainSample]
    ) async -> [GainSample] {
        let pairs = holdings.map { (symbol: $0.symbol, shareCount: $0.shareCount) }
        let symbols = pairs.map(\.symbol)
        guard !symbols.isEmpty else { return fallback }
        do {
            let series = try await YahooFinanceStockPriceService().fetchIntradaySeries(for: symbols)
            let samples = SparklineHydrator.combinedSamples(holdings: pairs, seriesBySymbol: series)
            if samples.count >= 2 {
                return Array(samples.suffix(WidgetBridge.maxSparklineSamples))
            }
        } catch {
            // Fall through to App Group / empty.
        }
        return fallback
    }

    private func nextRefreshDate(after date: Date, quotable: Bool) -> Date {
        let interval: TimeInterval = quotable ? 15 * 60 : 60 * 60
        return date.addingTimeInterval(interval)
    }
}

struct MuskometerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MuskometerTimelineEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                SmallWidgetView(entry: entry)
            case .systemMedium:
                MediumWidgetView(entry: entry)
            case .systemLarge:
                LargeWidgetView(entry: entry)
            default:
                MediumWidgetView(entry: entry)
            }
        }
        .widgetURL(AppURLs.widgetOpen)
    }
}

// MARK: - Size layouts

private struct SmallWidgetView: View {
    let entry: MuskometerTimelineEntry

    private var gainAmount: Double { entry.payload.snapshot?.combinedPaperGain ?? 0 }
    private var gainColor: Color { widgetGainColor(gainAmount) }
    private var todayCaption: String {
        let count = entry.payload.snapshot?.lines.count ?? entry.payload.holdings.count
        return GainSummaryFormatter.todaySectionTitle(holdingCount: max(count, 1))
    }

    private var gainText: String {
        guard let snap = entry.payload.snapshot else {
            return entry.isPlaceholder ? "+$0.0B" : "—"
        }
        return CurrencyFormatter.formatCurrency(snap.combinedPaperGain)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                WidgetBrandLabel()
                Spacer(minLength: 4)
                Text(widgetFirstName(from: entry.payload.displayName))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(gainText)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(gainColor)
                .minimumScaleFactor(0.45)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                Text(todayCaption)
                if let percent = entry.payload.snapshot.map({ CurrencyFormatter.formatPercent($0.combinedPercentChange) }) {
                    Text("·")
                    Text(percent)
                        .monospacedDigit()
                        .foregroundStyle(gainColor)
                }
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.payload.displayName), \(todayCaption) \(gainText)")
    }
}

private struct MediumWidgetView: View {
    let entry: MuskometerTimelineEntry

    private var gainAmount: Double { entry.payload.snapshot?.combinedPaperGain ?? 0 }
    private var gainColor: Color { widgetGainColor(gainAmount) }
    private var todayCaption: String {
        let count = entry.payload.snapshot?.lines.count ?? entry.payload.holdings.count
        return GainSummaryFormatter.todaySectionTitle(holdingCount: max(count, 1))
    }

    private var gainText: String {
        guard let snap = entry.payload.snapshot else {
            return entry.isPlaceholder ? "+$0.0B" : "—"
        }
        return CurrencyFormatter.formatCurrency(snap.combinedPaperGain)
    }

    private var percentText: String? {
        guard let snap = entry.payload.snapshot else { return nil }
        return CurrencyFormatter.formatPercent(snap.combinedPercentChange)
    }

    private var samples: [GainSample] { entry.payload.sparklineSamples }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                WidgetBrandLabel()
                Text(entry.payload.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                WidgetMarketDot(isQuotable: entry.payload.snapshot?.isQuotable == true)
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(gainText)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(gainColor)
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                if let percentText {
                    Text(percentText)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(gainColor)
                }
                Spacer(minLength: 0)
            }

            Text(todayCaption)
                .font(.caption2)
                .foregroundStyle(.secondary)

            if samples.count >= 2 {
                WidgetSparklineView(samples: samples)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("No chart yet")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        var parts = [entry.payload.displayName, "\(todayCaption) \(gainText)"]
        if let percentText { parts.append(percentText) }
        if samples.count >= 2 { parts.append("includes today’s sparkline") }
        return parts.joined(separator: ", ")
    }
}

private struct LargeWidgetView: View {
    let entry: MuskometerTimelineEntry

    private var gainAmount: Double { entry.payload.snapshot?.combinedPaperGain ?? 0 }
    private var gainColor: Color { widgetGainColor(gainAmount) }

    private var gainText: String {
        guard let snap = entry.payload.snapshot else {
            return entry.isPlaceholder ? "+$0.0B" : "—"
        }
        return CurrencyFormatter.formatCurrency(snap.combinedPaperGain)
    }

    private var percentText: String? {
        guard let snap = entry.payload.snapshot else { return nil }
        return CurrencyFormatter.formatPercent(snap.combinedPercentChange)
    }

    private var marketCaption: String {
        entry.payload.snapshot?.isQuotable == true ? "Market open" : "Market closed"
    }

    private var samples: [GainSample] { entry.payload.sparklineSamples }
    private var holdingLines: [WidgetHoldingLine] {
        entry.payload.snapshot?.lines ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                WidgetBrandLabel()
                Text(entry.payload.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(entry.payload.tagline)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(gainText)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(gainColor)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                if let percentText {
                    Text(percentText)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(gainColor)
                }
                Spacer(minLength: 0)
            }

            if holdingLines.count > 1 {
                HStack(spacing: 14) {
                    ForEach(holdingLines, id: \.symbol) { line in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(line.symbol)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(CurrencyFormatter.formatCurrency(line.paperGain))
                                .font(.callout.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(widgetGainColor(line.paperGain))
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }

            Group {
                if samples.count >= 2 {
                    WidgetSparklineView(samples: samples)
                } else {
                    Text("No chart yet")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 6) {
                WidgetMarketDot(isQuotable: entry.payload.snapshot?.isQuotable == true)
                Text(marketCaption)
                Spacer(minLength: 0)
                if let updated = entry.payload.snapshot?.lastUpdated {
                    Text(updated, style: .time)
                        .monospacedDigit()
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        var parts = ["Muskometer", entry.payload.displayName, gainText]
        if let percentText { parts.append(percentText) }
        if samples.count >= 2 { parts.append("includes today’s sparkline") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Shared chrome

private struct WidgetBrandLabel: View {
    var body: some View {
        Text("Muskometer")
            .font(.system(.caption, design: .rounded, weight: .bold))
            .foregroundStyle(.primary)
    }
}

private struct WidgetMarketDot: View {
    let isQuotable: Bool

    var body: some View {
        Circle()
            .fill(isQuotable ? Color("GainPositive") : Color.secondary)
            .frame(width: 6, height: 6)
    }
}

private struct WidgetAtmosphereBackground: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color(nsColor: .controlBackgroundColor).opacity(0.92),
                Color(nsColor: .windowBackgroundColor).opacity(0.88)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private func widgetFirstName(from displayName: String) -> String {
    displayName.split(separator: " ").first.map(String.init) ?? displayName
}

private func widgetGainColor(_ amount: Double) -> Color {
    if amount > 0 { return Color("GainPositive") }
    if amount < 0 { return Color("GainNegative") }
    return .primary
}
