import XCTest
@testable import Muskometer

final class WidgetBridgeTests: XCTestCase {
    func testRoundTripPayloadPreservesCombinedGainAndSparkline() throws {
        let suite = "MuskometerTests-widget-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let quote = StockQuote(
            symbol: "META",
            displayName: "Meta",
            currentPrice: 510,
            previousClose: 500,
            currency: "USD"
        )
        let holding = HoldingGain(
            id: "meta",
            symbol: "META",
            displayName: "Meta",
            shareCount: 100,
            quote: quote
        )
        let snapshot = GainsSnapshot(
            holdings: [holding],
            lastUpdated: Date(timeIntervalSince1970: 1_700_000_000),
            tradingSession: .regular
        )
        let samples = [
            GainSample(timestamp: Date(timeIntervalSince1970: 1_700_000_000), combinedPaperGain: 500),
            GainSample(timestamp: Date(timeIntervalSince1970: 1_700_000_600), combinedPaperGain: 1_000)
        ]

        WidgetBridge.publish(
            personID: "zuckerberg",
            displayName: "Mark Zuckerberg",
            possessiveName: "Mark's",
            tagline: "What's Mark up to today?",
            holdings: [
                PortfolioHolding(id: "meta", symbol: "META", displayName: "Meta", shareCount: 100)
            ],
            snapshot: snapshot,
            sparklineSamples: samples,
            defaults: defaults,
            reloadTimelines: false
        )

        let loaded = try XCTUnwrap(WidgetBridge.load(defaults: defaults))
        XCTAssertEqual(loaded.personID, "zuckerberg")
        XCTAssertEqual(loaded.snapshot?.combinedPaperGain, 1_000)
        XCTAssertEqual(loaded.snapshot?.lines.first?.symbol, "META")
        XCTAssertEqual(loaded.sparklineSamples.count, 2)
        XCTAssertEqual(loaded.holdings.first?.shareCount, 100)
    }

    func testSnapshotFromQuotesStacksMultiHoldingPaperGain() {
        let holdings = [
            WidgetHoldingSpec(symbol: "TSLA", displayName: "Tesla", shareCount: 10),
            WidgetHoldingSpec(symbol: "SPCX", displayName: "SpaceX", shareCount: 20)
        ]
        let quotes = [
            StockQuote(symbol: "TSLA", displayName: "Tesla", currentPrice: 110, previousClose: 100, currency: "USD"),
            StockQuote(symbol: "SPCX", displayName: "SpaceX", currentPrice: 55, previousClose: 50, currency: "USD")
        ]
        let snap = WidgetBridge.snapshot(
            from: quotes,
            holdings: holdings,
            at: Date(timeIntervalSince1970: 1_700_000_000),
            session: .regular
        )
        // 10×10 + 20×5 = 100 + 100
        XCTAssertEqual(snap?.combinedPaperGain, 200)
        XCTAssertEqual(snap?.lines.count, 2)
        XCTAssertEqual(snap?.isQuotable, true)
    }

    func testWidgetOpenURLRecognition() {
        XCTAssertTrue(AppURLs.isWidgetOpenURL(AppURLs.widgetOpen))
        XCTAssertTrue(AppURLs.isWidgetOpenURL(URL(string: "muskometer://open")!))
        XCTAssertTrue(AppURLs.isWidgetOpenURL(URL(string: "muskometer://open/")!))
        XCTAssertTrue(AppURLs.isWidgetOpenURL(URL(string: "muskometer://")!))
        XCTAssertFalse(AppURLs.isWidgetOpenURL(URL(string: "https://muskometer.org")!))
        XCTAssertFalse(AppURLs.isWidgetOpenURL(URL(string: "muskometer://settings")!))
    }

    func testTodaysSparklineSamplesDropsPriorTradingDay() {
        let calendar = WidgetBridge.easternCalendar()
        let todayNoon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: todayNoon)!
        let samples = [
            GainSample(timestamp: yesterday, combinedPaperGain: -100),
            GainSample(timestamp: todayNoon, combinedPaperGain: 250)
        ]
        let filtered = WidgetBridge.todaysSparklineSamples(from: samples, now: todayNoon)
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered.first?.combinedPaperGain, 250)
    }

    func testTodaysSparklineSamplesKeepsSnapshotDayWhenMatchingToday() {
        let calendar = WidgetBridge.easternCalendar()
        let todayNoon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10))!
        let samples = [GainSample(timestamp: morning, combinedPaperGain: 100)]
        let snapshot = WidgetSnapshotPayload(
            combinedPaperGain: 100,
            combinedPercentChange: 1,
            combinedMarketValue: 1_000,
            lastUpdated: todayNoon,
            isQuotable: true,
            lines: []
        )
        let filtered = WidgetBridge.todaysSparklineSamples(
            from: samples,
            now: todayNoon,
            snapshot: snapshot
        )
        XCTAssertEqual(filtered.count, 1)
    }
}
