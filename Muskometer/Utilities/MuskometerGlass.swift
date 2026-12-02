import SwiftUI

/// Shared card surfaces for Muskometer popover and Settings.
///
/// Card fill: `controlBackgroundColor` at **0.80** opacity — same material as
/// v0.1.5 (0.55) but darker/less transparent per Jordan. Not ultra-clear Liquid
/// Glass, not a fully opaque ShareCardView fill.
enum MuskometerGlass {
    static let cardCornerRadius: CGFloat = 12
    static let compactCornerRadius: CGFloat = 10
    /// Spacing between stacked cards.
    static let containerSpacing: CGFloat = 14

    /// Card fill opacity (v0.1.5 was 0.55; raised for stronger card-vs-chrome separation).
    static let cardFillOpacity: CGFloat = 0.80

    static var cardFill: Color {
        Color(nsColor: .controlBackgroundColor).opacity(cardFillOpacity)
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
