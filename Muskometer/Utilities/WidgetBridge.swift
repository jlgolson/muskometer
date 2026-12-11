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

    static let placeholder = WidgetPersonPayload(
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

/// Legacy single-person payload (pre catalog). Migrated on first load.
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
    /// Legacy StaticConfiguration kind — reloaded so stale timelines clear after upgrade.
    static let legacyKind = "MuskometerTodayWidget"
    /// Match `IntradayGainSampleStore.maxSampleCount` — never downsample below the menu bar.
    static let maxSparklineSamples = 400

    static func loadCatalog(defaults: UserDefaults = AppGroup.sharedDefaults) -> WidgetCatalog {
        if let data = AppGroup.readCatalogData() ?? defaults.data(forKey: catalogKey),
           let catalog = try? JSONDecoder().decode(WidgetCatalog.self, from: data) {
            return catalog
        }
        // Legacy single-person payload (UserDefaults-only, pre file catalog).
        if let data = defaults.data(forKey: legacyPayloadKey)
            ?? AppGroup.sharedDefaults.data(forKey: legacyPayloadKey),
           let legacy = try? JSONDecoder().decode(WidgetSharedPayload.self, from: data) {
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
        defaults: UserDefaults = AppGroup.sharedDefaults
    ) -> WidgetPersonPayload? {
        loadCatalog(defaults: defaults).people[id]
    }

    static func saveCatalog(_ catalog: WidgetCatalog, defaults: UserDefaults = AppGroup.sharedDefaults) {
        guard let data = try? JSONEncoder().encode(catalog) else { return }
        // Prefer the App Group container file (survives when suite Preferences stay empty).
        if AppGroup.writeCatalogData(data) {
            return
        }
        // Test hosts / unsigned builds: fall back to the injected defaults suite.
        defaults.set(data, forKey: catalogKey)
        defaults.removeObject(forKey: legacyPayloadKey)
    }

    /// Publishes every tracked person (holdings + full sparkline) so each widget instance can pick independently.
    @discardableResult
    static func publishCatalog(
        people: [WidgetPersonPayload],
        menuletPersonID: String,
        defaults: UserDefaults = AppGroup.sharedDefaults,
        reloadTimelines: Bool = true
    ) -> Bool {
        var map: [String: WidgetPersonPayload] = [:]
        for var person in people {
            person.sparklineSamples = Array(person.sparklineSamples.suffix(maxSparklineSamples))
            map[person.personID] = person
        }
        let catalog = WidgetCatalog(
            people: map,
            menuletPersonID: menuletPersonID,
            publishedAt: .now
        )
        saveCatalog(catalog, defaults: defaults)
        let published = AppGroup.catalogFileURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            || defaults.data(forKey: catalogKey) != nil

        guard reloadTimelines else { return published }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
        WidgetCenter.shared.reloadTimelines(ofKind: legacyKind)
        #endif
        return published
    }

    /// Keeps samples for the current Eastern trading day (or the snapshot’s day when that is today).
    static func todaysSparklineSamples(
        from samples: [GainSample],
        now: Date = .now,
        snapshot: WidgetSnapshotPayload? = nil
    ) -> [GainSample] {
        guard !samples.isEmpty else { return [] }
        let calendar = easternCalendar()
        let today = dayKey(for: now, calendar: calendar)
        let matchingToday = samples.filter { dayKey(for: $0.timestamp, calendar: calendar) == today }
        if !matchingToday.isEmpty {
            return Array(matchingToday.suffix(maxSparklineSamples))
        }

        guard let snapshot else { return [] }
        let snapDay = dayKey(for: snapshot.lastUpdated, calendar: calendar)
        guard snapDay == today else { return [] }
        return Array(
            samples
                .filter { dayKey(for: $0.timestamp, calendar: calendar) == snapDay }
                .suffix(maxSparklineSamples)
        )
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
                    percentChange: $0.quote.percentChange
                )
            }
        )
    }
}
