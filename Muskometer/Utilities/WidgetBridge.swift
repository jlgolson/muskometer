import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Codable mirror of the selected person + last paper-P/L snapshot for WidgetKit.
/// Written by the main app; read (and optionally refreshed) by the widget extension.
struct WidgetSharedPayload: Codable, Equatable, Sendable {
    var personID: String
    var displayName: String
    var possessiveName: String
    var tagline: String
    var holdings: [WidgetHoldingSpec]
    var snapshot: WidgetSnapshotPayload?
    var sparklineSamples: [GainSample]
    var publishedAt: Date

    /// Shown before the menu bar app publishes a real person selection.
    static let placeholder = WidgetSharedPayload(
        personID: "musk",
        displayName: "Elon Musk",
        possessiveName: "Elon's",
        tagline: "What's Elon up to today?",
        holdings: [
            WidgetHoldingSpec(symbol: "TSLA", displayName: "Tesla", shareCount: 1_123_324_786),
            WidgetHoldingSpec(symbol: "SPCX", displayName: "SpaceX", shareCount: 5_116_475_230)
        ],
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
        sparklineSamples: placeholderSparklineSamples,
        publishedAt: .now
    )

    /// Compact rising-then-dip series for Widget Gallery previews.
    private static var placeholderSparklineSamples: [GainSample] {
        let start = Date.now.addingTimeInterval(-6 * 60 * 60)
        let gains: [Double] = [0, 0.2, 0.5, 0.35, 0.8, 1.0, 0.7, 1.1, 1.2].map { $0 * 1_000_000_000 }
        return gains.enumerated().map { index, gain in
            GainSample(timestamp: start.addingTimeInterval(Double(index) * 40 * 60), combinedPaperGain: gain)
        }
    }
}

struct WidgetHoldingSpec: Codable, Equatable, Sendable {
    var symbol: String
    var displayName: String
    var shareCount: Int64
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

enum WidgetBridge {
    static let payloadKey = "widgetSharedPayload"
    static let kind = "MuskometerTodayWidget"

    static func load(defaults: UserDefaults = AppGroup.sharedDefaults) -> WidgetSharedPayload? {
        guard let data = defaults.data(forKey: payloadKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSharedPayload.self, from: data)
    }

    static func save(_ payload: WidgetSharedPayload, defaults: UserDefaults = AppGroup.sharedDefaults) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        defaults.set(data, forKey: payloadKey)
    }

    /// Publishes person + holdings (+ optional live snapshot / sparkline) and asks WidgetKit to reload.
    static func publish(
        personID: String,
        displayName: String,
        possessiveName: String,
        tagline: String,
        holdings: [PortfolioHolding],
        snapshot: GainsSnapshot?,
        sparklineSamples: [GainSample],
        defaults: UserDefaults = AppGroup.sharedDefaults,
        reloadTimelines: Bool = true
    ) {
        let snapshotPayload: WidgetSnapshotPayload? = snapshot.map { snap in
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
                        percentChange: $0.quote.percentChange
                    )
                }
            )
        }

        let payload = WidgetSharedPayload(
            personID: personID,
            displayName: displayName,
            possessiveName: possessiveName,
            tagline: tagline,
            holdings: holdings.map {
                WidgetHoldingSpec(symbol: $0.symbol, displayName: $0.displayName, shareCount: $0.shareCount)
            },
            snapshot: snapshotPayload,
            sparklineSamples: sparklineSamples,
            publishedAt: .now
        )
        save(payload, defaults: defaults)

        guard reloadTimelines else { return }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
        #endif
    }

    /// Keeps samples for the current Eastern trading day (or the snapshot’s day when that is today).
    /// Drops a prior session’s chart once the calendar day rolls, without hiding a still-valid same-day series.
    static func todaysSparklineSamples(
        from samples: [GainSample],
        now: Date = .now,
        snapshot: WidgetSnapshotPayload? = nil
    ) -> [GainSample] {
        guard !samples.isEmpty else { return [] }
        let calendar = easternCalendar()
        let today = dayKey(for: now, calendar: calendar)
        let matchingToday = samples.filter { dayKey(for: $0.timestamp, calendar: calendar) == today }
        if !matchingToday.isEmpty { return matchingToday }

        guard let snapshot else { return [] }
        let snapDay = dayKey(for: snapshot.lastUpdated, calendar: calendar)
        guard snapDay == today else { return [] }
        return samples.filter { dayKey(for: $0.timestamp, calendar: calendar) == snapDay }
    }

    static func dayKey(for date: Date, calendar: Calendar = easternCalendar()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func easternCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = EasternTimeZone.americaNewYork
        return calendar
    }

    /// Builds a snapshot from Yahoo quotes using mirrored holdings (widget-side refresh).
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
            let gain = quote.paperGain(shareCount: holding.shareCount)
            combinedGain += gain
            priorCloseValue += Double(holding.shareCount) * quote.previousClose
            marketValue += Double(holding.shareCount) * quote.currentPrice
            lines.append(
                WidgetHoldingLine(
                    symbol: holding.symbol,
                    displayName: holding.displayName,
                    paperGain: gain,
                    percentChange: quote.percentChange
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
}
