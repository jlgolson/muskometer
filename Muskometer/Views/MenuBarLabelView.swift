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

            // Fixed-width title slot: MenuBarExtra anchors the popover to the status
            // item, so a gain string that grows/shrinks (e.g. +$5.1B → -$624.2M) would
            // otherwise slide the open window horizontally.
            ZStack(alignment: .trailing) {
                Text(Self.widthAnchor(for: settings.menuBarDisplayMode))
                    .hidden()
                    .accessibilityHidden(true)

                if viewModel.isLoading, viewModel.snapshot == nil {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text(displayText)
                        .foregroundStyle(labelColor)
                        .contentTransition(.numericText())
                        .animation(
                            viewModel.snapshot != nil ? .smooth(duration: 0.25) : nil,
                            value: displayText
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .monospacedDigit()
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

    /// Invisible string that reserves status-item width for the active display mode.
    static func widthAnchor(for mode: MenuBarDisplayMode) -> String {
        switch mode {
        case .combinedDollars:
            // Covers compact M/B forms and grouped sub-million values like -$999,999.
            return "-$000,000"
        case .combinedPercent:
            return "+00.00%"
        case .splitDollars, .splitPercent:
            // Matches `GainsViewModel.formatSplitMenuBarTitle` maxLength.
            return String(repeating: "0", count: 28)
        case .totalWorth:
            return "$000.00T"
        }
    }

    private var labelOpacity: Double {
        if viewModel.hasStaleData { return 0.7 }
        if viewModel.shouldDimMenuBarLabel { return 0.65 }
        return 1
    }

    private var displayText: String {
        viewModel.menuBarTitle
    }

    private var labelColor: Color {
        switch viewModel.gainColor {
        case .positive:
            return Color("GainPositive")
        case .negative:
            return Color("GainNegative")
        case .neutral:
            return .primary
        }
    }
}
