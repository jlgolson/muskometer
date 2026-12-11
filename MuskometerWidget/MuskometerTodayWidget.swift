import WidgetKit
import SwiftUI

/// Desktop widget for today’s paper P/L.
///
/// Density follows HIG glanceability:
/// - **systemSmall** — brand + person first name + combined P/L
/// - **systemMedium** — brand, person, P/L, percent, holding symbols, market hint
/// - **systemLarge** — medium context + glanceable day’s sparkline (no scrub / no swing caption)
struct MuskometerTodayWidget: Widget {
    let kind = WidgetBridge.kind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MuskometerTimelineProvider()) { entry in
            MuskometerWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetAtmosphereBackground()
                }
        }
        .configurationDisplayName("Today’s Paper P/L")
        .description("Glance today’s paper gain or loss for the person selected in Muskometer.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct MuskometerTimelineEntry: TimelineEntry {
    let date: Date
    let payload: WidgetSharedPayload
    let isPlaceholder: Bool

    static var placeholder: MuskometerTimelineEntry {
        MuskometerTimelineEntry(date: .now, payload: .placeholder, isPlaceholder: true)
    }
}

struct MuskometerTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> MuskometerTimelineEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (MuskometerTimelineEntry) -> Void) {
        completion(MuskometerTimelineEntry(date: .now, payload: displayPayload(), isPlaceholder: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MuskometerTimelineEntry>) -> Void) {
        Task {
            let entry = await makeEntry()
            let next = nextRefreshDate(after: entry.date, quotable: entry.payload.snapshot?.isQuotable == true)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    /// App Group payload is app-owned. Widget may refresh quotes for display only — never write back.
    private func makeEntry() async -> MuskometerTimelineEntry {
        let baseline = displayPayload()
        let personID = baseline.personID
        let holdings = baseline.holdings

        var refreshed: WidgetSnapshotPayload?
        if !holdings.isEmpty {
            refreshed = await refreshSnapshot(holdings: holdings)
        }

        // Re-load after the await so a mid-flight person switch from the app wins.
        var payload = displayPayload()
        if let refreshed, payload.personID == personID {
            payload.snapshot = refreshed
        }
        return MuskometerTimelineEntry(date: .now, payload: payload, isPlaceholder: false)
    }

    private func displayPayload(now: Date = .now) -> WidgetSharedPayload {
        var payload = WidgetBridge.load() ?? .placeholder
        payload.sparklineSamples = WidgetBridge.todaysSparklineSamples(
            from: payload.sparklineSamples,
            now: now
        )
        return payload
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

    private func nextRefreshDate(after date: Date, quotable: Bool) -> Date {
        // WidgetKit budgets refreshes; stay polite off-hours.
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
        VStack(alignment: .leading, spacing: 6) {
            WidgetBrandLabel()
            Text(widgetFirstName(from: entry.payload.displayName))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(gainText)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(gainColor)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(todayCaption)
                .font(.caption2)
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

    private var symbolSummary: String {
        entry.payload.holdings.map(\.symbol).joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                WidgetBrandLabel()
                Spacer(minLength: 8)
                Text(entry.payload.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(gainText)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(gainColor)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let percentText {
                    Text(percentText)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(gainColor)
                }
            }

            HStack(spacing: 6) {
                Text(todayCaption)
                if !symbolSummary.isEmpty {
                    Text("·")
                    Text(symbolSummary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                WidgetMarketDot(isQuotable: entry.payload.snapshot?.isQuotable == true)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        var parts = [entry.payload.displayName, "\(todayCaption) \(gainText)"]
        if let percentText { parts.append(percentText) }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    WidgetBrandLabel()
                    Text(entry.payload.tagline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(entry.payload.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(gainText)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(gainColor)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let percentText {
                    Text(percentText)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(gainColor)
                }
            }

            if let lines = entry.payload.snapshot?.lines, lines.count > 1 {
                HStack(spacing: 12) {
                    ForEach(lines, id: \.symbol) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(line.symbol)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(CurrencyFormatter.formatCurrency(line.paperGain))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(widgetGainColor(line.paperGain))
                        }
                    }
                    Spacer(minLength: 0)
                }
            }

            if !entry.payload.sparklineSamples.isEmpty {
                // Chart only — widgets are not scrubbable; omit “Day’s swing” caption.
                WidgetSparklineView(samples: entry.payload.sparklineSamples)
            } else {
                Text("Open Muskometer for today’s chart")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                WidgetMarketDot(isQuotable: entry.payload.snapshot?.isQuotable == true)
                Text(marketCaption)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let updated = entry.payload.snapshot?.lastUpdated {
                    Text(updated, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        var parts = ["Muskometer", entry.payload.displayName, gainText]
        if let percentText { parts.append(percentText) }
        if !entry.payload.sparklineSamples.isEmpty {
            parts.append("includes today’s sparkline")
        }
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
