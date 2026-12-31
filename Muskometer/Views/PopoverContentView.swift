import SwiftUI
import AppKit

struct PopoverContentView: View {
    @Bindable var viewModel: GainsViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingSettings = false
    @State private var initialSettingsTab: SettingsTab = .general
    @State private var didCopyShare = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    /// Sparkline scrub selection; nil means show the live end-of-series Today values.
    @State private var scrubbedSample: GainSample? = nil
    /// Override for previews/tests; production reserves room around the screen's visible frame.
    var availableHeight: CGFloat? = nil

    private var panelHeight: CGFloat {
        min(900, availableHeight ?? max(1, (NSScreen.main?.visibleFrame.height ?? 932) - 32))
    }

    var body: some View {
        Group {
            if showingSettings {
                settingsPanel
            } else {
                mainPanel
            }
        }
        .padding(16)
        .frame(width: showingSettings ? 592 : 360)
        .frame(maxHeight: panelHeight, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            PopoverVisibility.isVisible = true
            viewModel.freezeMenuBarLabelForOpenPopover()
            showingSettings = false
            initialSettingsTab = .general
        }
        .onDisappear {
            PopoverVisibility.isVisible = false
            viewModel.unfreezeMenuBarLabelAfterPopoverClose()
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
            didCopyShare = false
            scrubbedSample = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .openMuskometerSettings)) { _ in
            showingSettings = true
        }
        .onOpenURL { url in
            guard AppURLs.isWidgetOpenURL(url) else { return }
            Task { @MainActor in
                _ = await MenuBarPopoverPresenter.openFromWidget()
            }
        }
    }

    private var mainPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            ViewThatFits(in: .vertical) {
                content.fixedSize(horizontal: false, vertical: true)
                ScrollView(.vertical) {
                    content.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("popover-content")
            footer
        }
    }

    private var settingsPanel: some View {
        SettingsView(settings: viewModel.settings, viewModel: viewModel,
                     availableHeight: min(650, panelHeight) - 32, initialTab: initialSettingsTab) {
            showingSettings = false
            initialSettingsTab = .general
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Muskometer")
                .font(.system(.title3, design: .rounded, weight: .bold))

            // Native macOS Menu — tagline is the control; system provides the single trailing chevron.
            Menu {
                Picker("Person", selection: personSelection) {
                    ForEach(TrackedPersonProfile.registry) { profile in
                        Text(profile.displayName).tag(profile.id)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                Text(viewModel.settings.selectedProfile.tagline)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .padding(.leading, -4)
            .accessibilityLabel("Person")
            .accessibilityValue(viewModel.settings.selectedProfile.displayName)
            .accessibilityHint("Choose whose holdings appear in the menu bar and popover.")
        }
    }

    private var personSelection: Binding<String> {
        Binding(
            get: { viewModel.settings.selectedPersonID },
            set: { viewModel.selectPerson(id: $0) }
        )
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading, viewModel.snapshot == nil {
            loadingView
        } else if let error = viewModel.errorMessage, viewModel.snapshot == nil {
            errorView(error)
        } else if let snapshot = viewModel.snapshot {
            dataView(snapshot)
        } else {
            loadingView
        }
    }

    private var loadingView: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Fetching live prices…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }

    private func errorView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Unable to load quotes", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Try Again") {
                performRefresh()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
    }

    private func dataView(_ snapshot: GainsSnapshot) -> some View {
        // No GlassEffectContainer — morphing content cards into one glass group
        // kills card-vs-chrome contrast. Opaque elevated cards stack in a VStack.
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.hasStaleData {
                Label {
                    Text(viewModel.isLoading ? "Refreshing stale quotes…" : "Stale quotes. Refresh to retry.")
                        .font(.caption.weight(.semibold))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                .accessibilityElement(children: .combine)
                if let error = viewModel.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                }
            }

            ownershipCard(snapshot)
            combinedCard(snapshot)

            if hasDailyRecords {
                DailyRecordsCardView(
                    bestRecord: viewModel.dailyRecordsSnapshot.bestRecord,
                    worstRecord: viewModel.dailyRecordsSnapshot.worstRecord,
                    animateValues: !reduceMotion
                )
            }

            ForEach(snapshot.holdings) { holding in
                StockRowView(
                    holding: holding,
                    possessiveName: viewModel.settings.selectedProfile.possessiveName,
                    showsLiveQuote: snapshot.isQuotable && !viewModel.hasStaleData,
                    animateValues: !reduceMotion
                )
            }

            // Market-cap parity belongs after TSLA/SPCX rows (Elon-only).
            if viewModel.settings.selectedProfile.supportsMergerMarketCapParity,
               viewModel.settings.showMergerParityCard,
               let presentation = viewModel.mergerParityPresentation {
                MergerParityCardView(
                    presentation: presentation,
                    animateValues: !reduceMotion
                )
            }
        }
    }

    private func ownershipCard(_ snapshot: GainsSnapshot) -> some View {
        ZStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(viewModel.settings.selectedProfile.possessiveName) Ownership")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(CurrencyFormatter.formatMarketValue(snapshot.combinedMarketValue))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: snapshot.combinedMarketValue)
                    .accessibilityLabel("\(viewModel.settings.selectedProfile.possessiveName) ownership market value")
                    .accessibilityValue(CurrencyFormatter.formatMarketValue(snapshot.combinedMarketValue))

                if let message = viewModel.trillionEasterEggMessage {
                    Text(message)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color("GainNegative"))
                        .padding(.top, 2)
                }

                if let ownershipToast = viewModel.holdingsOwnershipChangeMessage {
                    Text(ownershipToast)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                        .accessibilityLabel("Ownership change")
                        .accessibilityValue(ownershipToast)
                }

            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let milestone = viewModel.activeMilestone {
                MilestoneCelebrationOverlay(milestone: milestone) {
                    viewModel.clearActiveMilestone()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .muskometerGlassCard()
    }

    private func combinedCard(_ snapshot: GainsSnapshot) -> some View {
        let isLive = snapshot.isQuotable && !viewModel.hasStaleData
        let combined = snapshot.holdings.count > 1
        let title = isLive ? GainSummaryFormatter.todaySectionTitle(holdingCount: snapshot.holdings.count)
            : (combined ? "Combined session change" : "Session change")
        let displayGain = scrubbedSample?.combinedPaperGain ?? snapshot.combinedPaperGain
        let displayPercent = scrubbedSample.map { snapshot.percentChange(forGain: $0.combinedPaperGain) }
            ?? snapshot.combinedPercentChange
        // Scrub updates must be instant — numericText + 0.25s smooth blurs a fast drag.
        // Keep a short settle animation only when returning to the live end-of-series value.
        let isScrubbing = scrubbedSample != nil
        let valueAnimation: Animation? = isScrubbing || reduceMotion ? nil : .smooth(duration: 0.12)
        let statusLabel = scrubbedSample.map {
            MarketStatusFormatter.asOfCloseLabel(closeDate: $0.timestamp)
        } ?? (viewModel.marketStatusLabel ?? "Market closed")
        let gainA11y = combined ? "Combined paper gain or loss" : "Paper gain or loss"
        let percentA11y = combined ? "Combined percent change" : "Percent change"
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(CurrencyFormatter.formatCurrency(displayGain))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(combinedColor(for: displayGain))
                        .contentTransition(isScrubbing ? .identity : .numericText())
                        .animation(valueAnimation, value: displayGain)
                        .accessibilityLabel(gainA11y)
                        .accessibilityValue(CurrencyFormatter.formatCurrency(displayGain))

                    Spacer(minLength: 0)
                    Text(CurrencyFormatter.formatPercent(displayPercent))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(combinedColor(for: displayGain))
                        .contentTransition(isScrubbing ? .identity : .numericText())
                        .animation(valueAnimation, value: displayPercent)
                        .accessibilityLabel(percentA11y)
                        .accessibilityValue(CurrencyFormatter.formatPercent(displayPercent))
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(isLive ? Color("GainPositive") : .secondary)
                        .frame(width: 6, height: 6)
                    Text(statusLabel)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .animation(valueAnimation, value: statusLabel)
                        .accessibilityLabel(isScrubbing ? "As of scrubbed sample time" : "Market status")
                        .accessibilityValue(statusLabel)
                }

                if let detail = viewModel.marketStatusDetail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if !viewModel.intradaySamples.isEmpty {
                GainSparklineView(
                    samples: viewModel.intradaySamples,
                    scrubEnabled: true,
                    scrubbedSample: $scrubbedSample
                )
                .onChange(of: viewModel.intradaySamples) { _, _ in
                    scrubbedSample = nil
                }
                .onChange(of: viewModel.settings.selectedPersonID) { _, _ in
                    scrubbedSample = nil
                }
            }

            HStack(spacing: 8) {
                Button {
                    copyShare()
                } label: {
                    Label(
                        didCopyShare ? "Copied!" : viewModel.settings.shareFormat.buttonTitle,
                        systemImage: viewModel.settings.shareFormat.buttonIcon
                    )
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(didCopyShare)
                .help(viewModel.settings.shareFormat.helpText)

                Button {
                    _ = viewModel.presentSystemShare()
                } label: {
                    Label("Share…", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.snapshot == nil)
                .help("Open the system share sheet")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .muskometerGlassCard()
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Spacer()

                Button(action: performRefresh) {
                    HStack(spacing: 4) {
                        if viewModel.isLoading {
                            ProgressView()
                                .controlSize(.small)
                                .frame(width: 12, height: 12)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text("Refresh")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.isLoading)

                Button("Settings…") {
                    NSApp.activate(ignoringOtherApps: true)
                    NotificationCenter.default.post(name: .openMuskometerSettings, object: nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .keyboardShortcut(",", modifiers: .command)

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack(spacing: 12) {
                if let updated = viewModel.snapshot?.lastUpdated {
                    Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Not yet updated")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Link("muskometer.org", destination: AppURLs.website)
                    .font(.caption2)

                Link("Disclaimer", destination: AppURLs.disclaimer)
                    .font(.caption2)

                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Text("Yahoo Finance quotes · Estimated holdings")
                    .foregroundStyle(.secondary)
                Button("About") {
                    initialSettingsTab = .about
                    showingSettings = true
                }
                .buttonStyle(.link)
                .accessibilityLabel("About Muskometer")
                .accessibilityHint("View how holdings are calculated and open SEC filings.")
            }
            .font(.caption2)
        }
    }

    private func performRefresh() {
        NSApp.activate(ignoringOtherApps: true)
        Task { await viewModel.refresh(force: true) }
    }

    private func copyShare() {
        guard viewModel.copyShareToPasteboard() else { return }

        copyFeedbackTask?.cancel()
        didCopyShare = true

        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            didCopyShare = false
            copyFeedbackTask = nil
        }
    }

    private var hasDailyRecords: Bool {
        viewModel.dailyRecordsSnapshot.bestRecord != nil
            || viewModel.dailyRecordsSnapshot.worstRecord != nil
    }

    private func combinedColor(for gain: Double) -> Color {
        if gain > 0 {
            return Color("GainPositive")
        }
        if gain < 0 {
            return Color("GainNegative")
        }
        return .primary
    }
}
