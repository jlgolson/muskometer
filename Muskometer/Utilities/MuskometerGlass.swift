import SwiftUI

/// Shared card surfaces for Muskometer popover and Settings.
///
/// Exact **v0.1.5** recipe: `controlBackgroundColor` at **0.55** opacity in a
/// continuous rounded rect — translucent enough to read as material, opaque
/// enough for card-vs-chrome contrast. Not ultra-clear Liquid Glass, not a
/// fully opaque ShareCardView fill.
enum MuskometerGlass {
    static let cardCornerRadius: CGFloat = 12
    static let compactCornerRadius: CGFloat = 10
    /// Spacing between stacked cards.
    static let containerSpacing: CGFloat = 14

    /// v0.1.5 card fill (`StockRowView` / ownership / Settings grouped cards).
    static var cardFill: Color {
        Color(nsColor: .controlBackgroundColor).opacity(0.55)
    }
}

extension View {
    /// v0.1.5-style translucent elevated card.
    /// `tint` replaces the default fill when a card needs a distinct wash.
    func muskometerGlassCard(
        cornerRadius: CGFloat = MuskometerGlass.cardCornerRadius,
        tint: Color? = nil
    ) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(tint ?? MuskometerGlass.cardFill)
        }
    }
}
