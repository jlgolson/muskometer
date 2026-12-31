import XCTest
@testable import Muskometer

final class WidgetBridgeTests: XCTestCase {
    private func temporaryGroup() throws -> AppGroup {
        let suite = "MuskometerTests-widget-catalog-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try FileManager.default.removeItem(at: directory)
        }
        return AppGroup(catalogURL: directory.appendingPathComponent("catalog.json"), legacyDefaults: defaults)
    }

    func testCatalogRoundTripPreservesPerPersonSparklineDensity() throws {
        let group = try temporaryGroup()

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
            group: group,
            reloadTimelines: false
        )
        XCTAssertTrue(published)

        let catalog = WidgetBridge.loadCatalog(group: group)
        XCTAssertEqual(catalog.people.count, 2)
        XCTAssertEqual(catalog.people["musk"]?.sparklineSamples.count, 120)
        XCTAssertEqual(catalog.people["zuckerberg"]?.holdings.first?.symbol, "META")
        let saved = WidgetBridge.personPayload(id: "zuckerberg", expectedSymbols: ["META"], group: group)
        XCTAssertEqual(saved?.snapshot?.combinedPaperGain, 1_000)
    }

    func testRepublishPreservesOnlyMatchingSnapshotsAndHonorsReset() throws {
        let group = try temporaryGroup()
        var page = WidgetPersonPayload.placeholder
        page.personID = "page"
        page.holdings = [WidgetHoldingSpec(symbol: "GOOGL", displayName: "Alphabet", shareCount: 100)]
        page.snapshot?.combinedPaperGain = 100
        page.snapshot?.lines = [
            WidgetHoldingLine(symbol: "GOOGL", displayName: "Alphabet", paperGain: 100, percentChange: 1)
        ]
        var brin = page
        brin.personID = "brin"
        brin.snapshot = nil
        XCTAssertTrue(WidgetBridge.publishCatalog(
            people: [page], menuletPersonID: "page", group: group, reloadTimelines: false
        ))

        // A switch before quotes arrive must neither erase Page nor lend his total to Brin.
        let cached = try XCTUnwrap(page.snapshot)
        page.snapshot = nil
        page.sparklineSamples = []
        XCTAssertTrue(WidgetBridge.publishCatalog(
            people: [page, brin], menuletPersonID: "brin", group: group, reloadTimelines: false
        ))
        let switched = WidgetBridge.loadCatalog(group: group)
        XCTAssertEqual(switched.people["page"]?.snapshot, cached)
        XCTAssertEqual(switched.people["page"]?.sparklineSamples, [])
        XCTAssertNil(switched.people["brin"]?.snapshot)

        brin.snapshot = cached
        brin.snapshot?.combinedPaperGain = 200
        XCTAssertTrue(WidgetBridge.publishCatalog(
            people: [page, brin], menuletPersonID: "brin", group: group, reloadTimelines: false
        ))
        brin.snapshot = nil
        XCTAssertTrue(WidgetBridge.publishCatalog(
            people: [page, brin], menuletPersonID: "brin", invalidatingSnapshotsFor: ["brin"],
            group: group, reloadTimelines: false
        ))
        let reset = WidgetBridge.loadCatalog(group: group)
        XCTAssertEqual(reset.people["page"]?.snapshot, cached)
        XCTAssertNil(reset.people["brin"]?.snapshot)

        page.holdings[0].shareCount = 0
        XCTAssertTrue(WidgetBridge.publishCatalog(
            people: [page, brin], menuletPersonID: "page", group: group, reloadTimelines: false
        ))
        let changed = try XCTUnwrap(WidgetBridge.personPayload(id: "page", expectedSymbols: ["GOOGL"], group: group))
        XCTAssertNil(changed.snapshot)
    }

    func testWidgetRejectsMalformedCatalogEntries() throws {
        let group = try temporaryGroup()
        func read(_ person: WidgetPersonPayload) throws -> WidgetPersonPayload? {
            let catalog = WidgetCatalog(people: ["musk": person], menuletPersonID: "musk", publishedAt: .now)
            try JSONEncoder().encode(catalog).write(to: group.catalogURL)
            return WidgetBridge.personPayload(id: "musk", expectedSymbols: ["TSLA", "SPCX"], group: group)
        }

        var person = WidgetPersonPayload.placeholder
        person.personID = "page"
        XCTAssertNil(try read(person))
        person = .placeholder
        person.holdings.append(person.holdings[0])
        XCTAssertNil(try read(person))
        person = .placeholder
        person.holdings.removeLast()
        XCTAssertNil(try read(person))
        person = .placeholder
        person.holdings[0].symbol = "GOOGL"
        XCTAssertNil(try read(person))
        person = .placeholder
        person.holdings[0].shareCount = -1
        XCTAssertNil(try read(person))

        // Keep a legitimate zero-share override even if the cached quote lines are invalid.
        person.holdings[0].shareCount = 0
        person.snapshot?.lines.removeLast()
        let recovered = try XCTUnwrap(read(person))
        XCTAssertEqual(recovered.holdings, person.holdings)
        XCTAssertNil(recovered.snapshot)
    }

    func testHostCannotReadOrPublishLiveWidgetData() {
        XCTAssertNil(AppGroup.shared)
        XCTAssertEqual(WidgetBridge.loadCatalog(), .empty)
        XCTAssertFalse(WidgetBridge.publishCatalog(people: [], menuletPersonID: "musk"))
    }

    @MainActor
    func testStandaloneWidgetKeepsNewestCompleteQuoteAcrossReloads() throws {
        let suite = "MuskometerTests-standalone-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var person = WidgetPersonPayload.placeholder
        let quote = try XCTUnwrap(person.snapshot)
        person.snapshot = nil
        XCTAssertNil(WidgetBridge.standaloneSnapshot(for: person, refreshed: nil, defaults: defaults))
        XCTAssertEqual(WidgetBridge.standaloneSnapshot(for: person, refreshed: quote, defaults: defaults), quote)

        // Another widget's chart may have taken longer than this one's.
        var older = quote
        older.lastUpdated = quote.lastUpdated.addingTimeInterval(-60)
        _ = WidgetBridge.standaloneSnapshot(for: person, refreshed: older, defaults: defaults)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        let fallback = WidgetBridge.standaloneSnapshot(for: person, refreshed: nil, defaults: reopened)
        XCTAssertEqual(fallback, quote)
        XCTAssertEqual(fallback?.lastUpdated, quote.lastUpdated)

        var newer = quote
        newer.lastUpdated = quote.lastUpdated.addingTimeInterval(60)
        // A fetch across the bell can still supply a better, provisional
        // observation. Show it for this entry only, retaining the last good one.
        XCTAssertEqual(WidgetBridge.standaloneSnapshot(for: person, refreshed: newer,
                                                        crossedSession: true, defaults: defaults), newer)
        XCTAssertEqual(WidgetBridge.standaloneSnapshot(for: person, refreshed: nil, defaults: defaults), quote)
        _ = WidgetBridge.standaloneSnapshot(for: person, refreshed: newer, defaults: defaults)
        var priorHoldings = person
        priorHoldings.holdings[0].shareCount -= 10
        _ = WidgetBridge.standaloneSnapshot(for: priorHoldings, refreshed: older, defaults: defaults)
        XCTAssertEqual(WidgetBridge.standaloneSnapshot(for: person, refreshed: nil, defaults: reopened), newer)
        XCTAssertEqual(defaults.persistentDomain(forName: suite)?.count, 1)
    }

    @MainActor
    func testStandaloneWidgetRejectsIncompatibleAndCorruptSnapshots() throws {
        let suite = "MuskometerTests-standalone-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var person = WidgetPersonPayload.placeholder
        let quote = try XCTUnwrap(person.snapshot)
        person.snapshot = nil
        _ = WidgetBridge.standaloneSnapshot(for: person, refreshed: quote, defaults: defaults)
        var changed = person
        changed.holdings[0].shareCount += 1
        XCTAssertNil(WidgetBridge.standaloneSnapshot(for: changed, refreshed: nil, defaults: defaults))
        changed = person
        changed.holdings[1].optionCount = 0
        XCTAssertNil(WidgetBridge.standaloneSnapshot(for: changed, refreshed: nil, defaults: defaults))
        changed = person
        changed.ownershipBasis = HoldingsFeed.currentVersion - 1
        XCTAssertNil(WidgetBridge.standaloneSnapshot(for: changed, refreshed: nil, defaults: defaults))
        changed = person
        changed.personID = "page"
        changed.holdings = TrackedPersonProfile.page.widgetDefaults
        XCTAssertNil(WidgetBridge.standaloneSnapshot(for: changed, refreshed: nil, defaults: defaults))

        let key = try XCTUnwrap(defaults.persistentDomain(forName: suite)?.keys.first)
        defaults.set(Data("broken".utf8), forKey: key)
        XCTAssertNil(WidgetBridge.standaloneSnapshot(for: person, refreshed: nil, defaults: defaults))
    }

    func testRecoversNewerSuiteCatalogAndRetiresItAfterSuccessfulFileWrite() throws {
        let group = try temporaryGroup()
        let defaults = try XCTUnwrap(group.legacyDefaults)
        let previous = WidgetCatalog(people: [:], menuletPersonID: "page", publishedAt: .now)
        try JSONEncoder().encode(WidgetCatalog.empty).write(to: group.catalogURL)
        defaults.set(try JSONEncoder().encode(previous), forKey: WidgetBridge.catalogKey)
        defaults.set(Data("invalid".utf8), forKey: WidgetBridge.legacyPayloadKey)
        XCTAssertEqual(WidgetBridge.loadCatalog(group: group), previous)
        try Data("invalid".utf8).write(to: group.catalogURL)
        XCTAssertEqual(WidgetBridge.loadCatalog(group: group), previous)
        XCTAssertTrue(WidgetBridge.publishCatalog(
            people: [.placeholder], menuletPersonID: "musk", group: group, reloadTimelines: false
        ))
        XCTAssertNil(defaults.object(forKey: WidgetBridge.catalogKey))
        XCTAssertNil(defaults.object(forKey: WidgetBridge.legacyPayloadKey))
        XCTAssertNotNil(WidgetBridge.personPayload(id: "musk", expectedSymbols: ["TSLA", "SPCX"], group: group))
        let other = try temporaryGroup()
        XCTAssertEqual(WidgetBridge.loadCatalog(group: other), .empty)
    }

    func testFailedPublishDoesNotReportExistingFileAsSuccess() throws {
        let group = try temporaryGroup()
        XCTAssertTrue(WidgetBridge.publishCatalog(
            people: [.placeholder], menuletPersonID: "musk", group: group, reloadTimelines: false
        ))
        let original = try Data(contentsOf: group.catalogURL)
        group.legacyDefaults?.set(original, forKey: WidgetBridge.catalogKey)
        var invalid = WidgetPersonPayload.placeholder
        invalid.snapshot?.combinedPaperGain = .nan
        XCTAssertFalse(WidgetBridge.publishCatalog(
            people: [invalid], menuletPersonID: "musk", group: group, reloadTimelines: false
        ))
        XCTAssertEqual(try Data(contentsOf: group.catalogURL), original)
        XCTAssertEqual(group.legacyDefaults?.data(forKey: WidgetBridge.catalogKey), original)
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

    func testSparklineUsesHalfOpenEasternDayAcrossDaylightSavingChange() throws {
        let calendar = WidgetBridge.easternCalendar()
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let end = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: start))
        let samples = [start.addingTimeInterval(-1), start, end.addingTimeInterval(-1), end].map {
            GainSample(timestamp: $0, combinedPaperGain: 100)
        }
        XCTAssertEqual(WidgetBridge.todaysSparklineSamples(from: samples, now: start), Array(samples[1...2]))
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

final class HoldingsFeedTests: XCTestCase {
    private let stamp: Int64 = 1_797_103_886

    private func document(at time: Int64, page: Int64 = 321, omit: String? = nil) throws -> Data {
        var people = [String: HoldingsFeed.Position]()
        for profile in TrackedPersonProfile.registry where profile.id != omit {
            var shares = Dictionary(uniqueKeysWithValues: profile.holdingSpecs.map { ($0.symbol, $0.defaultShareCount) })
            if profile.id == "page" { shares["GOOGL"] = page }
            let options = Dictionary(uniqueKeysWithValues: profile.holdingSpecs.filter {
                $0.defaultOptionCount > 0
            }.map { ($0.symbol, $0.defaultOptionCount) })
            people[profile.id] = .init(shares: shares, asOf: shares.mapValues { _ in "2026-06-17" },
                                       source: "Form 4", checkedAt: time, optionShares: options)
        }
        return try JSONEncoder().encode(HoldingsFeed(version: HoldingsFeed.currentVersion, generatedAt: time, people: people, outstanding: [:]))
    }

    func testFeedValidationAndRollbackProtection() throws {
        let now = Date(timeIntervalSince1970: Double(stamp))
        let good = try HoldingsFeed.decode(document(at: stamp), now: now)
        XCTAssertThrowsError(try HoldingsFeed.decode(document(at: stamp - 1), previous: good, now: now))
        XCTAssertThrowsError(try HoldingsFeed.decode(document(at: stamp + 3600), now: now))
        XCTAssertThrowsError(try HoldingsFeed.decode(document(at: stamp, page: -1), now: now))
        XCTAssertThrowsError(try HoldingsFeed.decode(document(at: stamp, omit: "bezos"), now: now))
        XCTAssertThrowsError(try HoldingsFeed.decode(Data(count: HoldingsFeed.sizeLimit + 1)))
        XCTAssertEqual(good.people["brin"]?.shares["GOOGL"], 357_900_627)
        XCTAssertEqual(good.people["page"]?.shares["GOOGL"], 321)
    }

    private actor Downloads {
        var calls = 0
        func next(_ data: Data) throws -> Data {
            calls += 1
            if calls > 1 { throw URLError(.notConnectedToInternet) }
            return data
        }
    }

    func testFeedSharedAcrossPeopleAndFailurePreservesWidgetCache() async throws {
        let suite = "HoldingsFeed-\(UUID())"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let data = try document(at: stamp)
        let now = Date(timeIntervalSince1970: Double(stamp))
        let requests = Downloads()
        let store = HoldingsFeedStore(defaults: UserDefaults(suiteName: suite)!) { try await requests.next(data) }
        async let page = store.position(for: .page, now: now)
        async let brin = store.position(for: .brin, now: now)
        let (first, second) = try await (page, brin)
        XCTAssertEqual(first.shares["GOOGL"], 321)
        XCTAssertEqual(second.shares["GOOGL"], 357_900_627)
        let calls = await requests.calls
        XCTAssertEqual(calls, 1)
        do {
            _ = try await store.position(for: .page, force: true, now: now)
            XCTFail("Forced refresh must report the failed download")
        } catch is URLError {}
        let previous = await store.cached?.people["page"]
        XCTAssertEqual(previous?.shares["GOOGL"], 321)
        var widget = WidgetPersonPayload.placeholder
        widget.manualHoldings = true
        let changed = HoldingsFeed.Position(shares: ["TSLA": 1, "SPCX": 2], asOf: [:], source: "Form 4", checkedAt: stamp)
        widget.updateHoldings(from: changed)
        XCTAssertNotNil(widget.snapshot)
        widget.manualHoldings = false
        widget.holdingsCheckedAt = stamp + 1
        widget.updateHoldings(from: changed)
        XCTAssertNotNil(widget.snapshot, "Older widget data must not displace a newer app snapshot")
        widget.holdingsCheckedAt = stamp - 1
        widget.updateHoldings(from: changed)
        XCTAssertNil(widget.snapshot)
        XCTAssertTrue(widget.sparklineSamples.isEmpty)
    }

    func testPartialPublicationDoesNotRefreshFailedPerson() async throws {
        let suite = "HoldingsPartial-\(UUID())"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let now = Date(timeIntervalSince1970: Double(stamp))
        let feed = try HoldingsFeed.decode(document(at: stamp), now: now)
        var positions = feed.people
        positions["page"] = .init(shares: ["GOOGL": 987, "GOOG": 500], asOf: ["GOOGL": "2026-06-17", "GOOG": "2022-04-19"],
                                   source: "Proxy", checkedAt: stamp - 1)
        let partial = try JSONEncoder().encode(HoldingsFeed(version: HoldingsFeed.currentVersion, generatedAt: stamp, people: positions, outstanding: [:]))
        let store = HoldingsFeedStore(defaults: UserDefaults(suiteName: suite)!) { partial }
        do {
            _ = try await store.position(for: .page, now: now)
            XCTFail("A retained record cannot replace manual holdings")
        } catch HoldingsFeed.Failure.stale {}
        let brin = try await store.position(for: .brin, now: now)
        XCTAssertEqual(brin.shares["GOOGL"], 357_900_627)
    }

    func testGrossMigrationOnceAndManualOverrideAcrossLaunch() throws {
        let suite = "HoldingsMigration-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("1123324786", forKey: "shareCount_musk_TSLA")
        defaults.set("123", forKey: "shareCount_page_GOOGL")
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.shareCount(for: "TSLA"), 699_580_882)
        settings.saveManualHoldings(["TSLA": 710_172_677])
        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.shareCount(for: "TSLA"), 710_172_677)
        XCTAssertFalse(reloaded.needsHoldingsSync)
        reloaded.selectPerson(id: "page")
        XCTAssertTrue(reloaded.hasManualHoldings)
        XCTAssertEqual(reloaded.shareCount(for: "GOOGL"), 123)
        XCTAssertTrue(reloaded.applyHoldingsSync(.init(sharesBySymbol: ["GOOGL": 456, "GOOG": 321], syncedAt: .now, sourceDescription: "Proxy")))
        XCTAssertFalse(reloaded.hasManualHoldings)
        XCTAssertEqual(reloaded.shareCount(for: "GOOGL"), 456)
        XCTAssertEqual(reloaded.shareCount(for: "GOOGL", personID: "brin"), 357_900_627)
    }
}

extension HoldingsFeedTests {
    func testPersonalHoldingsUpgradePreservesOverridesAndRetiresOldWidgetTotals() throws {
        for (profile, old, personal) in [(TrackedPersonProfile.dell, Int64(265_674_689), Int64(262_992_354)),
                                         (.brin, 358_246_027, 357_900_627),
                                         (.bezos, 883_639_198, 878_551_932)] {
            let suite = "PersonalHoldings-\(UUID())"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let symbol = try XCTUnwrap(profile.holdingSpecs.first?.symbol)
            defaults.set(String(old), forKey: "shareCount_\(profile.id)_\(symbol)")
            defaults.set(["page"], forKey: "manualHoldingsPeople")
            defaults.set("123", forKey: "shareCount_page_GOOGL")
            defaults.set("Previous feed", forKey: "holdingsSyncSource_\(profile.id)")
            let settings = AppSettings(defaults: defaults)
            settings.selectPerson(id: profile.id)
            XCTAssertEqual(settings.shareCount(for: symbol), personal)
            XCTAssertTrue(settings.needsHoldingsSync)
            XCTAssertNil(settings.holdingsSyncSource)
            XCTAssertEqual(settings.shareCount(for: "GOOGL", personID: "page"), 123)
            XCTAssertTrue(settings.usesManualHoldings(for: "page"))

            var widget = WidgetPersonPayload.placeholder
            widget.ownershipBasis = nil
            widget.personID = profile.id
            widget.holdings = profile.widgetDefaults
            widget.holdings[0].shareCount = old
            widget.manualHoldings = true
            widget.updateHoldings(from: nil)
            XCTAssertEqual(widget.holdings[0].shareCount, old)
            widget.manualHoldings = false
            widget.updateHoldings(from: nil)
            XCTAssertEqual(widget.holdings[0].shareCount, personal)
            XCTAssertNil(widget.snapshot)
            XCTAssertTrue(widget.sparklineSamples.isEmpty)

            // Reaching the old value in a future sale or purchase is legitimate.
            settings.saveManualHoldings([symbol: old])
            let reloaded = AppSettings(defaults: defaults)
            XCTAssertEqual(reloaded.shareCount(for: symbol), old)
            XCTAssertTrue(reloaded.hasManualHoldings)
        }
    }

    func testPriorFeedCannotRestoreCharityBalances() throws {
        let now = Date(timeIntervalSince1970: Double(stamp))
        let feed = try HoldingsFeed.decode(document(at: stamp), now: now)
        let old = HoldingsFeed(version: 1, generatedAt: stamp, people: feed.people, outstanding: [:])
        XCTAssertThrowsError(try HoldingsFeed.decode(JSONEncoder().encode(old), now: now))
    }
}

extension HoldingsFeedTests {
    func testGrantBreakdownIsMandatoryAndBounded() throws {
        let now = Date(timeIntervalSince1970: Double(stamp))
        let good = try HoldingsFeed.decode(document(at: stamp), now: now)
        for invalid in [nil, ["SPCX": -1], ["SPCX": 350_000_001], ["TSLA": 0]] as [[String: Int64]?] {
            var people = good.people
            people["musk"]?.optionShares = invalid
            let feed = HoldingsFeed(version: HoldingsFeed.currentVersion, generatedAt: stamp, people: people, outstanding: [:])
            XCTAssertThrowsError(try HoldingsFeed.decode(JSONEncoder().encode(feed), now: now))
        }
    }

    func testVestedOptionValuationAndCrossingsMatchWidgetAndChart() throws {
        // Two ordinary shares and three calls. Only the ordinary shares move
        // below the strike. Above it, each contract contributes its excess.
        for (start, end, expected) in [(270.0, 275.0, 10.0), (270, 280.07, 20.14),
                                       (270, 290, 69.79), (290, 270, -69.79), (290, 300, 50)] {
            let quote = StockQuote(symbol: "ORCL", displayName: "Oracle", currentPrice: end, previousClose: start, currency: "USD")
            let leg = HoldingGain(id: "orcl", symbol: "ORCL", displayName: "Oracle", shareCount: 5, quote: quote, optionCount: 3)
            let gain = GainsSnapshot(holdings: [leg], lastUpdated: .now, tradingSession: .regular)
            XCTAssertEqual(gain.combinedPaperGain, expected, accuracy: 0.00001)
            XCTAssertEqual(gain.combinedMarketValue - gain.priorCloseValue, expected, accuracy: 0.00001)
            let snapshot = try XCTUnwrap(WidgetBridge.snapshot(from: [quote], holdings: [
                .init(symbol: "ORCL", displayName: "Oracle", shareCount: 5, optionCount: 3)
            ], at: .now, session: .regular))
            XCTAssertEqual(snapshot.combinedMarketValue, gain.combinedMarketValue)
            XCTAssertEqual(snapshot.combinedPercentChange, gain.combinedPercentChange, accuracy: 0.00001)
            XCTAssertEqual(snapshot.combinedPaperGain, expected, accuracy: 0.00001)
            let history = SparklineHydrator.combinedSamples(holdings: [
                HoldingValuation(symbol: "ORCL", shareCount: 5, optionCount: 3)
            ], seriesBySymbol: ["ORCL": .init(symbol: "ORCL", previousClose: start, points: [.init(timestamp: .now, price: end)])])
            XCTAssertEqual(try XCTUnwrap(history.first).combinedPaperGain, expected, accuracy: 0.00001)
        }
    }

    func testSpaceXStrikeAndOptionOnlySyncSurviveRelaunch() throws {
        let suite = "OptionHoldings-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        let before = try XCTUnwrap(settings.holdings.first { $0.symbol == "SPCX" })
        XCTAssertEqual(before.optionCount, 350_000_000)
        let value = HoldingValuation(symbol: before.symbol, shareCount: before.shareCount, optionCount: before.optionCount)
        XCTAssertEqual(value.value(at: 100), 511_647_523_000 - 2_939_930_000, accuracy: 0.01)
        XCTAssertEqual(value.value(at: 5), 4_766_475_230 * 5, accuracy: 0.01)
        XCTAssertTrue(settings.applyHoldingsSync(.init(sharesBySymbol: ["TSLA": 699_580_882, "SPCX": before.shareCount],
            syncedAt: .now, sourceDescription: "Form 4", optionShares: ["SPCX": 12])))
        let next = AppSettings(defaults: defaults)
        XCTAssertEqual(next.optionCount(for: "SPCX", personID: "musk"), 12)
        next.saveManualHoldings(["TSLA": 100])
        XCTAssertEqual(next.optionCount(for: "SPCX", personID: "musk"), 12)
        next.saveManualHoldings(["SPCX": 55])
        XCTAssertEqual(next.optionCount(for: "SPCX", personID: "musk"), 0)
    }

    func testAlphabetUsesTwoDifferentPricesAndRequiresBothQuotes() throws {
        let quotes = [StockQuote(symbol: "GOOG", displayName: "C", currentPrice: 108, previousClose: 110, currency: "USD"),
                      StockQuote(symbol: "GOOGL", displayName: "A", currentPrice: 101, previousClose: 100, currency: "USD")]
        for profile in [TrackedPersonProfile.page, .brin] {
            let holdings = profile.widgetDefaults
            XCTAssertEqual(holdings.map(\.symbol), ["GOOGL", "GOOG"])
            let widget = try XCTUnwrap(WidgetBridge.snapshot(from: quotes, holdings: holdings, at: .now, session: .regular))
            let expected = profile.id == "page" ? 389_051_160 - 390_272_280 * 2 : 357_900_627 - 359_101_692 * 2
            XCTAssertEqual(widget.combinedPaperGain, Double(expected))
            XCTAssertNil(WidgetBridge.snapshot(from: [quotes[0]], holdings: holdings, at: .now, session: .regular))
        }
    }
}
