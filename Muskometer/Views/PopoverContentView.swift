import SwiftUI
import AppKit

struct PopoverContentView: View {
    @Bindable var viewModel: GainsViewModel
    @State private var showingSettings = false
    @State private var didCopyShare = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    /// Sparkline scrub selection; nil means show the live end-of-series Today values.
    @State private var scrubbedSample: GainSample? = nil
    /// Override for previews/tests; production reserves room around the screen's visible frame.
    var availableHeight: CGFloat? = nil

    private var panelHeight: CGFloat {
        min(900, availableHeight ?? max(1, (NSScreen.main?.visibleFrame.height ?? 932) - 32))
    }

    /// Layout tests pass an explicit budget; production MenuBarExtra hugs content.
    private var usesTestHeightBudget: Bool { availableHeight != nil }

    var body: some View {
        Group {
            if showingSettings {
                settingsPanel
            } else {
                mainPanel
            }
        }
        .padding(16)
        .frame(
            width: showingSettings ? 592 : 360,
            // Production main panel: height nil (pre-8567801) so content hugs —
            // do NOT also apply maxHeight or NSHostingView expands to the cap and
            // leaves empty scroller chrome. Tests keep an explicit budget.
            height: showingSettings
                ? min(650, panelHeight)
                : (usesTestHeightBudget ? panelHeight : nil),
            alignment: .topLeading
        )
        .onAppear {
            PopoverVisibility.isVisible = true
            viewModel.freezeMenuBarLabelForOpenPopover()
            showingSettings = false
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
            if usesTestHeightBudget {
                // Layout tests pass an explicit height and expect a scroll document.
                ScrollView(.vertical) {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("popover-content")
            } else {
                // Production MenuBarExtra (pre-8567801): hug content — no ScrollView,
                // so no scrollbar when the panel fits on screen.
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("popover-content")
            }
            footer
        }
    }

    private var settingsPanel: some View {
        SettingsView(settings: viewModel.settings, viewModel: viewModel,
                     availableHeight: min(650, panelHeight) - 32) {
            showingSettings = false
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
            ownershipCard(snapshot)
            combinedCard(snapshot)

            if hasDailyRecords {
                DailyRecordsCardView(
                    bestRecord: viewModel.dailyRecordsSnapshot.bestRecord,
                    worstRecord: viewModel.dailyRecordsSnapshot.worstRecord,
                    animateValues: true
                )
            }

            ForEach(snapshot.holdings) { holding in
                StockRowView(
                    holding: holding,
                    possessiveName: viewModel.settings.selectedProfile.possessiveName,
                    animateValues: true
                )
            }

            // Market-cap parity belongs after TSLA/SPCX rows (Elon-only).
            if viewModel.settings.selectedProfile.supportsMergerMarketCapParity,
               viewModel.settings.showMergerParityCard,
               let presentation = viewModel.mergerParityPresentation {
                MergerParityCardView(
                    presentation: presentation,
                    animateValues: true
                )
            }

            if viewModel.hasStaleData {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Showing last good quotes")
                            .font(.caption.weight(.semibold))
                        Text("Updated \(snapshot.lastUpdated.formatted(date: .omitted, time: .shortened)). Refresh to retry.")
                            .font(.caption2)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .foregroundStyle(.orange)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Stale data")
                .accessibilityValue("Showing last good quotes from \(snapshot.lastUpdated.formatted(date: .omitted, time: .shortened))")
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.orange)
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
                    .animation(.smooth(duration: 0.25), value: snapshot.combinedMarketValue)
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

            MilestoneCelebrationOverlay(milestone: viewModel.activeMilestone) {
                viewModel.clearActiveMilestone()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .muskometerGlassCard()
    }

    private func combinedCard(_ snapshot: GainsSnapshot) -> some View {
        let todayTitle = GainSummaryFormatter.todaySectionTitle(holdingCount: snapshot.holdings.count)
        let displayGain = scrubbedSample?.combinedPaperGain ?? snapshot.combinedPaperGain
        let displayPercent = scrubbedSample.map { snapshot.percentChange(forGain: $0.combinedPaperGain) }
            ?? snapshot.combinedPercentChange
        // Scrub updates must be instant — numericText + 0.25s smooth blurs a fast drag.
        // Keep a short settle animation only when returning to the live end-of-series value.
        let isScrubbing = scrubbedSample != nil
        let valueAnimation: Animation? = isScrubbing ? nil : .smooth(duration: 0.12)
        let statusLabel = scrubbedSample.map {
            MarketStatusFormatter.asOfCloseLabel(closeDate: $0.timestamp)
        } ?? (viewModel.marketStatusLabel ?? "Market closed")
        let gainA11y = snapshot.holdings.count > 1
            ? "Combined paper gain or loss today"
            : "Paper gain or loss today"
        let percentA11y = snapshot.holdings.count > 1
            ? "Combined percent change today"
            : "Percent change today"
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(todayTitle)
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
                        .fill(snapshot.isQuotable ? Color("GainPositive") : .secondary)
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
        // Same material as other cards (controlBackgroundColor @ MuskometerGlass.cardFillOpacity).
        // Accent wash was dropped in 45ae289 (solid blue in MenuBarExtra).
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

            Text("Quotes: Yahoo Finance · Holdings: SEC EDGAR")
                .font(.caption2)
                .foregroundStyle(.tertiary)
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
