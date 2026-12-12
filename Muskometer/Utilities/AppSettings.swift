import Foundation
import Observation

@Observable
final class AppSettings {
    static let shared = AppSettings()

    private let defaults: UserDefaults
    private let launchAtLoginManager: any LaunchAtLoginManaging

    private enum Keys {
        static let refreshInterval = "refreshIntervalSeconds"
        static let tslaShares = "tslaShareCount"
        static let spcxShares = "spcxShareCount"
        static let selectedPersonID = "selectedPersonID"
        static let menuBarDisplayMode = "menuBarDisplayMode"
        static let showMenuBarIcon = "showMenuBarIcon"
        static let showMergerParityCard = "showMergerParityCard"
        static let lastHoldingsSync = "lastHoldingsSyncDate"
        static let holdingsSyncSource = "holdingsSyncSource"
        static let launchAtLogin = "launchAtLogin"
        static let globalCopyShortcut = "globalCopyShortcut"
        static let shareFormat = "shareFormat"
        static let notifyOfAvailableUpdates = "notifyOfAvailableUpdates"
        static let notifyDayCloseSummary = "notifyDayCloseSummary"
    }

    /// Legacy unscoped ownership key (pre multi-person). Migrated onto Elon only.
    private static func legacyShareCountKey(for symbol: String) -> String {
        "shareCount_\(symbol)"
    }

    /// Ownership overrides are person-scoped so shared tickers (e.g. GOOGL for Page vs Brin) stay isolated.
    private static func shareCountKey(personID: String, symbol: String) -> String {
        "shareCount_\(personID)_\(symbol)"
    }

    private static func shareCountMemoryKey(personID: String, symbol: String) -> String {
        "\(personID)|\(symbol)"
    }

    private static func lastHoldingsSyncKey(for personID: String) -> String {
        "lastHoldingsSyncDate_\(personID)"
    }

    private static func lastHoldingsSyncAttemptKey(for personID: String) -> String {
        "lastHoldingsSyncAttemptAt_\(personID)"
    }

    private static func holdingsSyncSourceKey(for personID: String) -> String {
        "holdingsSyncSource_\(personID)"
    }

    /// Guards against re-entrant `launchAtLogin` didSet while adopting resolved service state.
    private var isSyncingLaunchAtLogin = false

    static let minRefreshInterval: TimeInterval = 60
    static let maxRefreshInterval: TimeInterval = 120
    static let defaultRefreshInterval: TimeInterval = 90
    static let holdingsSyncInterval: TimeInterval = 86_400

    var refreshIntervalSeconds: TimeInterval {
        didSet {
            let clamped = min(max(refreshIntervalSeconds, Self.minRefreshInterval), Self.maxRefreshInterval)
            guard clamped == refreshIntervalSeconds else {
                refreshIntervalSeconds = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.refreshInterval)
        }
    }

    private(set) var menuBarLabelEpoch = 0

    var menuBarDisplayMode: MenuBarDisplayMode {
        didSet {
            defaults.set(menuBarDisplayMode.rawValue, forKey: Keys.menuBarDisplayMode)
            bumpMenuBarLabelEpoch()
        }
    }

    /// Advances `menuBarDisplayMode` to the next case (⌥-click on the menu bar label).
    func cycleMenuBarDisplayMode() {
        menuBarDisplayMode = menuBarDisplayMode.next
    }

    var showMenuBarIcon: Bool {
        didSet {
            defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon)
            bumpMenuBarLabelEpoch()
        }
    }

    /// When true, the main popover shows the TSLA↔SPCX market-cap parity card (if data allows).
    var showMergerParityCard: Bool {
        didSet {
            defaults.set(showMergerParityCard, forKey: Keys.showMergerParityCard)
        }
    }

    private func bumpMenuBarLabelEpoch() {
        menuBarLabelEpoch += 1
    }

    var selectedPersonID: String {
        didSet {
            if !TrackedPersonProfile.registry.contains(where: { $0.id == selectedPersonID }) {
                selectedPersonID = TrackedPersonProfile.musk.id
                return
            }
            defaults.set(selectedPersonID, forKey: Keys.selectedPersonID)
        }
    }

    /// Person-scoped ownership overrides. Memory keys are `"personID|SYMBOL"`.
    private var manualPeople: Set<String> = [] {
        didSet { defaults.set(manualPeople.sorted(), forKey: "manualHoldingsPeople") }
    }

    var hasManualHoldings: Bool { usesManualHoldings(for: selectedPersonID) }
    func usesManualHoldings(for id: String) -> Bool { manualPeople.contains(id) }

    func holdingsCheckedAt(for id: String) -> Int64? {
        (defaults.object(forKey: "holdingsCheckedAt_\(id)") as? NSNumber)?.int64Value
    }

    func saveManualHoldings(_ edits: [String: Int64]) {
        guard !edits.isEmpty else { return }
        for (symbol, count) in edits { setShareCount(count, for: symbol) }
        manualPeople.insert(selectedPersonID)
        holdingsSyncSource = nil
        lastHoldingsSyncDate = nil
        lastHoldingsSyncAttemptAt = nil
    }

    private var optionCounts: [String: Int64] = [:]

    private(set) var shareCountsByPersonAndSymbol: [String: Int64] = [:]
    /// Issuer shares outstanding (company totals), independent of Form 4 ownership — shared by symbol.
    private(set) var sharesOutstandingBySymbol: [String: Int64] = [:]

    var selectedProfile: TrackedPersonProfile {
        TrackedPersonProfile.profile(for: selectedPersonID)
    }

    /// Persists a registry person id. Unknown ids fall back to Elon.
    func selectPerson(id: String) {
        let resolved = TrackedPersonProfile.registry.contains(where: { $0.id == id })
            ? id
            : TrackedPersonProfile.musk.id
        guard resolved != selectedPersonID else { return }
        selectedPersonID = resolved
    }

    func shareCount(for symbol: String) -> Int64 {
        shareCount(for: symbol, personID: selectedPersonID)
    }

    /// Person-scoped ownership lookup (widgets / catalog publish for non-selected people).
    func shareCount(for symbol: String, personID: String) -> Int64 {
        let key = Self.shareCountMemoryKey(personID: personID, symbol: symbol)
        if let stored = shareCountsByPersonAndSymbol[key] {
            return stored
        }
        return TrackedPersonProfile.profile(for: personID)
            .holdingSpecs
            .first { $0.symbol == symbol }?
            .defaultShareCount ?? 0
    }

    func holdings(for personID: String) -> [PortfolioHolding] {
        let profile = TrackedPersonProfile.profile(for: personID)
        return profile.holdingSpecs.map { spec in
            PortfolioHolding(
                id: spec.id,
                symbol: spec.symbol,
                displayName: spec.displayName,
                shareCount: shareCount(for: spec.symbol, personID: personID),
                optionCount: optionCount(for: spec.symbol, personID: personID)
            )
        }
    }

    func optionCount(for symbol: String, personID: String) -> Int64 {
        let key = Self.shareCountMemoryKey(personID: personID, symbol: symbol)
        return optionCounts[key] ?? 0
    }

    // A manually edited symbol represents outright shares. Unedited legs keep
    // their existing option breakdown, even if the whole person pauses sync.
    func setShareCount(_ count: Int64, for symbol: String, options: Int64 = 0) {
        let memoryKey = Self.shareCountMemoryKey(personID: selectedPersonID, symbol: symbol)
        shareCountsByPersonAndSymbol[memoryKey] = count
        if TrackedHoldingSpec.exercisePrice(for: symbol) > 0 {
            optionCounts[memoryKey] = options
            defaults.set(options, forKey: "optionShares_\(memoryKey)")
        }
        defaults.set(String(count), forKey: Self.shareCountKey(personID: selectedPersonID, symbol: symbol))
    }

    /// Issuer outstanding for market-cap parity. Prefers stored positive values, then bundled defaults.
    func sharesOutstanding(for symbol: String) -> Int64 {
        let normalized = symbol.uppercased()
        if let stored = sharesOutstandingBySymbol[normalized], stored > 0 {
            return stored
        }
        return IssuerSharesOutstanding.defaultOutstanding(for: normalized) ?? 0
    }

    /// A delayed companyfacts response must not roll the parity calculation
    /// back behind its bundled cover date or a previously accepted filing.
    func applyOutstandingFact(_ fact: IssuerOutstandingFact, for symbol: String) {
        guard fact.shares > 0, OwnershipNumber.date(fact.periodEnd) != nil,
              OwnershipNumber.date(fact.filed) != nil, fact.periodEnd <= fact.filed,
              fact.periodEnd >= (IssuerSharesOutstanding.defaultAsOfLabel(for: symbol) ?? "") else { return }
        if case let .companyfacts(period?, filed) = outstandingProvenance(for: symbol) {
            guard fact.periodEnd > period || (fact.periodEnd == period && fact.filed >= (filed ?? "")) else { return }
        }
        setSharesOutstanding(fact.shares, for: symbol,
                             provenance: .companyfacts(periodEnd: fact.periodEnd, filed: fact.filed))
    }

    /// Persists issuer outstanding when `count > 0`. Keys are independent of ownership `shareCount_*`.
    func setSharesOutstanding(
        _ count: Int64,
        for symbol: String,
        provenance: OutstandingSharesProvenance = .companyfacts(periodEnd: nil, filed: nil)
    ) {
        guard count > 0 else { return }
        let normalized = symbol.uppercased()
        sharesOutstandingBySymbol[normalized] = count
        defaults.set(String(count), forKey: IssuerSharesOutstanding.userDefaultsKey(for: normalized))
        persistOutstandingProvenance(provenance, for: normalized)
    }

    /// Provenance caption for parity / holdings UI (“bundled default · as of …” vs companyfacts).
    func outstandingProvenanceCaption(for symbol: String) -> String {
        let provenance = outstandingProvenance(for: symbol)
        return provenance.caption(defaultAsOf: IssuerSharesOutstanding.defaultAsOfLabel(for: symbol))
    }

    func outstandingProvenance(for symbol: String) -> OutstandingSharesProvenance {
        let normalized = symbol.uppercased()
        let stored = sharesOutstandingBySymbol[normalized]
        return OutstandingSharesProvenance.fromStorage(
            raw: defaults.string(forKey: IssuerSharesOutstanding.provenanceKey(for: normalized)),
            periodEnd: defaults.string(forKey: IssuerSharesOutstanding.periodEndKey(for: normalized)),
            filed: defaults.string(forKey: IssuerSharesOutstanding.filedKey(for: normalized)),
            storedShares: stored,
            defaultShares: IssuerSharesOutstanding.defaultOutstanding(for: normalized)
        )
    }

    private func persistOutstandingProvenance(_ provenance: OutstandingSharesProvenance, for symbol: String) {
        let normalized = symbol.uppercased()
        defaults.set(provenance.storageRawValue, forKey: IssuerSharesOutstanding.provenanceKey(for: normalized))
        switch provenance {
        case .bundledDefault:
            defaults.removeObject(forKey: IssuerSharesOutstanding.periodEndKey(for: normalized))
            defaults.removeObject(forKey: IssuerSharesOutstanding.filedKey(for: normalized))
        case .companyfacts(let periodEnd, let filed):
            if let periodEnd, !periodEnd.isEmpty {
                defaults.set(periodEnd, forKey: IssuerSharesOutstanding.periodEndKey(for: normalized))
            } else {
                defaults.removeObject(forKey: IssuerSharesOutstanding.periodEndKey(for: normalized))
            }
            if let filed, !filed.isEmpty {
                defaults.set(filed, forKey: IssuerSharesOutstanding.filedKey(for: normalized))
            } else {
                defaults.removeObject(forKey: IssuerSharesOutstanding.filedKey(for: normalized))
            }
        }
    }

    var lastHoldingsSyncDate: Date? {
        get { Self.loadLastHoldingsSyncDate(personID: selectedPersonID, defaults: defaults) }
        set { Self.storeLastHoldingsSyncDate(newValue, personID: selectedPersonID, defaults: defaults) }
    }

    /// Last time a holdings sync was *attempted* (complete, partial, or failed).
    /// Used for daily backoff so partial/network failures do not re-crawl every quote cycle.
    var lastHoldingsSyncAttemptAt: Date? {
        get { Self.loadLastHoldingsSyncAttemptAt(personID: selectedPersonID, defaults: defaults) }
        set { Self.storeLastHoldingsSyncAttemptAt(newValue, personID: selectedPersonID, defaults: defaults) }
    }

    var holdingsSyncSource: String? {
        get { Self.loadHoldingsSyncSource(personID: selectedPersonID, defaults: defaults) }
        set { Self.storeHoldingsSyncSource(newValue, personID: selectedPersonID, defaults: defaults) }
    }

    var launchAtLogin: Bool {
        didSet {
            guard !isSyncingLaunchAtLogin else {
                defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
                return
            }
            applyLaunchAtLoginPreference(desired: launchAtLogin)
        }
    }

    /// User-visible message when enabling/disabling launch-at-login fails.
    /// Cleared on a successful apply that matches the system service.
    private(set) var launchAtLoginError: String?

    var globalCopyShortcut: Bool {
        didSet { defaults.set(globalCopyShortcut, forKey: Keys.globalCopyShortcut) }
    }

    var shareFormat: ShareFormat {
        didSet {
            defaults.set(shareFormat.rawValue, forKey: Keys.shareFormat)
        }
    }

    var notifyOfAvailableUpdates: Bool {
        didSet {
            defaults.set(notifyOfAvailableUpdates, forKey: Keys.notifyOfAvailableUpdates)
        }
    }

    /// Opt-in local notification summarizing combined paper P&L when a trading day finalizes.
    var notifyDayCloseSummary: Bool {
        didSet {
            defaults.set(notifyDayCloseSummary, forKey: Keys.notifyDayCloseSummary)
        }
    }

    var holdings: [PortfolioHolding] { holdings(for: selectedPersonID) }

    /// True when auto-sync should run. Backs off for `holdingsSyncInterval` after any attempt
    /// (complete, partial, or failure). Falls back to last successful complete for upgrades.
    var needsHoldingsSync: Bool {
        guard !hasManualHoldings else { return false }
        let reference = lastHoldingsSyncAttemptAt ?? lastHoldingsSyncDate
        guard let reference else { return true }
        return Date.now.timeIntervalSince(reference) >= Self.holdingsSyncInterval
    }

    /// Records that a holdings sync attempt finished (success, partial, or failure).
    func recordHoldingsSyncAttempt(at date: Date = .now) {
        lastHoldingsSyncAttemptAt = date
    }

    init(
        defaults: UserDefaults = .standard,
        launchAtLoginManager: any LaunchAtLoginManaging = LaunchAtLoginManager.shared
    ) {
        self.defaults = defaults
        self.globalCopyShortcut = defaults.bool(forKey: Keys.globalCopyShortcut)
        self.launchAtLoginManager = launchAtLoginManager

        let storedInterval = defaults.double(forKey: Keys.refreshInterval)
        let initialInterval = storedInterval > 0 ? storedInterval : Self.defaultRefreshInterval
        self.refreshIntervalSeconds = min(max(initialInterval, Self.minRefreshInterval), Self.maxRefreshInterval)

        if let rawMode = defaults.string(forKey: Keys.menuBarDisplayMode),
           let mode = MenuBarDisplayMode(rawValue: rawMode) {
            self.menuBarDisplayMode = mode
        } else {
            self.menuBarDisplayMode = .combinedDollars
        }

        if defaults.object(forKey: Keys.showMenuBarIcon) != nil {
            self.showMenuBarIcon = defaults.bool(forKey: Keys.showMenuBarIcon)
        } else {
            self.showMenuBarIcon = true
        }

        if defaults.object(forKey: Keys.showMergerParityCard) != nil {
            self.showMergerParityCard = defaults.bool(forKey: Keys.showMergerParityCard)
        } else {
            self.showMergerParityCard = true
        }

        if let storedPersonID = defaults.string(forKey: Keys.selectedPersonID),
           TrackedPersonProfile.registry.contains(where: { $0.id == storedPersonID }) {
            self.selectedPersonID = storedPersonID
        } else {
            self.selectedPersonID = TrackedPersonProfile.musk.id
        }

        Self.migrateLegacyShareCounts(defaults: defaults)
        Self.migrateLegacyHoldingsSyncMetadata(defaults: defaults)
        self.manualPeople = Self.migrateHoldingsBasis(defaults: defaults)
        self.shareCountsByPersonAndSymbol = Self.loadShareCounts(defaults: defaults)
        self.optionCounts = Self.loadOptionCounts(defaults: defaults)
        self.sharesOutstandingBySymbol = Self.loadSharesOutstanding(defaults: defaults)

        self.launchAtLogin = defaults.bool(forKey: Keys.launchAtLogin)

        if let rawFormat = defaults.string(forKey: Keys.shareFormat),
           let format = ShareFormat(rawValue: rawFormat) {
            self.shareFormat = format
        } else {
            self.shareFormat = .image
        }

        if defaults.object(forKey: Keys.notifyOfAvailableUpdates) != nil {
            self.notifyOfAvailableUpdates = defaults.bool(forKey: Keys.notifyOfAvailableUpdates)
        } else {
            self.notifyOfAvailableUpdates = false
        }

        if defaults.object(forKey: Keys.notifyDayCloseSummary) != nil {
            self.notifyDayCloseSummary = defaults.bool(forKey: Keys.notifyDayCloseSummary)
        } else {
            self.notifyDayCloseSummary = false
        }

        // One-shot cleanup of removed features / unscoped legacy keys.
        Self.purgeObsoleteDefaults(defaults: defaults)
    }

    private static func loadLastHoldingsSyncDate(personID: String, defaults: UserDefaults) -> Date? {
        let key = lastHoldingsSyncKey(for: personID)
        let interval = defaults.double(forKey: key)
        return interval > 0 ? Date(timeIntervalSince1970: interval) : nil
    }

    private static func storeLastHoldingsSyncDate(_ date: Date?, personID: String, defaults: UserDefaults) {
        let key = lastHoldingsSyncKey(for: personID)
        if let date {
            defaults.set(date.timeIntervalSince1970, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func loadLastHoldingsSyncAttemptAt(personID: String, defaults: UserDefaults) -> Date? {
        let key = lastHoldingsSyncAttemptKey(for: personID)
        let interval = defaults.double(forKey: key)
        return interval > 0 ? Date(timeIntervalSince1970: interval) : nil
    }

    private static func storeLastHoldingsSyncAttemptAt(_ date: Date?, personID: String, defaults: UserDefaults) {
        let key = lastHoldingsSyncAttemptKey(for: personID)
        if let date {
            defaults.set(date.timeIntervalSince1970, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func loadHoldingsSyncSource(personID: String, defaults: UserDefaults) -> String? {
        defaults.string(forKey: holdingsSyncSourceKey(for: personID))
    }

    private static func storeHoldingsSyncSource(_ source: String?, personID: String, defaults: UserDefaults) {
        let key = holdingsSyncSourceKey(for: personID)
        if let source {
            defaults.set(source, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func migrateLegacyHoldingsSyncMetadata(defaults: UserDefaults) {
        let muskID = TrackedPersonProfile.musk.id
        guard loadLastHoldingsSyncDate(personID: muskID, defaults: defaults) == nil else {
            // Person-scoped key already exists — still drop unscoped leftovers.
            defaults.removeObject(forKey: Keys.lastHoldingsSync)
            defaults.removeObject(forKey: Keys.holdingsSyncSource)
            return
        }

        let legacySync = defaults.double(forKey: Keys.lastHoldingsSync)
        if legacySync > 0 {
            storeLastHoldingsSyncDate(Date(timeIntervalSince1970: legacySync), personID: muskID, defaults: defaults)
        }

        if let legacySource = defaults.string(forKey: Keys.holdingsSyncSource) {
            storeHoldingsSyncSource(legacySource, personID: muskID, defaults: defaults)
        }

        defaults.removeObject(forKey: Keys.lastHoldingsSync)
        defaults.removeObject(forKey: Keys.holdingsSyncSource)
    }

    private static func migrateLegacyShareCounts(defaults: UserDefaults) {
        let muskID = TrackedPersonProfile.musk.id

        // Very old keys → unscoped shareCount_SYMBOL (Elon era).
        if defaults.string(forKey: legacyShareCountKey(for: "TSLA")) == nil,
           defaults.string(forKey: shareCountKey(personID: muskID, symbol: "TSLA")) == nil,
           let storedTSLA = defaults.string(forKey: Keys.tslaShares),
           let value = Int64(storedTSLA) {
            defaults.set(String(value), forKey: legacyShareCountKey(for: "TSLA"))
        }

        if defaults.string(forKey: legacyShareCountKey(for: "SPCX")) == nil,
           defaults.string(forKey: shareCountKey(personID: muskID, symbol: "SPCX")) == nil,
           let storedSPCX = defaults.string(forKey: Keys.spcxShares),
           let value = Int64(storedSPCX) {
            let migrated = SPCXHoldings.migrateStoredShareCount(value)
            defaults.set(String(migrated), forKey: legacyShareCountKey(for: "SPCX"))
        }

        defaults.removeObject(forKey: Keys.tslaShares)
        defaults.removeObject(forKey: Keys.spcxShares)

        // Unscoped shareCount_SYMBOL → Elon-scoped keys only (never Page/Brin GOOGL).
        for spec in TrackedPersonProfile.musk.holdingSpecs {
            let scoped = shareCountKey(personID: muskID, symbol: spec.symbol)
            let legacy = legacyShareCountKey(for: spec.symbol)
            guard defaults.string(forKey: scoped) == nil,
                  let stored = defaults.string(forKey: legacy),
                  let value = Int64(stored) else {
                defaults.removeObject(forKey: legacy)
                continue
            }
            let migrated: Int64
            switch spec.symbol {
            case "SPCX":
                migrated = SPCXHoldings.migrateStoredShareCount(value)
            case "TSLA":
                migrated = TSLAHoldings.migrateStoredShareCount(value)
            default:
                migrated = value
            }
            defaults.set(String(migrated), forKey: scoped)
            defaults.removeObject(forKey: legacy)
        }
    }

    /// Pre-feed versions didn't record override intent. Preserve unrecognized
    /// user counts, migrate known defaults only once, and retire gross charts.
    private static func migrateHoldingsBasis(defaults: UserDefaults) -> Set<String> {
        let key = "manualHoldingsPeople"
        let priorManual = defaults.stringArray(forKey: key)
        var manual = Set(priorManual ?? [])
        guard defaults.integer(forKey: "ownershipBasis") < HoldingsFeed.currentVersion else { return manual }
        // Existing menu totals, chart points and records used a different
        // portfolio or marked options at the full stock price.
        let repriced = ["musk", "ellison", "page", "brin"]
        for id in repriced {
            resetOwnershipHistory(for: id, defaults: defaults)
            defaults.removeObject(forKey: lastHoldingsSyncAttemptKey(for: id))
            defaults.removeObject(forKey: lastHoldingsSyncKey(for: id))
            defaults.removeObject(forKey: holdingsSyncSourceKey(for: id))
        }
        for person in TrackedPersonProfile.registry where !manual.contains(person.id) {
            if let old = person.priorInclusiveShares, let spec = person.holdingSpecs.first {
                let saved = shareCountKey(personID: person.id, symbol: spec.symbol)
                if let value = defaults.string(forKey: saved).flatMap(Int64.init),
                   value != old, value != spec.defaultShareCount {
                    // Before override flags existed, an unfamiliar value was user-entered.
                    if priorManual == nil { manual.insert(person.id) }
                    continue
                }
                defaults.removeObject(forKey: saved)
                defaults.removeObject(forKey: holdingsSyncSourceKey(for: person.id))
                defaults.removeObject(forKey: lastHoldingsSyncKey(for: person.id))
                defaults.removeObject(forKey: lastHoldingsSyncAttemptKey(for: person.id))
                defaults.removeObject(forKey: "holdingsCheckedAt_\(person.id)")
                if !repriced.contains(person.id) { resetOwnershipHistory(for: person.id, defaults: defaults) }
                continue
            }
            guard priorManual == nil else { continue }
            for spec in person.holdingSpecs {
                let countKey = shareCountKey(personID: person.id, symbol: spec.symbol)
                guard let stored = defaults.string(forKey: countKey), let value = Int64(stored),
                      value >= 0, value != spec.defaultShareCount else { continue }
                let migrated = spec.symbol == "TSLA" ? TSLAHoldings.migrateStoredShareCount(value)
                    : spec.symbol == "SPCX" ? SPCXHoldings.migrateStoredShareCount(value) : value
                if value != migrated {
                    defaults.set(String(migrated), forKey: countKey)
                } else {
                    manual.insert(person.id)
                }
            }
        }
        defaults.set(manual.sorted(), forKey: key)
        defaults.set(HoldingsFeed.currentVersion, forKey: "ownershipBasis")
        return manual
    }

    private static func resetOwnershipHistory(for id: String, defaults: UserDefaults) {
        IntradayGainSampleStore.resetPersistedState(for: id, defaults: defaults)
        DailyRecordTracker.resetPersistedState(for: id, defaults: defaults)
        NetWorthMilestoneTracker.resetPersistedState(for: id, defaults: defaults)
    }

    private static func loadOptionCounts(defaults: UserDefaults) -> [String: Int64] {
        var result: [String: Int64] = [:]
        for profile in TrackedPersonProfile.registry {
            for spec in profile.holdingSpecs where spec.defaultOptionCount > 0 {
                let key = shareCountMemoryKey(personID: profile.id, symbol: spec.symbol)
                let countKey = shareCountKey(personID: profile.id, symbol: spec.symbol)
                let total = defaults.string(forKey: countKey).flatMap(Int64.init) ?? spec.defaultShareCount
                let saved = (defaults.object(forKey: "optionShares_\(key)") as? NSNumber)?.int64Value
                let options = saved ?? (total == spec.defaultShareCount ? spec.defaultOptionCount : 0)
                if options >= 0 && options <= min(total, spec.defaultOptionCount) { result[key] = options }
            }
        }
        return result
    }

    private static func loadShareCounts(defaults: UserDefaults) -> [String: Int64] {
        var counts: [String: Int64] = [:]

        for profile in TrackedPersonProfile.registry {
            for spec in profile.holdingSpecs {
                let key = shareCountKey(personID: profile.id, symbol: spec.symbol)
                guard let stored = defaults.string(forKey: key), let value = Int64(stored) else {
                    continue
                }
                // Scoped balances may legitimately equal an old bundled default
                // after a sale or manual override. Migrate only legacy keys.
                guard value >= 0 else { continue }
                counts[shareCountMemoryKey(personID: profile.id, symbol: spec.symbol)] = value
            }
        }

        return counts
    }

    private static func loadSharesOutstanding(defaults: UserDefaults) -> [String: Int64] {
        var counts: [String: Int64] = [:]

        for profile in TrackedPersonProfile.registry {
            for spec in profile.holdingSpecs {
                let normalized = spec.symbol.uppercased()
                let key = IssuerSharesOutstanding.userDefaultsKey(for: normalized)
                if let stored = defaults.string(forKey: key),
                   let value = Int64(stored),
                   value > 0 {
                    let migrated = IssuerSharesOutstanding.migrateStoredOutstanding(value, symbol: normalized)
                    if migrated != value {
                        defaults.set(String(migrated), forKey: key)
                    }
                    counts[normalized] = migrated
                }
            }
        }

        return counts
    }

    func syncLaunchAtLoginFromService() {
        applyLaunchAtLoginPreference(desired: launchAtLogin)
    }

    /// Reconcile intent with the full service status. A pending registration is
    /// already registered; retrying it can throw and erase the user's preference.
    private func applyLaunchAtLoginPreference(desired: Bool) {
        let status = launchAtLoginManager.status
        if status == .unavailable {
            launchAtLoginError = "Launch at login is unavailable. Check the app installation and System Settings → General → Login Items."
            adoptResolvedLaunchAtLoginState()
            return
        }
        if (desired && status == .enabled) || (!desired && status == .notRegistered) {
            launchAtLoginError = nil
            persistLaunchAtLoginPreference(desired)
            return
        }
        if desired && status == .requiresApproval {
            launchAtLoginError = Self.launchAtLoginPendingApprovalMessage
            persistLaunchAtLoginPreference(true)
            return
        }

        do {
            try launchAtLoginManager.setEnabled(desired)
            let resolved = launchAtLoginManager.status
            if (desired && resolved == .enabled) || (!desired && resolved == .notRegistered) {
                launchAtLoginError = nil
                persistLaunchAtLoginPreference(desired)
            } else if desired && (resolved == .requiresApproval || resolved == .notRegistered) {
                // Preserve the legacy Boolean-only adapter's soft-success behavior.
                launchAtLoginError = Self.launchAtLoginPendingApprovalMessage
                persistLaunchAtLoginPreference(true)
                ensureLaunchAtLoginToggle(true)
            } else {
                launchAtLoginError = Self.launchAtLoginMismatchMessage(desired: desired)
                adoptResolvedLaunchAtLoginState()
            }
        } catch {
            launchAtLoginError = Self.launchAtLoginFailureMessage(desired: desired, error: error)
            adoptResolvedLaunchAtLoginState()
        }
    }

    private func persistLaunchAtLoginPreference(_ value: Bool) {
        defaults.set(value, forKey: Keys.launchAtLogin)
    }

    /// Updates the in-memory toggle without re-entering `applyLaunchAtLoginPreference`.
    private func ensureLaunchAtLoginToggle(_ value: Bool) {
        guard launchAtLogin != value else { return }
        isSyncingLaunchAtLogin = true
        launchAtLogin = value
        isSyncingLaunchAtLogin = false
    }

    /// Adopt registration reality after failure, including a still-pending registration.
    private func adoptResolvedLaunchAtLoginState() {
        let status = launchAtLoginManager.status
        let resolved = status == .enabled || status == .requiresApproval
        persistLaunchAtLoginPreference(resolved)
        ensureLaunchAtLoginToggle(resolved)
    }

    private static func launchAtLoginFailureMessage(desired: Bool, error: Error) -> String {
        let action = desired ? "enable" : "disable"
        return "Couldn't \(action) launch at login: \(error.localizedDescription)"
    }

    private static func launchAtLoginMismatchMessage(desired: Bool) -> String {
        let action = desired ? "enable" : "disable"
        return "Couldn't \(action) launch at login. Check System Settings → General → Login Items."
    }

    private static let launchAtLoginPendingApprovalMessage =
        "Launch at login is waiting for approval in System Settings → General → Login Items."

    func resetToDefaults() {
        refreshIntervalSeconds = Self.defaultRefreshInterval
        menuBarDisplayMode = .combinedDollars
        showMenuBarIcon = true
        showMergerParityCard = true
        shareFormat = .image
        globalCopyShortcut = false
        notifyOfAvailableUpdates = false
        // Clear notification history left by pre-Sparkle versions.
        defaults.removeObject(forKey: "lastNotifiedAvailableVersion")
        defaults.removeObject(forKey: "lastNotifiedAvailableVersionAt")
        notifyDayCloseSummary = false

        manualPeople.remove(selectedPersonID)
        defaults.removeObject(forKey: "holdingsCheckedAt_\(selectedPersonID)")
        for spec in selectedProfile.holdingSpecs {
            setShareCount(spec.defaultShareCount, for: spec.symbol, options: spec.defaultOptionCount)
            if let defaultOutstanding = IssuerSharesOutstanding.defaultOutstanding(for: spec.symbol) {
                setSharesOutstanding(defaultOutstanding, for: spec.symbol, provenance: .bundledDefault)
            }
        }

        lastHoldingsSyncDate = nil
        lastHoldingsSyncAttemptAt = nil
        holdingsSyncSource = nil

        // Product default: launch at login is off. Prefer the property path so
        // didSet routes through LaunchAtLoginManager; if already false, re-apply
        // so any stale error is cleared and the service stays in sync.
        if launchAtLogin {
            launchAtLogin = false
        } else {
            applyLaunchAtLoginPreference(desired: false)
        }

        Self.resetPersistedState(for: selectedPersonID, defaults: defaults)
    }

    private static func resetPersistedState(for personID: String, defaults: UserDefaults) {
        GainThresholdNotificationService.resetPersistedState(for: personID, defaults: defaults)
        DayCloseSummaryNotificationService.resetPersistedState(for: personID, defaults: defaults)
        NetWorthMilestoneTracker.resetPersistedState(for: personID, defaults: defaults)
        IntradayGainSampleStore.resetPersistedState(for: personID, defaults: defaults)
        DailyRecordTracker.resetPersistedState(for: personID, defaults: defaults)
        purgeObsoleteDefaults(defaults: defaults)
    }

    /// Deletes leftovers from removed features and unscoped legacy keys.
    private static func purgeObsoleteDefaults(defaults: UserDefaults) {
        defaults.removeObject(forKey: "updateDeliveryMode")
        defaults.removeObject(forKey: "comparisonHistoryEntries")
        defaults.removeObject(forKey: Keys.tslaShares)
        defaults.removeObject(forKey: Keys.spcxShares)
        defaults.removeObject(forKey: Keys.lastHoldingsSync)
        defaults.removeObject(forKey: Keys.holdingsSyncSource)
        var personIDs = Set(TrackedPersonProfile.registry.map(\.id))
        personIDs.insert(TrackedPersonProfile.musk.id)
        for personID in personIDs {
            defaults.removeObject(forKey: "comparisonHistoryEntries_\(personID)")
        }
    }

    @discardableResult
    func applyHoldingsSync(_ result: HoldingsSyncResult) -> Bool {
        let expectedSymbols = selectedProfile.expectedSymbols

        // Presence (including 0 for full disposal) counts as found; negatives are ignored.
        let foundSymbols = Set(
            result.sharesBySymbol
                .filter { expectedSymbols.contains($0.key) && $0.value >= 0 }
                .map(\.key)
        )
        let isComplete = expectedSymbols.isSubset(of: foundSymbols)

        // Always record the attempt so auto-retry backs off for 24h even on partial results.
        // Partial results keep prior counts and leave lastHoldingsSyncDate unset.
        recordHoldingsSyncAttempt(at: result.syncedAt)

        guard result.optionShares.allSatisfy({ symbol, count in
            guard let spec = selectedProfile.holdingSpecs.first(where: { $0.symbol == symbol }),
                  let total = result.sharesBySymbol[symbol] else { return false }
            return count >= 0 && count <= min(total, spec.defaultOptionCount)
        }) else { return false }
        guard isComplete, (result.checkedAt ?? .max) >= (holdingsCheckedAt(for: selectedPersonID) ?? 0) else {
            return false
        }

        for (symbol, shares) in result.sharesBySymbol where shares >= 0 {
            if expectedSymbols.contains(symbol) {
                setShareCount(shares, for: symbol, options: result.optionShares[symbol] ?? 0)
            }
        }

        manualPeople.remove(selectedPersonID)
        defaults.set(result.checkedAt, forKey: "holdingsCheckedAt_\(selectedPersonID)")
        lastHoldingsSyncDate = result.syncedAt
        holdingsSyncSource = result.sourceDescription

        return true
    }
}
