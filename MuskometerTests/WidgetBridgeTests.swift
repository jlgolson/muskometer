import XCTest
@testable import Muskometer

final class WidgetBridgeTests: XCTestCase {
    func testCatalogRoundTripPreservesPerPersonSparklineDensity() throws {
        let suite = "MuskometerTests-widget-catalog-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let dense = (0..<120).map { index in
            GainSample(
                timestamp: Date(timeIntervalSince1970: 1_700_000_000 + Double(index) * 300),
                combinedPaperGain: Double(index) * 1_000_000
            )
        }
        let musk = WidgetPersonPayload(
            personID: "musk",
            displayName: "Elon Musk",
            possessiveName: "Elon's",
            tagline: "What's Elon up to today?",
            holdings: [
                WidgetHoldingSpec(symbol: "TSLA", displayName: "Tesla", shareCount: 10),
                WidgetHoldingSpec(symbol: "SPCX", displayName: "SpaceX", shareCount: 20)
            ],
            snapshot: nil,
            sparklineSamples: dense
        )
        let mark = WidgetPersonPayload(
            personID: "zuckerberg",
            displayName: "Mark Zuckerberg",
            possessiveName: "Mark's",
            tagline: "What's Mark up to today?",
            holdings: [
                WidgetHoldingSpec(symbol: "META", displayName: "Meta", shareCount: 100)
            ],
            snapshot: WidgetSnapshotPayload(
                combinedPaperGain: 1_000,
                combinedPercentChange: 2,
                combinedMarketValue: 50_000,
                lastUpdated: Date(timeIntervalSince1970: 1_700_000_000),
                isQuotable: true,
                lines: [
                    WidgetHoldingLine(symbol: "META", displayName: "Meta", paperGain: 1_000, percentChange: 2)
                ]
            ),
            sparklineSamples: Array(dense.prefix(40))
        )

        let published = WidgetBridge.publishCatalog(
            people: [musk, mark],
            menuletPersonID: "musk",
            defaults: defaults,
            reloadTimelines: false
        )
        XCTAssertTrue(published)

        let catalog = WidgetBridge.loadCatalog(defaults: defaults)
        XCTAssertEqual(catalog.people.count, 2)
        XCTAssertEqual(catalog.people["musk"]?.sparklineSamples.count, 120)
        XCTAssertEqual(catalog.people["zuckerberg"]?.holdings.first?.symbol, "META")
        XCTAssertEqual(WidgetBridge.personPayload(id: "zuckerberg", defaults: defaults)?.snapshot?.combinedPaperGain, 1_000)
    }

    func testAppGroupProbeReportsContainerState() {
        // Unsigned test hosts often lack a group container; the probe must not crash.
        let probe = AppGroup.probeSharedContainer()
        if probe.containerResolved {
            XCTAssertNotNil(probe.catalogURL)
        } else {
            XCTAssertFalse(probe.catalogWritable)
            XCTAssertNil(probe.catalogURL)
        }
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

    func testShareCountPersonScopedHelper() {
        let suite = "MuskometerTests-widget-shares-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = AppSettings(defaults: defaults)
        settings.selectPerson(id: "page")
        settings.setShareCount(111, for: "GOOGL")
        settings.selectPerson(id: "brin")
        settings.setShareCount(222, for: "GOOGL")

        XCTAssertEqual(settings.shareCount(for: "GOOGL", personID: "page"), 111)
        XCTAssertEqual(settings.shareCount(for: "GOOGL", personID: "brin"), 222)
        XCTAssertEqual(settings.holdings(for: "page").first?.shareCount, 111)
    }
}
