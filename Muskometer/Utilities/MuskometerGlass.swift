import SwiftUI

/// Shared card surfaces for the popover and Settings.
enum MuskometerGlass {
    static let cardCornerRadius: CGFloat = 12
    static let compactCornerRadius: CGFloat = 10
}

private struct CardBackground: View {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor)
                .opacity(reduceTransparency || contrast == .increased ? 1 : 0.8))
    }
}

extension View {
    func muskometerGlassCard(cornerRadius: CGFloat = MuskometerGlass.cardCornerRadius) -> some View {
        background { CardBackground(cornerRadius: cornerRadius) }
    }
}
