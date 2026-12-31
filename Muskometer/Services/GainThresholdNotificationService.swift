import Foundation
import UserNotifications

protocol GainThresholdNotificationDelivering: Sendable {
    func add(_ request: UNNotificationRequest) async throws
}

struct SystemGainThresholdNotificationDeliverer: GainThresholdNotificationDelivering {
    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }
}

/// Fires local notifications when combined paper gain crosses enabled thresholds.
@MainActor
final class GainThresholdNotificationService {
    struct CrossingEvent: Equatable, Sendable {
        let threshold: GainNotificationThreshold
        let paperGain: Double
        let tradingDayKey: String
    }

    private struct ThresholdState: Equatable {
        var armed: Bool
        var lastGain: Double?
        var tradingDayKey: String?
        // One current crossing per preset; below-threshold samples supersede it.
        var retryPending = false
        var claimID: UUID?
        var lifecycleID = UUID()
    }

    private struct DeliveryClaim {
        let personID: String
        let stateKey: String
        let lifecycleID: UUID
        let id: UUID
        let event: CrossingEvent
    }

    private struct PersistedThresholdState: Codable, Equatable {
        var armed: Bool
        var lastGain: Double?
        var tradingDayKey: String?
        // Optional for compatibility with pre-claim persisted state.
        var retryPending: Bool?
    }

    private let defaults: UserDefaults
    private let calendar: TradingDayCalendar
    private let deliverer: any GainThresholdNotificationDelivering

    private var stateByKey: [String: ThresholdState] = [:]
    private struct PendingDelivery {
        let claim: DeliveryClaim
        let possessiveName: String
    }
    // One physical worker and one replaceable pending claim per person/preset.
    // Canceled workers keep their slot until the underlying delivery actually returns.
    private var pendingDeliveries: [String: PendingDelivery] = [:]
    private var deliveryTasks: [String: Task<Void, Never>] = [:]

    init(
        defaults: UserDefaults = .standard,
        calendar: TradingDayCalendar = TradingDayCalendar(),
        deliverer: any GainThresholdNotificationDelivering = SystemGainThresholdNotificationDeliverer()
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.deliverer = deliverer
    }

    func enabledThresholdIDs(for personID: String) -> Set<String> {
        let key = Self.enabledThresholdsKey(personID)
        guard let stored = defaults.array(forKey: key) as? [String] else {
            return []
        }
        return Set(stored)
    }

    /// The caller may supply the latest fresh regular-session quote. Enabling a
    /// preset establishes a starting point, never a crossing in its own right.
    func setEnabledThresholdIDs(
        _ ids: Set<String>, for personID: String,
        baseline: (paperGain: Double, date: Date)? = nil
    ) {
        let previous = enabledThresholdIDs(for: personID)
        defaults.set(Array(ids).sorted(), forKey: Self.enabledThresholdsKey(personID))
        for thresholdID in previous.subtracting(ids) {
            retireDisabledClaim(personID: personID, thresholdID: thresholdID)
            // Forget the pre-disable price, but keep an unconfirmed crossing
            // retryable. Existing installations can still restore saved baselines.
            let key = Self.stateKey(personID: personID, thresholdID: thresholdID)
            let old = stateByKey[key] ?? loadState(forKey: key)
            if !old.retryPending {
                stateByKey.removeValue(forKey: key)
                defaults.removeObject(forKey: Self.persistedStateKey(key))
            }
        }
        guard let baseline, baseline.paperGain.isFinite else { return }
        let dayKey = calendar.dayKey(for: baseline.date)
        for id in ids.subtracting(previous) {
            guard let threshold = GainNotificationThreshold.preset(id: id) else { continue }
            let key = Self.stateKey(personID: personID, thresholdID: id)
            let old = stateByKey[key] ?? loadState(forKey: key)
            if let previousDay = old.tradingDayKey, previousDay > dayKey { continue }
            let past = isPastThreshold(threshold: threshold, paperGain: baseline.paperGain)
            // An unconfirmed same-day crossing still merits a retry if the
            // latest quote is on the same side of the threshold.
            if old.retryPending, old.tradingDayKey == dayKey, past { continue }
            let state = ThresholdState(armed: !past, lastGain: baseline.paperGain, tradingDayKey: dayKey)
            stateByKey[key] = state
            saveState(state, forKey: key)
        }
    }

    private func retireDisabledClaim(personID: String, thresholdID: String) {
        let key = Self.stateKey(personID: personID, thresholdID: thresholdID)
        pendingDeliveries.removeValue(forKey: key)
        deliveryTasks[key]?.cancel()
        // Cancellation does not free a physical slot. Retire the semantic reservation
        // so a later enabled above observation can retry the unconfirmed crossing.
        if var state = stateByKey[key], state.claimID != nil {
            state.claimID = nil
            state.lifecycleID = UUID()
            stateByKey[key] = state
            saveState(state, forKey: key)
        }
    }

    private func isEnabled(_ claim: DeliveryClaim) -> Bool {
        enabledThresholdIDs(for: claim.personID).contains(claim.event.threshold.id)
    }

    func resetRuntimeState(for personID: String) {
        for threshold in GainNotificationThreshold.presets {
            let key = Self.stateKey(personID: personID, thresholdID: threshold.id)
            stateByKey.removeValue(forKey: key)
            pendingDeliveries.removeValue(forKey: key)
            deliveryTasks[key]?.cancel()
        }
    }

    /// A change in share counts invalidates crossings based on the old holdings.
    /// Keep the user's presets and let the first new quote establish a baseline.
    func resetObservationBaselines(for personID: String) {
        resetRuntimeState(for: personID)
        Self.clearPersistedObservations(for: personID, defaults: defaults)
    }

    /// Records all observations now and coalesces background delivery by preset.
    /// Use this for a polling owner; processUpdate remains an awaitable single-call API.
    func observeUpdate(paperGain: Double, personID: String, possessiveName: String,
                       at date: Date = .now, isQuotable: Bool) {
        guard !Task.isCancelled else { return }
        let claims = reserveClaims(paperGain: paperGain, personID: personID, at: date, isQuotable: isQuotable)
        for claim in claims {
            pendingDeliveries[claim.stateKey] = PendingDelivery(claim: claim, possessiveName: possessiveName)
        }
        // A below observation, disabling, reset, or rollover supersedes queued work.
        let enabled = enabledThresholdIDs(for: personID)
        for threshold in GainNotificationThreshold.presets {
            let key = Self.stateKey(personID: personID, thresholdID: threshold.id)
            if !enabled.contains(threshold.id) {
                retireDisabledClaim(personID: personID, thresholdID: threshold.id)
                continue
            }
            if let pending = pendingDeliveries[key], !isCurrent(pending.claim) {
                pendingDeliveries.removeValue(forKey: key)
            }
            startDeliveryIfNeeded(for: key)
        }
    }

    private func isCurrent(_ claim: DeliveryClaim) -> Bool {
        stateByKey[claim.stateKey]?.lifecycleID == claim.lifecycleID
            && stateByKey[claim.stateKey]?.claimID == claim.id
    }

    private func startDeliveryIfNeeded(for key: String) {
        guard deliveryTasks[key] == nil,
              let pending = pendingDeliveries.removeValue(forKey: key),
              isCurrent(pending.claim) else { return }
        guard isEnabled(pending.claim) else {
            retireDisabledClaim(personID: pending.claim.personID, thresholdID: pending.claim.event.threshold.id)
            return
        }
        deliveryTasks[key] = Task { [self] in
            let claim = pending.claim
            // Observations may invalidate this reservation before its task first runs.
            if !isEnabled(claim) {
                retireDisabledClaim(personID: claim.personID, thresholdID: claim.event.threshold.id)
            } else if !Task.isCancelled, isCurrent(claim) {
                let delivered = await deliverNotification(for: claim, possessiveName: pending.possessiveName)
                finish(claim, delivered: delivered && !Task.isCancelled)
            } else {
                finish(claim, delivered: false)
            }
            deliveryTasks.removeValue(forKey: key)
            // Only a distinct coalesced crossing drains automatically. A failed current
            // crossing has no queued item and waits for a later accepted observation.
            startDeliveryIfNeeded(for: key)
        }
    }

    @discardableResult
    func processUpdate(
        paperGain: Double,
        personID: String,
        possessiveName: String,
        at date: Date = .now,
        isQuotable: Bool
    ) async -> [CrossingEvent] {
        guard !Task.isCancelled else { return [] }

        let claims = reserveClaims(paperGain: paperGain, personID: personID, at: date, isQuotable: isQuotable)

        var fired: [CrossingEvent] = []
        for claim in claims {
            // Reset/rollover invalidates even claims queued behind an earlier preset.
            guard stateByKey[claim.stateKey]?.lifecycleID == claim.lifecycleID else { continue }
            if Task.isCancelled {
                finish(claim, delivered: false)
                continue
            }
            let delivered = await deliverNotification(for: claim, possessiveName: possessiveName)
            guard stateByKey[claim.stateKey]?.lifecycleID == claim.lifecycleID else { continue }
            let confirmed = delivered && !Task.isCancelled
            finish(claim, delivered: confirmed)
            if confirmed { fired.append(claim.event) }
        }
        return fired
    }

    private func reserveClaims(paperGain: Double, personID: String, at date: Date,
                               isQuotable: Bool) -> [DeliveryClaim] {
        let dayKey = calendar.dayKey(for: date)
        // Day advancement invalidates suspended work even when the new observation is closed/stale.
        for threshold in GainNotificationThreshold.presets {
            let key = Self.stateKey(personID: personID, thresholdID: threshold.id)
            guard let state = stateByKey[key],
                  let previousDay = state.tradingDayKey, previousDay < dayKey else { continue }
            let fresh = ThresholdState(armed: true, lastGain: nil, tradingDayKey: dayKey)
            stateByKey[key] = fresh
            saveState(fresh, forKey: key)
        }
        guard isQuotable else { return [] }
        let enabledIDs = enabledThresholdIDs(for: personID)
        var claims: [DeliveryClaim] = []

        // Commit every observation and crossing reservation before any delivery can suspend.
        for threshold in GainNotificationThreshold.presets where enabledIDs.contains(threshold.id) {
            let stateKey = Self.stateKey(personID: personID, thresholdID: threshold.id)
            var state = stateByKey[stateKey] ?? loadState(forKey: stateKey)
            if let previousDay = state.tradingDayKey, previousDay > dayKey { continue }
            if state.tradingDayKey != dayKey {
                state = ThresholdState(armed: true, lastGain: nil, tradingDayKey: dayKey)
            }

            let pastThreshold = isPastThreshold(threshold: threshold, paperGain: paperGain)
            if !pastThreshold {
                state.armed = true
                state.retryPending = false
                state.claimID = nil
            } else if state.lastGain == nil {
                // Starting a session beyond a threshold is not a crossing.
                state.armed = false
            } else if let previousGain = state.lastGain, state.claimID == nil,
                      state.retryPending || (state.armed && didCross(
                        threshold: threshold, from: previousGain, to: paperGain
                      )) {
                let id = UUID()
                state.claimID = id
                state.armed = false
                // Persist an unconfirmed claim as retryable across cancellation/relaunch.
                state.retryPending = true
                claims.append(DeliveryClaim(
                    personID: personID,
                    stateKey: stateKey,
                    lifecycleID: state.lifecycleID,
                    id: id,
                    event: CrossingEvent(threshold: threshold, paperGain: paperGain, tradingDayKey: dayKey)
                ))
            }
            state.lastGain = paperGain
            stateByKey[stateKey] = state
            saveState(state, forKey: stateKey)
        }

        return claims
    }

    private func finish(_ claim: DeliveryClaim, delivered: Bool) {
        guard var state = stateByKey[claim.stateKey],
              state.lifecycleID == claim.lifecycleID,
              state.claimID == claim.id else { return }
        // Never write a captured observation back over a newer sample or rearm/recross.
        state.claimID = nil
        state.retryPending = !delivered
        stateByKey[claim.stateKey] = state
        saveState(state, forKey: claim.stateKey)
    }

    private func loadState(forKey stateKey: String) -> ThresholdState {
        let persistKey = Self.persistedStateKey(stateKey)
        guard let data = defaults.data(forKey: persistKey),
              let persisted = try? JSONDecoder().decode(PersistedThresholdState.self, from: data) else {
            return ThresholdState(armed: true, lastGain: nil, tradingDayKey: nil)
        }
        return ThresholdState(
            armed: persisted.armed,
            lastGain: persisted.lastGain,
            tradingDayKey: persisted.tradingDayKey,
            retryPending: persisted.retryPending ?? false
        )
    }

    private func saveState(_ state: ThresholdState, forKey stateKey: String) {
        let persistKey = Self.persistedStateKey(stateKey)
        let persisted = PersistedThresholdState(
            armed: state.armed,
            lastGain: state.lastGain,
            tradingDayKey: state.tradingDayKey,
            retryPending: state.retryPending
        )
        guard let data = try? JSONEncoder().encode(persisted) else { return }
        defaults.set(data, forKey: persistKey)
    }

    private func isPastThreshold(threshold: GainNotificationThreshold, paperGain: Double) -> Bool {
        if threshold.isGainThreshold {
            return paperGain >= threshold.amount
        }
        return paperGain <= threshold.amount
    }

    private func didCross(threshold: GainNotificationThreshold, from previous: Double, to current: Double) -> Bool {
        if threshold.isGainThreshold {
            return previous < threshold.amount && current >= threshold.amount
        }
        return previous > threshold.amount && current <= threshold.amount
    }

    @discardableResult
    private func deliverNotification(for claim: DeliveryClaim, possessiveName: String) async -> Bool {
        let event = claim.event
        let content = UNMutableNotificationContent()
        // Illustrative paper P&L for a public figure — treated as market “news,” not private finance.
        if event.threshold.isGainThreshold {
            content.title = "\(possessiveName) gain crossed \(event.threshold.label)"
            content.body = "Combined paper gain is now \(CurrencyFormatter.formatCurrency(event.paperGain))."
        } else {
            content.title = "\(possessiveName) loss crossed \(event.threshold.label)"
            content.body = "Combined paper loss is now \(CurrencyFormatter.formatCurrency(event.paperGain))."
        }
        content.sound = .default
        content.categoryIdentifier = NotificationAuthorization.gainThresholdCategoryID
        content.userInfo = [
            NotificationAuthorization.notificationKindKey: NotificationAuthorization.gainThresholdKind
        ]

        // Deterministic ID so retries replace rather than stack Notification Center entries.
        let request = UNNotificationRequest(
            identifier: "gain-threshold-\(claim.personID)-\(event.threshold.id)-\(event.tradingDayKey)",
            content: content,
            trigger: nil
        )

        do {
            try await deliverer.add(request)
            return true
        } catch {
            return false
        }
    }

    private static func enabledThresholdsKey(_ personID: String) -> String {
        "gainNotificationEnabledThresholds_\(personID)"
    }

    private static func stateKey(personID: String, thresholdID: String) -> String {
        "\(personID)-\(thresholdID)"
    }

    private static func persistedStateKey(_ stateKey: String) -> String {
        "gainNotificationThresholdState_\(stateKey)"
    }

    nonisolated static func resetPersistedState(for personID: String, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: "gainNotificationEnabledThresholds_\(personID)")
        clearPersistedObservations(for: personID, defaults: defaults)
    }

    private nonisolated static func clearPersistedObservations(for personID: String, defaults: UserDefaults) {
        for threshold in GainNotificationThreshold.presets {
            let stateKey = "\(personID)-\(threshold.id)"
            defaults.removeObject(forKey: "gainNotificationThresholdState_\(stateKey)")
        }
    }
}
