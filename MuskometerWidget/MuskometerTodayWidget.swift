import WidgetKit
import SwiftUI
import AppIntents

/// Each widget instance picks its own person independently of the menu bar.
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
        .configurationDisplayName("Today’s gains")
        .description("Paper P/L for a tracked person.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct MuskometerTimelineEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPersonPayload
    let refreshFailed: Bool

    static var placeholder: MuskometerTimelineEntry {
        MuskometerTimelineEntry(date: .now, payload: .placeholder, refreshFailed: false)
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
        return await makeEntry(for: configuration.person, family: context.family)
    }

    func timeline(
        for configuration: MuskometerWidgetConfigurationIntent,
        in context: Context
    ) async -> Timeline<MuskometerTimelineEntry> {
        let entry = await makeEntry(for: configuration.person, family: context.family)
        let refresh = nextRefreshDate(for: entry, family: context.family)
        var entries = [entry]
        // Retire today's chart at Eastern midnight, even when the next
        // scheduled network refresh is after a weekend or holiday.
        if !entry.payload.sparklineSamples.isEmpty,
           let midnight = WidgetBridge.easternCalendar().dateInterval(of: .day, for: entry.date)?.end,
           midnight < refresh {
            var overnight = entry.payload
            overnight.sparklineSamples = []
            entries.append(MuskometerTimelineEntry(date: midnight, payload: overnight, refreshFailed: entry.refreshFailed))
        }
        return Timeline(entries: entries, policy: .after(refresh))
    }

    private func nextRefreshDate(for entry: MuskometerTimelineEntry, family: WidgetFamily) -> Date {
        let market = MarketHoursService()
        let now = entry.date
        if market.isMarketOpen(at: now) {
            let next = now.addingTimeInterval(15 * 60)
            return min(next, market.regularCloseDate(on: now) ?? next)
        }
        let retry = now.addingTimeInterval(60 * 60)
        let open = market.nextOpenDate(from: now) ?? retry
        if entry.refreshFailed { return min(open, retry) }
        // A good closing quote can arrive without its chart. Allow one
        // follow-up after close while keeping the successful price visible.
        if family != .systemSmall, entry.payload.sparklineSamples.count < 2,
           let close = market.regularCloseDate(on: now), now >= close, now < close.addingTimeInterval(3600) {
            return min(open, retry)
        }
        return open
    }

    private func makeEntry(for person: WidgetPersonOption, family: WidgetFamily) async -> MuskometerTimelineEntry {
        let catalogPerson = WidgetBridge.personPayload(
            id: person.personID,
            expectedSymbols: Set(person.defaultHoldings.map(\.symbol))
        )
        var payload = catalogPerson ?? defaultPayload(for: person)
        if payload.manualHoldings != true {
            let store = HoldingsFeedStore.shared
            let profile = TrackedPersonProfile.profile(for: person.personID)
            let previous = await store.cached?.people[person.personID]
            do {
                payload.updateHoldings(from: try await store.position(for: profile))
            } catch {
                payload.updateHoldings(from: previous)
            }
        }
        let holdings = payload.holdings
        let fallback = payload.sparklineSamples
        let market = MarketHoursService()
        let now = Date.now
        // Before the open and on nontrading days Yahoo returns a previous session.
        let showsChart = family != .systemSmall &&
            (market.isMarketOpen(at: now) || market.regularCloseDate(on: now).map { $0 <= now } == true)
        async let chart: [GainSample] = showsChart ? hydrateSparkline(holdings: holdings, fallback: fallback) : []
        let refreshed = await refreshSnapshot(holdings: holdings)
        let samples = await chart
        let date = Date.now
        // A request that straddles a session boundary needs another check, too.
        let crossedSession = market.isMarketOpen(at: now) != market.isMarketOpen(at: date)
        let stale = refreshed == nil || crossedSession
        if catalogPerson == nil {
            payload.snapshot = await WidgetBridge.standaloneSnapshot(
                for: payload, refreshed: refreshed, crossedSession: crossedSession
            )
        } else {
            // A catalog can explicitly invalidate a person's snapshot on reset.
            payload.snapshot = refreshed ?? payload.snapshot
        }
        payload.sparklineSamples = stale ? [] : WidgetBridge.todaysSparklineSamples(from: samples, now: date)
        return MuskometerTimelineEntry(date: date, payload: payload, refreshFailed: stale)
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
        let pairs = holdings.map { HoldingValuation(symbol: $0.symbol, shareCount: $0.shareCount, optionCount: $0.optionCount ?? 0) }
        let symbols = pairs.map(\.symbol)
        guard !symbols.isEmpty else { return fallback }
        do {
            let series = try await YahooFinanceStockPriceService().fetchIntradaySeries(for: symbols)
            let samples = SparklineHydrator.combinedSamples(holdings: pairs, seriesBySymbol: series)
            if samples.count >= 2 {
                return samples
            }
        } catch {
            // Fall through to App Group / empty.
        }
        return fallback
    }
}

struct MuskometerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MuskometerTimelineEntry

    private var isSmall: Bool { family == .systemSmall }
    private var isLarge: Bool { family == .systemLarge }
    private var snapshot: WidgetSnapshotPayload? { entry.payload.snapshot }
    private var samples: [GainSample] { entry.payload.sparklineSamples }
    private var gainColor: Color { widgetGainColor(snapshot?.combinedPaperGain ?? 0) }

    private var status: String {
        guard let snapshot else { return "Quotes unavailable" }
        if entry.refreshFailed { return "Stale data" }
        return snapshot.isQuotable ? "Market open" : "Market closed"
    }

    private var updated: String? {
        guard let snapshot else { return nil }
        let date = MarketHoursService().quoteDate(at: snapshot.lastUpdated) ?? snapshot.lastUpdated
        return date.formatted(date: .numeric, time: .shortened)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isSmall ? 4 : (isLarge ? 8 : 6)) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.payload.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(isSmall ? 2 : 1)
                if !isSmall, snapshot != nil {
                    Spacer(minLength: 0)
                    Text(status)
                        .font(.system(size: 11))
                }
            }
            .foregroundStyle(.secondary)

            if let snapshot {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(CurrencyFormatter.formatCurrency(snapshot.combinedPaperGain))
                        .font(.system(size: isLarge ? 36 : (isSmall ? 34 : 30), weight: .bold, design: .rounded))
                        .minimumScaleFactor(isSmall ? 0.45 : 0.55)
                    if !isSmall {
                        Text(CurrencyFormatter.formatPercent(snapshot.combinedPercentChange))
                            .font(isLarge ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                    }
                }
                .lineLimit(1)
                .monospacedDigit()
                .foregroundStyle(gainColor)
                .layoutPriority(1)

                if isSmall {
                    Text(CurrencyFormatter.formatPercent(snapshot.combinedPercentChange))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(gainColor)
                    Spacer(minLength: 0)
                    Text(status)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    if isLarge, snapshot.lines.count > 1 {
                        breakdown(snapshot.lines)
                    }
                    if samples.count >= 2 {
                        WidgetSparklineView(samples: samples)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Spacer(minLength: 0)
                    }
                }

                if let updated {
                    Text(updated)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            } else {
                Spacer(minLength: 0)
                Text(status)
                    .font(.headline)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
        .widgetURL(AppURLs.widgetOpen)
    }

    private func breakdown(_ lines: [WidgetHoldingLine]) -> some View {
        HStack(spacing: 14) {
            ForEach(lines, id: \.symbol) { line in
                VStack(alignment: .leading, spacing: 1) {
                    Text(line.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(CurrencyFormatter.formatCurrency(line.paperGain))
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(widgetGainColor(line.paperGain))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }
        }
    }

    private var accessibilitySummary: String {
        var parts = [entry.payload.displayName, status]
        if let snapshot {
            parts.append("Paper gain or loss \(CurrencyFormatter.formatCurrency(snapshot.combinedPaperGain))")
            parts.append(CurrencyFormatter.formatPercent(snapshot.combinedPercentChange))
            if let updated { parts.append("As of \(updated)") }
            if isLarge, snapshot.lines.count > 1 {
                parts += snapshot.lines.map { "\($0.symbol) \(CurrencyFormatter.formatCurrency($0.paperGain))" }
            }
            if !isSmall, samples.count >= 2 {
                let values = samples.map(\.combinedPaperGain)
                if let low = values.min(), let high = values.max() {
                    parts.append("Intraday range \(CurrencyFormatter.formatCurrency(low)) to \(CurrencyFormatter.formatCurrency(high))")
                }
            }
        }
        return parts.joined(separator: ", ")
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

private func widgetGainColor(_ amount: Double) -> Color {
    if amount > 0 { return Color("GainPositive") }
    if amount < 0 { return Color("GainNegative") }
    return .primary
}
