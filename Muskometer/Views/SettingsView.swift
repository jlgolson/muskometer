import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
    var viewModel: GainsViewModel?
    @Environment(\.dismiss) private var dismiss

    private let onDone: (() -> Void)?
    private let embeddedInPopover: Bool
    private let availableHeight: CGFloat?

    @State private var selectedTab: SettingsTab
    @State private var aboutPersonID: String
    @State private var refreshInterval: Double
    @State private var shareTexts: [String: String] = [:]
    @State private var shareErrors: [String: String] = [:]
    @State private var showingResetConfirmation = false

    init(settings: AppSettings, viewModel: GainsViewModel? = nil, availableHeight: CGFloat? = nil, initialTab: SettingsTab = .general, onDone: (() -> Void)? = nil) {
        _selectedTab = State(initialValue: initialTab)
        _aboutPersonID = State(initialValue: settings.selectedPersonID)
        self.settings = settings
        self.viewModel = viewModel
        self.onDone = onDone
        self.availableHeight = availableHeight
        self.embeddedInPopover = onDone != nil
        _refreshInterval = State(initialValue: settings.refreshIntervalSeconds)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            // The full section titles do not fit a segmented control at this width (truncates
            // to "…"). HIG: use a menu picker for section switching in a compact pane.
            Picker("Settings section", selection: $selectedTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .accessibilityLabel("Settings section")
            .frame(maxWidth: .infinity, alignment: .leading)

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(selectedTab.title)

            footer
        }
        .frame(width: 560, height: availableHeight ?? min(618, max(1, (NSScreen.main?.visibleFrame.height ?? 682) - 64)))
        .onAppear {
            // Re-check Login Items after user may have approved in System Settings
            // (launch reconcile only runs at app start, so pending can otherwise stick).
            settings.syncLaunchAtLoginFromService()
            // Re-show denied hint when opening Settings with thresholds already enabled.
            viewModel?.refreshNotificationAuthorizationMessageIfNeeded()
        }
        .onExitCommand {
            shareTexts.removeAll()
            shareErrors.removeAll()
            if let onDone { onDone() } else { dismiss() }
        }
        .onDisappear {
            applyShareCounts()
        }
        // After approving Login Items in System Settings, returning to the app
        // should clear "pending approval" without reopening Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            settings.syncLaunchAtLoginFromService()
        }
        .confirmationDialog(
            "Reset app settings and this person’s data?",
            isPresented: $showingResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset", role: .destructive) {
                performResetToDefaults()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This restores app preferences to their defaults and resets holdings, alerts, daily records, chart history, and milestones for \(settings.selectedProfile.displayName).")
        }
        .onChange(of: settings.selectedPersonID) { _, _ in
            // Person is chosen from the popover tagline Menu; keep Holdings fields in sync.
            shareTexts.removeAll()
            shareErrors = [:]
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        // Prefer a non-scrolling page when the section fits the pane — avoids a
        // needless scrollbar on General (and other short tabs). Scroll only when
        // ViewThatFits cannot place the page in the available height.
        ViewThatFits(in: .vertical) {
            tabPage
            ScrollView(.vertical) {
                tabPage
            }
        }
    }

    @ViewBuilder
    private var tabPage: some View {
        Group {
            switch selectedTab {
            case .general: generalTab
            case .sharing: sharingTab
            case .alerts: alertsTab
            case .menuBar: menuBarTab
            case .holdings: holdingsTab
            case .about: CalculationAboutSection(settings: settings, personID: $aboutPersonID)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    private var header: some View {
        ZStack {
            Text("Settings")
                .font(.system(.title3, design: .rounded, weight: .bold))

            HStack {
                if embeddedInPopover {
                    backButton
                }

                Spacer()

                if !embeddedInPopover {
                    Button("Done") {
                        finish()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(.bottom, 2)
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Link("Disclaimer", destination: AppURLs.disclaimer)
                .font(.caption2)

            if selectedTab != .about {
                Text(AppVersion.displayString)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var backButton: some View {
        Button {
            finish()
        } label: {
            Label("Back", systemImage: "chevron.left")
                .font(.subheadline)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    // MARK: - Tabs

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            groupedCard {
                Toggle("Launch at login", isOn: $settings.launchAtLogin)

                Text("Start Muskometer automatically when you sign in to this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let error = settings.launchAtLoginError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            groupedCard {
                Text("Refresh interval: \(Int(refreshInterval)) seconds")
                    .font(.body)

                Slider(value: $refreshInterval, in: 60...120, step: 5)
                    .accessibilityLabel("Refresh interval")
                    .accessibilityValue("\(Int(refreshInterval)) seconds")
                    .onChange(of: refreshInterval) { _, newValue in
                        settings.refreshIntervalSeconds = newValue
                    }

                Text("Stock prices refresh automatically during regular US trading hours (9:30 AM–4:00 PM ET).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if settings.selectedProfile.supportsMergerMarketCapParity {
                groupedCard {
                    Toggle("Show market-cap parity card", isOn: $settings.showMergerParityCard)

                    Text("When on, the popover shows implied TSLA $/share if Tesla’s market cap matched SpaceX’s.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            updatesSection

            groupedCard {
                HStack(spacing: 12) {
                    Link("muskometer.org", destination: AppURLs.website)
                    Link("GitHub", destination: AppURLs.github)
                    Link("info@muskometer.org", destination: AppURLs.contact)
                }
                .font(.caption)
            }
        }
    }

    @ViewBuilder
    private var updatesSection: some View {
        if let viewModel {
            groupedCard {
                UpdatesSettingsContent(
                    settings: settings,
                    coordinator: viewModel.updateCoordinator
                )
            }
        }
    }

    private var sharingTab: some View {
        groupedCard {
            Picker("Copy format", selection: $settings.shareFormat) {
                ForEach(ShareFormat.allCases) { format in
                    Text(format.label).tag(format)
                }
            }
            .pickerStyle(.menu)

            Text("Choose what the Copy button puts on your clipboard — a branded image card, or a plain text summary.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle("Use ⇧⌘C in other apps", isOn: $settings.globalCopyShortcut)
            Text("Global copy requires Accessibility permission. It can replace the clipboard when another app uses the same shortcut.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var alertsTab: some View {
        groupedCard {
            Text("macOS notification permission is required (System Settings → Notifications → Muskometer).")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let viewModel {
            Text("Alert when combined paper gain crosses a threshold during market hours.")
                .font(.caption)
                .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Gains")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ForEach(GainNotificationThreshold.presets.filter(\.isGainThreshold)) { threshold in
                        notificationToggle(threshold, viewModel: viewModel)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Losses")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)

                    ForEach(GainNotificationThreshold.presets.filter { !$0.isGainThreshold }) { threshold in
                        notificationToggle(threshold, viewModel: viewModel)
                    }
                }

                if let message = viewModel.notificationAuthorizationMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Toggle("Day-close summary", isOn: Binding(
                    get: { settings.notifyDayCloseSummary },
                    set: { viewModel.setNotifyDayCloseSummaryEnabled($0) }
                ))
                Text("Once per trading day after the close, summarize combined paper P&L (high / low). Off by default.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Open settings from the menu bar popover to configure gain alerts.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear {
            // Re-show denied hint when opening Alerts with thresholds already enabled.
            viewModel?.refreshNotificationAuthorizationMessageIfNeeded()
        }
    }

    private var menuBarTab: some View {
        groupedCard {
            Picker("Display", selection: $settings.menuBarDisplayMode) {
                ForEach(MenuBarDisplayMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.menu)

            Text("⌥-click the menu bar label to cycle modes.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle("Show trend icon", isOn: $settings.showMenuBarIcon)
        }
    }

    private var holdingsTab: some View {
        groupedCard {
            Button {
                aboutPersonID = settings.selectedPersonID
                selectedTab = .about
            } label: {
                Label("How we calculate this", systemImage: "info.circle")
            }
            .buttonStyle(.link)
            .accessibilityHint("Opens About with share calculations and SEC filings.")

            Text(holdingsPolicyCaption)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let lastSync = settings.lastHoldingsSyncDate {
                Text("Last sync: \(lastSync.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("No holdings sync yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let attempt = settings.lastHoldingsSyncAttemptAt,
               attempt > (settings.lastHoldingsSyncDate ?? .distantPast),
               viewModel?.holdingsSyncMessage == nil {
                Label("Last sync failed. Previous counts kept.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
            }
            if let source = settings.holdingsSyncSource {
                Text(source)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let viewModel {
                Button {
                    Task {
                        await viewModel.syncHoldingsFromSEC()
                    }
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.isSyncingHoldings {
                            ProgressView().controlSize(.small)
                        }
                        Text(settings.hasManualHoldings ? "Replace edits with latest holdings" : "Sync holdings now")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isSyncingHoldings || !shareTexts.isEmpty)

                if let message = viewModel.holdingsSyncMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(settings.hasManualHoldings
                 ? "Manual counts pause automatic updates for this person."
                 : "Muskometer checks the shared SEC holdings file on GitHub daily. Manual edits pause updates.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if settings.selectedProfile.supportsMergerMarketCapParity {
                Text("Outstanding: TSLA \(settings.outstandingProvenanceCaption(for: "TSLA")) · SPCX \(settings.outstandingProvenanceCaption(for: "SPCX"))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            ForEach(settings.selectedProfile.holdingSpecs) { spec in
                VStack(alignment: .leading, spacing: 4) {
                    Text(settings.optionCount(for: spec.symbol, personID: settings.selectedPersonID) > 0
                         ? "\(spec.symbol) shares and vested options"
                         : "\(spec.symbol) shares (override)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(spec.symbol, text: shareTextBinding(for: spec.symbol))
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { applyShareCounts() }
                    if let error = shareErrors[spec.symbol] {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            resetSection
                .padding(.top, 4)
        }
    }

    private var holdingsPolicyCaption: String {
        if settings.selectedProfile.supportsMergerMarketCapParity {
            return "Tesla and SpaceX exclude unearned performance shares. SpaceX includes vested options valued above the $8.3998 strike. Editing SPCX treats your entry as ordinary shares."
        }
        if settings.selectedPersonID == "ballmer" {
            return "The bundled Microsoft estimate relies on old disclosures. Current ownership is uncertain."
        }
        if settings.selectedPersonID == "dell" {
            return "Personal Class A and Class C shares only. Excludes the Michael & Susan Dell Foundation."
        }
        if settings.selectedPersonID == "bezos" {
            return "Excludes trust shares for which Bezos disclaims beneficial ownership."
        }
        if settings.selectedPersonID == "page" {
            return "GOOGL tracks Class B. The bundled GOOG estimate uses the April 2022 Class C balance adjusted for the 20-for-1 split."
        }
        if settings.selectedPersonID == "ellison" {
            return "Oracle includes vested options valued above the $280.07 strike. Editing ORCL treats your entry as ordinary shares."
        }
        if settings.selectedPersonID == "brin" {
            return "GOOGL tracks Class A and B. GOOG tracks Class C. Both exclude charitable remainder trusts."
        }
        return "These estimates include personal holdings and exclude independent charities and unearned performance awards."
    }

    private func notificationToggle(_ threshold: GainNotificationThreshold, viewModel: GainsViewModel) -> some View {
        let enabled = viewModel.enabledNotificationThresholdIDs.contains(threshold.id)

        return Toggle(threshold.label, isOn: Binding(
            get: { viewModel.enabledNotificationThresholdIDs.contains(threshold.id) },
            set: { viewModel.setNotificationThresholdEnabled(threshold.id, enabled: $0) }
        ))
        .font(.body)
        .accessibilityValue(enabled ? "On" : "Off")
    }

    private var resetSection: some View {
        Button("Reset to defaults", role: .destructive) {
            showingResetConfirmation = true
        }
        .buttonStyle(.bordered)
    }

    private func performResetToDefaults() {
        settings.resetToDefaults()
        refreshInterval = settings.refreshIntervalSeconds
        shareTexts.removeAll()
        shareErrors = [:]

        if let viewModel {
            viewModel.resetSelectedPersonDisplay()
            viewModel.updateCoordinator.stop()
        }
    }

    private func groupedCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .muskometerGlassCard(cornerRadius: MuskometerGlass.compactCornerRadius)
    }

    private func shareTextBinding(for symbol: String) -> Binding<String> {
        Binding(
            get: { shareTexts[symbol] ?? String(settings.shareCount(for: symbol)) },
            set: {
                shareTexts[symbol] = $0
                shareErrors[symbol] = nil
            }
        )
    }

    private func finish() {
        applyShareCounts()
        guard shareErrors.isEmpty else {
            selectedTab = .holdings
            return
        }
        if let onDone {
            onDone()
        } else {
            dismiss()
        }
    }

    private func applyShareCounts() {
        // Unedited fields always read the current SEC value. A background
        // sync never replaces a draft or gets undone by closing Settings.
        guard !shareTexts.isEmpty else { return }
        var edits: [String: Int64] = [:]
        var errors: [String: String] = [:]
        for spec in settings.selectedProfile.holdingSpecs {
            let symbol = spec.symbol
            guard let text = shareTexts[symbol] else { continue }
            let stored = settings.shareCount(for: symbol)
            switch ShareCountTextInput.resolve(rawText: text, storedCount: stored) {
            case .accepted(let count):
                if stored != count { edits[symbol] = count }
            case .restore(_, let errorMessage):
                errors[symbol] = errorMessage
            }
        }
        shareErrors = errors
        guard errors.isEmpty else { return }
        shareTexts.removeAll()
        guard !edits.isEmpty else { return }
        settings.saveManualHoldings(edits)
        if let viewModel {
            viewModel.holdingsDidChange()
            Task { await viewModel.refresh(force: true) }
        }
    }
}

private struct UpdatesSettingsContent: View {
    @Bindable var settings: AppSettings
    let coordinator: UpdateCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Automatically check for updates", isOn: $settings.notifyOfAvailableUpdates)
                .onChange(of: settings.notifyOfAvailableUpdates) { _, enabled in
                    if enabled {
                        coordinator.start()
                    } else {
                        coordinator.stop()
                    }
                }

            Text("Sparkle checks muskometer.org about once a day when enabled and downloads signed updates from GitHub Releases.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Check for Updates Now") {
                coordinator.checkNow()
            }
            .buttonStyle(.bordered)
        }
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case sharing
    case alerts
    case menuBar
    case holdings
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .sharing: return "Sharing"
        case .alerts: return "Alerts"
        case .menuBar: return "Menu Bar"
        case .holdings: return "Holdings"
        case .about: return "About"
        }
    }
}

/// Command/menu button that opens Settings via the public `openSettings` environment action
/// (works for `.accessory` / MenuBarExtra apps where private `showSettingsWindow:` can fail).
struct OpenSettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Settings…") {
            NSApp.activate(ignoringOtherApps: true)
            if PopoverVisibility.isVisible {
                NotificationCenter.default.post(name: .openMuskometerSettings, object: nil)
            } else {
                openSettings()
            }
        }
        .keyboardShortcut(",", modifiers: .command)
    }
}