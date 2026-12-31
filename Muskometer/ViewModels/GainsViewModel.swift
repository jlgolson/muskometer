import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class GainsViewModel {
    private(set) var snapshot: GainsSnapshot?
    private(set) var isLoading = false
    private(set) var hasStaleData = false
    private(set) var errorMessage: String?
    private(set) var marketClock: Date

    private(set) var isSyncingHoldings = false
    private(set) var holdingsSyncMessage: String?
    /// Ephemeral popover toast when the holdings feed changes ownership counts.
    private(set) var holdingsOwnershipChangeMessage: String?

    private(set) var dailyRecordsSnapshot = DailyRecordTracker.Snapshot(
        bestRecord: nil,
        worstRecord: nil,
        hasCompletedFirstTradingDay: false
    )
    private(set) var intradaySamples: [GainSample] = []
    private(set) var activeMilestone: NetWorthMilestone?
    private(set) var trillionEasterEggMessage: String?
    private(set) var enabledNotificationThresholdIDs: Set<String>
    /// Shown when the user enables a gain threshold but notification auth is denied.
    private(set) var notificationAuthorizationMessage: String?
    /// Snapshot of the menu bar label while the MenuBarExtra popover is open.
    /// Keeps the status-item content-sized but prevents live width changes (person
    /// switch / quote refresh) from sliding the anchored popover.
    private(set) var frozenMenuBarLabel: FrozenMenuBarLabel?

    let settings: AppSettings
    let updateCoordinator: UpdateCoordinator

    private let stockService: any StockPriceServiceProtocol
    private let holdingsSyncServiceFactory: ((TrackedPersonProfile) -> any HoldingsSyncServiceProtocol)?
    private let outstandingSyncServiceFactory: () -> any IssuerOutstandingSyncServiceProtocol
    private let marketHours: any MarketHoursServiceProtocol
    private let dailyRecordTracker: DailyRecordTracker
    private let gainThresholdNotificationService: GainThresholdNotificationService
    private let dayCloseSummaryNotificationService: DayCloseSummaryNotificationService
    private let intradayGainSampleStore: IntradayGainSampleStore
    private let netWorthMilestoneTracker: NetWorthMilestoneTracker
    private var refreshTask: Task<Void, Never>?
    private var refreshGeneration = 0
    private var pendingInitialRefresh = false
    private struct ClosingRecovery {
        let generation: Int
        var windowElapsed = false
        var retryUsed = false
    }
    private var closingRecovery: ClosingRecovery?
    private var pendingClosingDate: Date?
    private var closingWindowElapsed = false
    private var closingRetryTask: Task<Void, Never>?
    private var sparklineHydrationTask: Task<Void, Never>?
    private var lifecycle = UUID()
    private var holdingsToken: UUID?
    private var holdingsTasks: [UUID: Task<Void, Never>] = [:]
    // One current request plus one superseded transport may occupy each boundary.
    // Physical slots survive stop/reset until cancellation-unaware services return.
    private static let maximumPhysicalRequests = 2
    private var quoteTasks: [Int: Task<Task<Void, Never>?, Never>] = [:]
    private var summaryTasks: [UUID: Task<Void, Never>] = [:]
    private var summaryWaitingForCapacity = false
    private let sleeper: @Sendable (TimeInterval) async throws -> Void
    private var hasStarted = false
    private var lastSideEffectPersonID: String?
    private var invalidatedWidgetSnapshots: Set<String> = []
    private let dateProvider: () -> Date

    init(
        settings: AppSettings = .shared,
        stockService: any StockPriceServiceProtocol = YahooFinanceStockPriceService(),
        holdingsSyncServiceFactory: ((TrackedPersonProfile) -> any HoldingsSyncServiceProtocol)? = nil,
        outstandingSyncServiceFactory: @escaping () -> any IssuerOutstandingSyncServiceProtocol = { PublishedOutstandingService() },
        marketHours: any MarketHoursServiceProtocol = MarketHoursService(),
        dailyRecordTracker: DailyRecordTracker? = nil,
        gainThresholdNotificationService: GainThresholdNotificationService? = nil,
        dayCloseSummaryNotificationService: DayCloseSummaryNotificationService? = nil,
        intradayGainSampleStore: IntradayGainSampleStore? = nil,
        netWorthMilestoneTracker: NetWorthMilestoneTracker? = nil,
        dateProvider: @escaping () -> Date = { .now },
        updateCoordinator: UpdateCoordinator? = nil,
        sleeper: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        self.settings = settings
        self.updateCoordinator = updateCoordinator ?? UpdateCoordinator(settings: settings)
        self.stockService = stockService
        self.holdingsSyncServiceFactory = holdingsSyncServiceFactory
        self.outstandingSyncServiceFactory = outstandingSyncServiceFactory
        self.marketHours = marketHours
        self.dailyRecordTracker = dailyRecordTracker ?? DailyRecordTracker()
        self.gainThresholdNotificationService = gainThresholdNotificationService ?? GainThresholdNotificationService()
        self.dayCloseSummaryNotificationService = dayCloseSummaryNotificationService ?? DayCloseSummaryNotificationService()
        self.intradayGainSampleStore = intradayGainSampleStore ?? IntradayGainSampleStore()
        self.netWorthMilestoneTracker = netWorthMilestoneTracker ?? NetWorthMilestoneTracker()
        self.marketClock = dateProvider()
        self.dateProvider = dateProvider
        self.sleeper = sleeper
        self.enabledNotificationThresholdIDs = self.gainThresholdNotificationService.enabledThresholdIDs(
            for: settings.selectedPersonID
        )
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        // Surface last RTH sparkline before the first quote returns (overnight / person switch).
        syncIntradaySamplesFromStore()
        // Seed WidgetKit with the selected person + last sparkline before quotes return.
        publishWidgetBridge()
        // Fill today's sparkline from Yahoo day-chart history (not live RTH collection alone).
        beginSparklineHydration()
        let token = lifecycle
        let sleep = sleeper
        // Capture the observed session before any network suspension. The timer owns
        // session transitions; even a cancellation-unaware quote cannot hold the clock.
        var sessionClose = currentRegularClose()
        var closeWindowStarted = false
        var closeWindowFinished = false
        beginHoldingsSync(force: false, onStart: true)
        pendingInitialRefresh = beginRefresh(force: false) == nil && !isLoading
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                guard self?.lifecycle == token else { return }
                self?.advanceTradingClock()
                let now = self?.marketClock ?? .distantPast
                let isOpen = self?.marketHours.isQuotable(at: now) ?? false
                if isOpen {
                    let newClose = self?.marketHours.regularCloseDate(on: now)
                    if newClose != sessionClose {
                        sessionClose = newClose
                        closeWindowStarted = false
                        closeWindowFinished = false
                        self?.clearClosingRecovery()
                        self?.beginHoldingsSync(force: false)
                        self?.beginRefresh(force: true)
                    }
                    let interval = self?.refreshSleepInterval() ?? 30
                    let untilClose = sessionClose?.timeIntervalSince(now) ?? interval
                    do { try await sleep(max(0.5, min(interval, untilClose))) }
                    catch { return }
                    guard !Task.isCancelled, self?.lifecycle == token else { return }
                    if self?.marketHours.isQuotable(at: self?.dateProvider() ?? now) == true {
                        self?.beginHoldingsSync(force: false)
                        self?.beginRefresh(force: false)
                    }
                    continue
                }

                if let close = sessionClose, now >= close, !closeWindowStarted {
                    closeWindowStarted = true
                    self?.beginClosingRefresh(on: close)
                    // One bounded recovery window. The timer keeps advancing even
                    // when either the pre-close or the closing request never returns.
                    do { try await sleep(30) } catch { return }
                    continue
                }
                if closeWindowStarted, !closeWindowFinished {
                    closeWindowFinished = true
                    self?.finishClosingWindow()
                }
                self?.beginPendingSummary()
                let interval = self?.offMarketSleepInterval() ?? 300
                do { try await sleep(interval) } catch { return }
            }
        }
    }

    private func beginClosingRefresh(on close: Date) {
        // Admission can wait behind the initial and holdings-triggered requests.
        // Keep one obligation; physical completions retry admission without polling.
        pendingClosingDate = close
        admitPendingClosingRefreshIfPossible()
    }

    private func admitPendingClosingRefreshIfPossible() {
        guard let close = pendingClosingDate, hasStarted else { return }
        let now = dateProvider()
        guard now >= close else { return }
        if marketHours.isQuotable(at: now)
            || marketHours.nextOpenDate(from: close).map({ now >= $0 }) == true {
            pendingClosingDate = nil
            return
        }
        guard beginRefresh(force: true) != nil else { return }
        pendingClosingDate = nil
        closingRecovery = ClosingRecovery(generation: refreshGeneration, windowElapsed: closingWindowElapsed)
    }

    private func finishClosingWindow() {
        closingWindowElapsed = true
        guard var recovery = closingRecovery, recovery.generation == refreshGeneration else { return }
        recovery.windowElapsed = true
        if errorMessage != nil {
            recovery.retryUsed = true
            closingRecovery = recovery
            beginRefresh(force: true)
        } else {
            closingRecovery = recovery
        }
    }

    private func scheduleLateClosingRetryIfNeeded(generation: Int) {
        guard var recovery = closingRecovery, recovery.generation == generation,
              recovery.windowElapsed, !recovery.retryUsed else { return }
        recovery.retryUsed = true
        closingRecovery = recovery
        let token = lifecycle, sleep = sleeper
        closingRetryTask = Task { [weak self] in
            defer {
                if self?.closingRecovery?.generation == generation { self?.closingRetryTask = nil }
            }
            do { try await sleep(30) } catch { return }
            guard !Task.isCancelled, self?.lifecycle == token,
                  self?.refreshGeneration == generation,
                  self?.marketHours.isQuotable(at: self?.dateProvider() ?? .now) == false else { return }
            self?.beginRefresh(force: true)
        }
    }

    private func clearClosingRecovery() {
        closingRetryTask?.cancel()
        closingRetryTask = nil
        closingRecovery = nil
        pendingClosingDate = nil
        closingWindowElapsed = false
    }

    private func currentRegularClose() -> Date? {
        let now = dateProvider()
        return marketHours.isQuotable(at: now) ? marketHours.regularCloseDate(on: now) : nil
    }

    func stop() {
        clearClosingRecovery()
        lifecycle = UUID()
        refreshGeneration += 1
        refreshTask?.cancel()
        refreshTask = nil
        sparklineHydrationTask?.cancel()
        pendingInitialRefresh = false
        holdingsTasks.values.forEach { $0.cancel() }
        holdingsToken = nil
        quoteTasks.values.forEach { $0.cancel() }
        summaryWaitingForCapacity = false
        summaryTasks.values.forEach { $0.cancel() }
        isLoading = false
        isSyncingHoldings = false
        hasStarted = false
        let people = Set([settings.selectedPersonID, lastSideEffectPersonID].compactMap { $0 })
        for personID in people {
            gainThresholdNotificationService.resetRuntimeState(for: personID)
            dayCloseSummaryNotificationService.resetRuntimeState(for: personID)
        }
    }

    func refresh(force: Bool = false) async {
        guard let task = beginRefresh(force: force) else { return }
        let summary = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        // Preserve awaitable day-close completion for explicit refresh callers,
        // without retaining a quote worker throughout that delivery.
        await withTaskCancellationHandler {
            await summary?.value
        } onCancel: {
            summary?.cancel()
        }
    }

    @discardableResult
    private func beginScheduledRefresh(force: Bool) -> AsyncStream<Void> {
        let (completion, continuation) = AsyncStream<Void>.makeStream()
        if beginRefresh(force: force, quotesCompleted: { continuation.finish() }) == nil {
            continuation.finish()
        }
        return completion
    }

    @discardableResult
    private func beginRefresh(force: Bool, quotesCompleted: (() -> Void)? = nil) -> Task<Task<Void, Never>?, Never>? {
        if isLoading, !force { return nil }
        guard quoteTasks.count < Self.maximumPhysicalRequests else { return nil }
        pendingInitialRefresh = false
        refreshGeneration += 1
        let generation = refreshGeneration, token = lifecycle
        let personID = settings.selectedPersonID
        let symbols = settings.holdings.map(\.symbol)
        let stock = stockService, thresholds = gainThresholdNotificationService
        let name = settings.selectedProfile.possessiveName
        isLoading = true
        errorMessage = nil
        let task = Task { [weak self] () -> Task<Void, Never>? in
            defer {
                quotesCompleted?()
                self?.finishQuoteTask(generation: generation, token: token)
            }
            guard !Task.isCancelled else { return nil }
            do {
                let quotes = try await stock.fetchQuotes(for: symbols)
                guard !Task.isCancelled,
                      let accepted = self?.acceptQuotes(quotes, generation: generation, token: token, personID: personID) else { return nil }
                quotesCompleted?()
                let summary = self?.beginPendingSummary()
                // Synchronous observations preserve acceptance order. The service owns
                // bounded coalesced delivery workers, so polling never awaits a gain alert.
                thresholds.observeUpdate(paperGain: accepted.combinedPaperGain,
                    personID: personID, possessiveName: name, at: accepted.lastUpdated,
                    isQuotable: accepted.isQuotable)
                return summary
            } catch {
                guard !Task.isCancelled else { return nil }
                let summary = self?.acceptQuoteFailure(error, generation: generation, token: token, personID: personID)
                quotesCompleted?()
                return summary
            }
        }
        quoteTasks[generation] = task
        return task
    }

    private func finishQuoteTask(generation: Int, token: UUID) {
        quoteTasks.removeValue(forKey: generation)
        if lifecycle == token, generation == refreshGeneration { isLoading = false }
        // Even a superseded transport releases capacity for the current lifecycle's
        // obligation. stop/reset clears that obligation before any old tail resumes.
        admitPendingClosingRefreshIfPossible()
        // Rapid switches can fill both slots before the latest person starts.
        // Off market, the next scheduled attempt might be days away.
        if pendingInitialRefresh { beginRefresh(force: false) }
    }

    private func acceptQuotes(_ quotes: [StockQuote], generation: Int, token: UUID, personID: String) -> GainsSnapshot? {
        guard lifecycle == token, generation == refreshGeneration,
              settings.selectedPersonID == personID else { return nil }
        // Counts may have changed while Yahoo was suspended. Use the current accepted settings.
        let holdings = settings.holdings
        let quoteBySymbol = Dictionary(quotes.map { ($0.symbol, $0) }, uniquingKeysWith: { _, newer in newer })
        let gains = holdings.compactMap { holding -> HoldingGain? in
            guard let quote = quoteBySymbol[holding.symbol] else { return nil }
            return HoldingGain(id: holding.id, symbol: holding.symbol, displayName: holding.displayName,
                               shareCount: holding.shareCount, quote: quote, optionCount: holding.optionCount)
        }
        guard gains.count == holdings.count else {
            errorMessage = "Incomplete quote data received."
            scheduleLateClosingRetryIfNeeded(generation: generation)
            hasStaleData = snapshot != nil
            isLoading = false
            advanceTradingClock()
            beginPendingSummary()
            return nil
        }
        let now = dateProvider()
        marketClock = now
        let accepted = GainsSnapshot(holdings: gains, lastUpdated: now, tradingSession: marketHours.currentSession(at: now))
        snapshot = accepted
        hasStaleData = false
        isLoading = false
        processSnapshotSideEffects(accepted)
        return accepted
    }

    private func acceptQuoteFailure(_ error: Error, generation: Int, token: UUID, personID: String) -> Task<Void, Never>? {
        guard lifecycle == token, generation == refreshGeneration,
              settings.selectedPersonID == personID else { return nil }
        errorMessage = error.localizedDescription
        scheduleLateClosingRetryIfNeeded(generation: generation)
        hasStaleData = snapshot != nil
        isLoading = false
        advanceTradingClock()
        return beginPendingSummary()
    }

    func syncHoldingsIfNeeded(force: Bool = false) async {
        let task = beginHoldingsSync(force: force)
        await withTaskCancellationHandler { await task?.value } onCancel: { task?.cancel() }
    }

    func syncHoldingsFromSEC() async {
        await syncHoldingsIfNeeded(force: true)
    }

    @discardableResult
    private func beginHoldingsSync(force: Bool, onStart: Bool = false) -> Task<Void, Never>? {
        #if MUSKOMETER_TEST_HOST
        guard holdingsSyncServiceFactory != nil else { return nil }
        #endif
        // The shared document can advance while a different person is selected.
        // Re-read it on start/switch. The store enforces one daily network attempt.
        let readSharedFile = onStart && holdingsSyncServiceFactory == nil && !settings.hasManualHoldings
        guard !isSyncingHoldings, force || readSharedFile || settings.needsHoldingsSync,
              holdingsTasks.count < Self.maximumPhysicalRequests else { return nil }
        let token = UUID(), epoch = lifecycle
        holdingsToken = token
        isSyncingHoldings = true
        holdingsSyncMessage = nil
        holdingsOwnershipChangeMessage = nil
        let profile = settings.selectedProfile
        let originalHoldings = settings.holdings
        let service = holdingsSyncServiceFactory?(profile) ?? PublishedHoldingsService(profile: profile, force: force)
        let outstanding = outstandingSyncServiceFactory()
        let task = Task { [weak self] in
            defer { self?.finishHoldingsTask(token: token, epoch: epoch) }
            guard !Task.isCancelled else { return }
            do {
                let result = try await service.syncHoldings()
                guard !Task.isCancelled else { return }
                let refresh = self?.acceptHoldings(result, profile: profile, original: originalHoldings, token: token, epoch: epoch)
                if let refresh { for await _ in refresh {} }
            } catch {
                guard !Task.isCancelled, self?.holdingsToken == token, self?.lifecycle == epoch else { return }
                self?.settings.recordHoldingsSyncAttempt()
                self?.holdingsSyncMessage = "SEC sync failed: \(error.localizedDescription)"
            }
            guard !Task.isCancelled, self?.holdingsToken == token, self?.lifecycle == epoch else { return }
            let facts = await outstanding.fetchOutstanding(for: profile.holdingSpecs)
            guard !Task.isCancelled, self?.holdingsToken == token, self?.lifecycle == epoch,
                  self?.settings.selectedPersonID == profile.id else { return }
            for (symbol, fact) in facts {
                self?.settings.applyOutstandingFact(fact, for: symbol)
            }
        }
        holdingsTasks[token] = task
        return task
    }

    private func finishHoldingsTask(token: UUID, epoch: UUID) {
        holdingsTasks.removeValue(forKey: token)
        // Two cancelled requests may still have occupied both slots at restart.
        // Recheck the current person's eligibility when a stale request returns.
        guard lifecycle == epoch else {
            if hasStarted { beginHoldingsSync(force: false, onStart: true) }
            return
        }
        guard holdingsToken == token else { return }
        holdingsToken = nil
        isSyncingHoldings = false
    }

    private func acceptHoldings(_ result: HoldingsSyncResult, profile: TrackedPersonProfile, original: [PortfolioHolding], token: UUID, epoch: UUID) -> AsyncStream<Void>? {
        guard lifecycle == epoch, holdingsToken == token, settings.selectedPersonID == profile.id else { return nil }
        // Apply the whole filing or none of it. An older request must not
        // overwrite a manual edit made while the feed was loading.
        guard settings.holdings == original else {
            settings.recordHoldingsSyncAttempt()
            holdingsSyncMessage = "Kept your edits because holdings changed during the SEC check. Sync again to replace them."
            return nil
        }
        let symbols = profile.expectedSymbols
        let prior = Dictionary(uniqueKeysWithValues: original.map { ($0.symbol, $0.shareCount) })
        if settings.applyHoldingsSync(result) {
            holdingsSyncMessage = "Holdings synced (\(symbols.sorted().joined(separator: ", ")))."
            let current = Dictionary(uniqueKeysWithValues: symbols.map { ($0, settings.shareCount(for: $0)) })
            holdingsOwnershipChangeMessage = Self.ownershipChangeToast(prior: prior, current: current)
            // A changed accepted result has one refresh owner, including during the initial fetch.
            guard original != settings.holdings else {
                // Replacing an override can restore automatic widget updates
                // even when the actual number of shares is unchanged.
                publishWidgetBridge()
                return nil
            }
            holdingsDidChange()
            return beginScheduledRefresh(force: true)
        }
        let missing = symbols.subtracting(result.sharesBySymbol.keys).sorted().joined(separator: ", ")
        guard !missing.isEmpty else {
            holdingsSyncMessage = "Couldn’t verify this update. Previous counts kept."
            return nil
        }
        holdingsSyncMessage = "Couldn’t verify \(missing) from SEC filings. Previous counts kept. Review the filings if this repeats."
        return nil
    }

    static func ownershipChangeToast(
        prior: [String: Int64],
        current: [String: Int64]
    ) -> String? {
        let symbols = Set(prior.keys).union(current.keys).sorted()
        var parts: [String] = []
        for symbol in symbols {
            let before = prior[symbol] ?? 0
            let after = current[symbol] ?? 0
            guard before != after else { continue }
            parts.append(
                "\(symbol) \(CurrencyFormatter.formatShareCount(before)) → \(CurrencyFormatter.formatShareCount(after))"
            )
        }
        guard !parts.isEmpty else { return nil }
        return "Ownership updated: " + parts.joined(separator: " · ")
    }

    /// Market-cap parity presentation for the TSLA/SPCX merger card (Elon-only).
    /// Uses live snapshot quotes + settings outstanding (bundled defaults when never synced).
    var mergerParityPresentation: MergerParityPresentation? {
        guard settings.selectedProfile.supportsMergerMarketCapParity else { return nil }
        guard let snapshot else { return nil }
        guard let tsla = snapshot.holdings.first(where: { $0.symbol == "TSLA" }),
              let spcx = snapshot.holdings.first(where: { $0.symbol == "SPCX" }) else {
            return nil
        }
        return MergerMarketCapParity.presentation(
            tslaPrice: tsla.quote.currentPrice,
            spcxPrice: spcx.quote.currentPrice,
            tslaOutstanding: settings.sharesOutstanding(for: "TSLA"),
            spcxOutstanding: settings.sharesOutstanding(for: "SPCX")
        )
    }

    /// Switches the tracked person, reloads person-scoped UI state, and refreshes quotes.
    func selectPerson(id: String) {
        let previous = settings.selectedPersonID
        settings.selectPerson(id: id)
        guard settings.selectedPersonID != previous else { return }
        resetSelectedPersonDisplay(afterReset: false)
    }

    /// A reset or switch invalidates the last quote totals before the next
    /// publication. If the network is offline they must not remain shareable.
    func resetSelectedPersonDisplay(afterReset: Bool = true) {
        if afterReset { invalidatedWidgetSnapshots.insert(settings.selectedPersonID) }
        snapshot = nil
        hasStaleData = false
        errorMessage = nil
        holdingsSyncMessage = nil
        holdingsOwnershipChangeMessage = nil
        reloadPersistedDisplayState()
    }

    /// Reprice cached quotes without presenting them as a new observation.
    /// Historical gain samples have no per-symbol prices to recalculate from.
    func holdingsDidChange() {
        let personID = settings.selectedPersonID
        gainThresholdNotificationService.resetObservationBaselines(for: personID)
        activeMilestone = nil
        trillionEasterEggMessage = nil
        intradayGainSampleStore.clear(for: personID)
        intradaySamples = []
        if let previous = snapshot {
            let holdings = previous.holdings.map {
                HoldingGain(id: $0.id, symbol: $0.symbol, displayName: $0.displayName,
                            shareCount: settings.shareCount(for: $0.symbol), quote: $0.quote,
                            optionCount: settings.optionCount(for: $0.symbol, personID: personID))
            }
            snapshot = GainsSnapshot(holdings: holdings, lastUpdated: previous.lastUpdated,
                                     tradingSession: previous.tradingSession)
        }
        publishWidgetBridge()
        if hasStarted { beginSparklineHydration() }
    }

    /// Outstanding provenance line for the parity card (“TSLA … · SPCX …”).
    var mergerParityOutstandingCaption: String {
        let tsla = settings.outstandingProvenanceCaption(for: "TSLA")
        let spcx = settings.outstandingProvenanceCaption(for: "SPCX")
        return "TSLA \(tsla) · SPCX \(spcx)"
    }

    var menuBarTitle: String {
        guard let snapshot else {
            return isLoading ? "…" : "—"
        }

        switch settings.menuBarDisplayMode {
        case .combinedDollars:
            return CurrencyFormatter.formatCurrency(snapshot.combinedPaperGain)
        case .combinedPercent:
            return CurrencyFormatter.formatPercent(snapshot.combinedPercentChange)
        case .splitDollars:
            return Self.formatSplitMenuBarTitle(
                snapshot.holdings.map { CurrencyFormatter.formatCurrency($0.paperGain) }
            )
        case .splitPercent:
            return Self.formatSplitMenuBarTitle(
                snapshot.holdings.map { CurrencyFormatter.formatPercent($0.percentChange) }
            )
        case .totalWorth:
            return CurrencyFormatter.formatMarketValue(snapshot.combinedMarketValue)
        }
    }

    var menuBarAccessibilityValue: String {
        let name = settings.selectedProfile.displayName
        guard snapshot != nil else { return isLoading ? "\(name), loading" : "\(name), quotes unavailable" }
        var value = "\(name), \(settings.menuBarDisplayMode.label), \(menuBarTitle)"
        if hasStaleData {
            value += ", stale quotes"
            if let timestamp = quoteAsOfLabel { value += ", \(timestamp)" }
        }
        return value
    }

    var gainColor: GainColor {
        guard let snapshot else { return .neutral }
        if settings.menuBarDisplayMode == .totalWorth { return .neutral }
        if snapshot.combinedPaperGain > 0 { return .positive }
        if snapshot.combinedPaperGain < 0 { return .negative }
        return .neutral
    }

    /// Capture the current status-item presentation for the duration of an open popover.
    func freezeMenuBarLabelForOpenPopover() {
        guard frozenMenuBarLabel == nil else { return }
        frozenMenuBarLabel = FrozenMenuBarLabel(
            title: menuBarTitle,
            gainColor: gainColor,
            showsLoadingIndicator: isLoading && snapshot == nil
        )
    }

    /// Resume live status-item sizing after the popover closes.
    func unfreezeMenuBarLabelAfterPopoverClose() {
        frozenMenuBarLabel = nil
    }

    struct FrozenMenuBarLabel: Equatable {
        let title: String
        let gainColor: GainColor
        let showsLoadingIndicator: Bool
    }

    private var quoteAsOfLabel: String? {
        guard let snapshot else { return nil }
        return MarketStatusFormatter.quoteAsOfLabel(for: snapshot, marketHours: marketHours)
    }

    var marketCloseStatusLabel: String? {
        snapshot?.tradingSession == .closed ? quoteAsOfLabel : nil
    }

    var marketStatusLabel: String? {
        guard let snapshot else { return nil }
        if hasStaleData || snapshot.tradingSession == .closed {
            return quoteAsOfLabel ?? MarketStatusFormatter.sessionStatusLabel(for: snapshot.tradingSession)
        }
        return MarketStatusFormatter.sessionStatusLabel(for: snapshot.tradingSession)
    }

    var marketStatusDetail: String? {
        guard let snapshot, snapshot.tradingSession == .closed else { return nil }
        guard let nextOpen = marketHours.nextOpenDate(from: marketClock) else { return nil }
        return MarketStatusFormatter.nextOpenLabel(for: nextOpen)
    }

    var menuBarTooltip: String {
        guard let snapshot else {
            return isLoading ? "Muskometer — loading…" : "Muskometer"
        }

        var lines = ["Muskometer — \(settings.selectedProfile.displayName)",
                     "⌥-click to cycle display · \(settings.menuBarDisplayMode.label)"]
        if settings.menuBarDisplayMode == .totalWorth {
            lines.append("Total worth: \(CurrencyFormatter.formatMarketValue(snapshot.combinedMarketValue))")
        }
        for holding in snapshot.holdings {
            let gain = CurrencyFormatter.formatCurrency(holding.paperGain)
            let percent = CurrencyFormatter.formatPercent(holding.percentChange)
            lines.append("\(holding.symbol): \(gain) (\(percent))")
        }
        if snapshot.holdings.count > 1 {
            lines.append("Combined: \(CurrencyFormatter.formatCurrency(snapshot.combinedPaperGain))")
        }
        if hasStaleData { lines.append("Stale quotes. Refresh in Muskometer to retry.") }
        if let timestamp = quoteAsOfLabel { lines.append(timestamp) }
        if let detail = marketStatusDetail {
            lines.append(detail)
        }
        return lines.joined(separator: "\n")
    }

    var shouldDimMenuBarLabel: Bool {
        guard let snapshot else { return false }
        if settings.menuBarDisplayMode == .totalWorth { return false }
        return snapshot.tradingSession == .closed
    }

    func copyShareToPasteboard(_ pasteboard: NSPasteboard = .general) -> Bool {
        guard let snapshot else { return false }

        let parity = shareParityPresentation
        return ShareImageExporter.copyToPasteboard(
            snapshot: snapshot,
            profile: settings.selectedProfile,
            format: settings.shareFormat,
            intradaySamples: intradaySamples,
            parity: parity,
            isStale: hasStaleData,
            pasteboard: pasteboard
        )
    }

    /// Opens the system share sheet with the current share format (image or text).
    @discardableResult
    func presentSystemShare() -> Bool {
        guard let snapshot else { return false }
        let parity = shareParityPresentation
        let items = ShareImageExporter.shareItems(
            snapshot: snapshot,
            profile: settings.selectedProfile,
            format: settings.shareFormat,
            intradaySamples: intradaySamples,
            parity: parity,
            isStale: hasStaleData
        )
        return ShareSheetPresenter.present(items: items)
    }

    private var shareParityPresentation: MergerParityPresentation? {
        guard settings.selectedProfile.supportsMergerMarketCapParity,
              settings.showMergerParityCard else { return nil }
        return mergerParityPresentation
    }

    func clearActiveMilestone() {
        activeMilestone = nil
    }

    func reloadPersistedDisplayState() {
        let restart = hasStarted
        stop()
        defer { if restart { start() } }
        let personID = settings.selectedPersonID
        notificationAuthorizationMessage = nil
        enabledNotificationThresholdIDs = gainThresholdNotificationService.enabledThresholdIDs(for: personID)
        intradayGainSampleStore.reloadFromDefaults(for: personID)
        syncIntradaySamplesFromStore()
        gainThresholdNotificationService.resetRuntimeState(for: personID)
        dailyRecordTracker.resetRuntimeState(for: personID)
        activeMilestone = nil
        trillionEasterEggMessage = nil
        dailyRecordsSnapshot = dailyRecordTracker.snapshot(for: personID)
    }

    func setNotificationThresholdEnabled(_ thresholdID: String, enabled: Bool) {
        var ids = gainThresholdNotificationService.enabledThresholdIDs(for: settings.selectedPersonID)
        if enabled {
            ids.insert(thresholdID)
        } else {
            ids.remove(thresholdID)
        }
        let now = dateProvider()
        var baseline: (paperGain: Double, date: Date)?
        if enabled, let snapshot, !hasStaleData, snapshot.isQuotable,
           marketHours.isQuotable(at: now), marketHours.isQuotable(at: snapshot.lastUpdated),
           marketHours.quoteDay(at: now)?.contains(snapshot.lastUpdated) == true {
            baseline = (snapshot.combinedPaperGain, snapshot.lastUpdated)
        }
        gainThresholdNotificationService.setEnabledThresholdIDs(ids, for: settings.selectedPersonID, baseline: baseline)
        enabledNotificationThresholdIDs = ids
        if enabled || ids.isEmpty && !settings.notifyDayCloseSummary {
            refreshNotificationAuthorizationMessageIfNeeded()
        }
    }

    func setNotifyDayCloseSummaryEnabled(_ enabled: Bool) {
        settings.notifyDayCloseSummary = enabled
        if enabled || enabledNotificationThresholdIDs.isEmpty {
            refreshNotificationAuthorizationMessageIfNeeded()
        }
    }

    /// Refreshes the denied-auth hint when any gain threshold is enabled (e.g. Alerts tab appear).
    /// Uses `requestIfNeeded`, which only prompts when status is notDetermined.
    func refreshNotificationAuthorizationMessageIfNeeded() {
        guard !enabledNotificationThresholdIDs.isEmpty || settings.notifyDayCloseSummary else {
            notificationAuthorizationMessage = nil
            return
        }
        let epoch = lifecycle
        Task { @MainActor [weak self] in
            let granted = await NotificationAuthorization.requestIfNeeded()
            guard let self, self.lifecycle == epoch else { return }
            // Thresholds may have been cleared while awaiting auth status.
            guard !enabledNotificationThresholdIDs.isEmpty || settings.notifyDayCloseSummary else {
                notificationAuthorizationMessage = nil
                return
            }
            notificationAuthorizationMessage = granted ? nil : NotificationAuthorization.deniedHint
        }
    }

    private func processSnapshotSideEffects(_ snapshot: GainsSnapshot) {
        let personID = settings.selectedPersonID

        if let lastPersonID = lastSideEffectPersonID, lastPersonID != personID {
            reloadPersonScopedDisplayState(for: personID)
        }
        lastSideEffectPersonID = personID

        dailyRecordsSnapshot = dailyRecordTracker.update(
            personID: personID,
            paperGain: snapshot.combinedPaperGain,
            at: snapshot.lastUpdated,
            isQuotable: snapshot.isQuotable
        )

        intradayGainSampleStore.append(
            personID: personID,
            combinedPaperGain: snapshot.combinedPaperGain,
            at: snapshot.lastUpdated
        )
        syncIntradaySamplesFromStore()

        let previousZone = activeMilestone == nil ? nil : netWorthMilestoneTracker.currentZone(for: personID)
        let event = netWorthMilestoneTracker.update(
            netWorth: snapshot.combinedMarketValue,
            personID: personID,
            at: snapshot.lastUpdated
        )
        let zone = netWorthMilestoneTracker.currentZone(for: personID)
        // A background crossing may be reversed before the popover is opened.
        if previousZone != zone { activeMilestone = nil }
        if zone != .belowOneTrillion { trillionEasterEggMessage = nil }
        switch event {
        case .celebration(let milestone): activeMilestone = milestone
        case .fellBelowTrillion(let message): trillionEasterEggMessage = message
        case nil: break
        }

        publishWidgetBridge()
    }

    /// Mirrors every tracked person (holdings + sparkline) into the App Group for WidgetKit.
    /// Widgets pick a person per instance; the menu bar selection stays independent.
    private func publishWidgetBridge() {
        guard AppGroup.containerURL != nil else { return }
        let selectedID = settings.selectedPersonID
        let selectedSamples = intradaySamples
        let people: [WidgetPersonPayload] = TrackedPersonProfile.registry.map { profile in
            let samples = profile.id == selectedID
                ? selectedSamples
                : intradayGainSampleStore.persistedSamples(for: profile.id)
            let personSnapshot: WidgetSnapshotPayload? = {
                guard profile.id == selectedID, let snapshot else { return nil }
                return WidgetBridge.snapshotPayload(from: snapshot)
            }()
            return WidgetPersonPayload(
                personID: profile.id,
                displayName: profile.displayName,
                possessiveName: profile.possessiveName,
                tagline: profile.tagline,
                holdings: settings.holdings(for: profile.id).map {
                    WidgetHoldingSpec(
                        symbol: $0.symbol,
                        displayName: $0.displayName,
                        shareCount: $0.shareCount, optionCount: $0.optionCount
                    )
                },
                snapshot: personSnapshot,
                sparklineSamples: samples,
                manualHoldings: settings.usesManualHoldings(for: profile.id),
                holdingsCheckedAt: settings.holdingsCheckedAt(for: profile.id),
                ownershipBasis: HoldingsFeed.currentVersion
            )
        }
        if WidgetBridge.publishCatalog(people: people, menuletPersonID: selectedID,
                                       invalidatingSnapshotsFor: invalidatedWidgetSnapshots) {
            invalidatedWidgetSnapshots.removeAll()
        }
    }

    private func advanceTradingClock() {
        let now = dateProvider()
        marketClock = now
        dailyRecordsSnapshot = dailyRecordTracker.advanceClock(personID: settings.selectedPersonID, at: now)
        // Clock-only observations invalidate yesterday's pending gain alerts without
        // claiming a fresh price or creating a threshold crossing.
        gainThresholdNotificationService.observeUpdate(paperGain: snapshot?.combinedPaperGain ?? 0,
            personID: settings.selectedPersonID, possessiveName: settings.selectedProfile.possessiveName,
            at: now, isQuotable: false)
        if let previous = snapshot {
            // The timer can enter a new session before the opening request
            // completes. Keep yesterday's figures visibly stale until it does.
            if let day = marketHours.quoteDay(at: now),
               let observed = marketHours.quoteDate(at: previous.lastUpdated),
               !day.contains(observed) {
                hasStaleData = true
            }
            snapshot = GainsSnapshot(holdings: previous.holdings, lastUpdated: previous.lastUpdated,
                                     tradingSession: marketHours.currentSession(at: now))
        }
        syncIntradaySamplesFromStore()
    }

    @discardableResult
    private func beginPendingSummary() -> Task<Void, Never>? {
        let personID = settings.selectedPersonID
        guard let finalized = dailyRecordTracker.peekPendingFinalizedDay(for: personID) else { return nil }
        guard summaryTasks.count < Self.maximumPhysicalRequests else {
            summaryWaitingForCapacity = true
            return nil
        }
        summaryWaitingForCapacity = false
        let service = dayCloseSummaryNotificationService
        let tracker = dailyRecordTracker
        let name = settings.selectedProfile.possessiveName
        let enabled = settings.notifyDayCloseSummary
        let token = lifecycle, id = UUID()
        let task = Task { [weak self] in
            defer {
                self?.summaryTasks.removeValue(forKey: id)
                // Only a superseded delivery can unblock a newer lifecycle.
                // A delivery failure must not trigger its own retry.
                if self?.lifecycle != token, self?.summaryWaitingForCapacity == true {
                    self?.summaryWaitingForCapacity = false
                    self?.beginPendingSummary()
                }
            }
            guard !Task.isCancelled, self?.lifecycle == token else { return }
            let outcome = await service.deliverIfNeeded(finalized: finalized, personID: personID,
                                                       possessiveName: name, enabled: enabled)
            guard !Task.isCancelled, self?.lifecycle == token else { return }
            if outcome == .delivered || outcome == .skipped {
                tracker.consumePendingFinalizedDay(for: personID, matching: finalized)
            }
        }
        summaryTasks[id] = task
        return task
    }

    private func reloadPersonScopedDisplayState(for personID: String) {
        intradayGainSampleStore.reloadFromDefaults(for: personID)
        syncIntradaySamplesFromStore()
    }

    /// Keep a prior close's chart overnight, but never scrub it against another
    /// session's prices if the new history request fails or finishes late.
    func syncIntradaySamplesFromStore() {
        let stored = intradayGainSampleStore.loadSamples(for: settings.selectedPersonID)
        let reference = snapshot?.lastUpdated ?? dateProvider()
        guard !stored.isEmpty, let day = marketHours.quoteDay(at: reference) else {
            intradaySamples = stored
            return
        }
        intradaySamples = stored.filter { day.contains($0.timestamp) }
    }

    /// Hydrates today's sparkline from Yahoo 5m day-chart closes.
    /// Combine intraday positions at their own ticker prices.
    private func beginSparklineHydration() {
        // Keep a single physical request, even if cancellation is slow. Its
        // completion picks up the latest selection after any number of restarts.
        guard sparklineHydrationTask == nil else { return }
        let personID = settings.selectedPersonID
        let symbols = settings.holdings.map(\.symbol)
        let epoch = lifecycle
        let priceService = stockService
        sparklineHydrationTask = Task { [weak self] in
            defer {
                self?.sparklineHydrationTask = nil
                if self?.hasStarted == true, self?.lifecycle != epoch {
                    self?.beginSparklineHydration()
                }
            }
            guard !Task.isCancelled,
                  let series = try? await priceService.fetchIntradaySeries(for: symbols),
                  !Task.isCancelled, let self, self.lifecycle == epoch,
                  self.settings.selectedPersonID == personID else { return }
            // SEC or manual edits can change counts while Yahoo is in flight.
            let history = SparklineHydrator.combinedSamples(
                holdings: self.settings.holdings.map { HoldingValuation(symbol: $0.symbol, shareCount: $0.shareCount, optionCount: $0.optionCount) },
                seriesBySymbol: series
            )
            guard self.intradayGainSampleStore.mergeHistory(history, for: personID) else { return }
            self.syncIntradaySamplesFromStore()
            self.publishWidgetBridge()
        }
    }

    private func offMarketSleepInterval() -> TimeInterval {
        let now = dateProvider()
        if let nextOpen = marketHours.nextOpenDate(from: now) {
            // Sleep until open (tiny epsilon only). A 60s floor delayed first RTH refresh.
            return max(nextOpen.timeIntervalSince(now), 0.5)
        }
        return 300
    }

    /// Settings interval during the regular session. Pre/post are not quotable (RTH-only).
    private func refreshSleepInterval() -> TimeInterval {
        TimeInterval(settings.refreshIntervalSeconds)
    }

    /// Timing for one iteration of the live refresh loop after evaluating market quotability.
    nonisolated enum OpenSessionRefreshTiming: Equatable {
        /// Market not quotable — wait off-market, then re-evaluate (do not refresh).
        case waitOffMarket
        /// First cycle of a quotable session — refresh without pre-sleep.
        case refreshImmediately
        /// Subsequent open-session cycles — sleep the interval, then refresh.
        case sleepThenRefresh
    }

    /// Decides whether to sleep before the next open-session refresh.
    /// Skip the pre-refresh sleep when first entering a quotable session (e.g. after
    /// off-market wait ends at regular open, or always-open overnight wake at open).
    nonisolated static func openSessionRefreshTiming(isQuotable: Bool, wasQuotable: Bool) -> OpenSessionRefreshTiming {
        guard isQuotable else { return .waitOffMarket }
        return wasQuotable ? .sleepThenRefresh : .refreshImmediately
    }

    enum GainColor: Equatable {
        case positive
        case negative
        case neutral
    }

    static func formatSplitMenuBarTitle(_ parts: [String], maxLength: Int = 28) -> String {
        let joined = parts.joined(separator: "/")
        return joined.truncatedMiddle(maxLength: maxLength)
    }

}
