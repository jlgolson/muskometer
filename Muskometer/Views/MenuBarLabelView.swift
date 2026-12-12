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
            if settings.showMenuBarIcon || viewModel.hasStaleData {
                Image(systemName: viewModel.hasStaleData ? "exclamationmark.triangle.fill" : "chart.line.uptrend.xyaxis")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(viewModel.hasStaleData ? Color.orange : .secondary)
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
            }
        }
        .help(viewModel.menuBarTooltip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Muskometer")
        .accessibilityValue(viewModel.menuBarAccessibilityValue)
        .accessibilityHint("Option-click to cycle menu bar display mode")
        .accessibilityAction(named: "Cycle display mode") {
            settings.cycleMenuBarDisplayMode()
        }
        .id(settings.menuBarLabelEpoch)
        .onAppear { viewModel.start() }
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
        if viewModel.hasStaleData || viewModel.shouldDimMenuBarLabel { return .secondary }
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
