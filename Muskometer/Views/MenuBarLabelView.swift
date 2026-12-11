import SwiftUI

struct MenuBarLabelView: View {
    @Bindable var viewModel: GainsViewModel
    @Bindable var settings: AppSettings

    init(viewModel: GainsViewModel) {
        self._viewModel = Bindable(wrappedValue: viewModel)
        self._settings = Bindable(wrappedValue: viewModel.settings)
    }

    var body: some View {
        HStack(spacing: 4) {
            if settings.showMenuBarIcon {
                Image(systemName: viewModel.hasStaleData ? "exclamationmark.triangle.fill" : "chart.line.uptrend.xyaxis")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(viewModel.hasStaleData ? Color.orange : .secondary)
                    .accessibilityHidden(true)
            } else if viewModel.hasStaleData {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
            }

            if showsLoadingIndicator {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 12, height: 12)
            } else {
                Text(displayText)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(labelColor)
                    .contentTransition(.numericText())
                    .animation(
                        viewModel.frozenMenuBarLabel == nil && viewModel.snapshot != nil
                            ? .smooth(duration: 0.25)
                            : nil,
                        value: displayText
                    )
            }
        }
        .opacity(labelOpacity)
        .help(viewModel.menuBarTooltip)
        .accessibilityLabel("Muskometer daily gain or loss")
        .accessibilityValue(displayText)
        .accessibilityHint("Option-click to cycle menu bar display mode")
        .accessibilityAction(named: "Cycle display mode") {
            settings.cycleMenuBarDisplayMode()
        }
        .id(settings.menuBarLabelEpoch)
        .onAppear { viewModel.start() }
    }

    private var labelOpacity: Double {
        if viewModel.hasStaleData { return 0.7 }
        if viewModel.shouldDimMenuBarLabel { return 0.65 }
        return 1
    }

    /// Content-sized: while the popover is open the VM freezes title/loading so the
    /// menulet width (and MenuBarExtra anchor) does not live-relayout.
    private var displayText: String {
        viewModel.frozenMenuBarLabel?.title ?? viewModel.menuBarTitle
    }

    private var showsLoadingIndicator: Bool {
        if let frozen = viewModel.frozenMenuBarLabel {
            return frozen.showsLoadingIndicator
        }
        return viewModel.isLoading && viewModel.snapshot == nil
    }

    private var labelColor: Color {
        let gainColor = viewModel.frozenMenuBarLabel?.gainColor ?? viewModel.gainColor
        switch gainColor {
        case .positive:
            return Color("GainPositive")
        case .negative:
            return Color("GainNegative")
        case .neutral:
            return .primary
        }
    }
}
