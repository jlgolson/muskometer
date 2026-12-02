import SwiftUI

/// Shared card surfaces for Muskometer popover and Settings.
///
/// Content cards intentionally use an **opaque elevated fill** (same recipe as
/// `ShareCardView` / Copy Image), not ultra-clear Liquid Glass. Apple HIG: keep
/// Liquid Glass on chrome/controls — putting `glassEffect` on every content card
/// washes card-vs-background contrast (Jordan BEFORE vs AFTER).
enum MuskometerGlass {
    static let cardCornerRadius: CGFloat = 12
    static let compactCornerRadius: CGFloat = 10
    /// Spacing between stacked cards (was `GlassEffectContainer` spacing).
    static let containerSpacing: CGFloat = 14

    /// Popover chrome — ShareCardView `background`.
    static let chromeFill = Color(red: 0.09, green: 0.09, blue: 0.1)
    /// Elevated card — ShareCardView `surface` (Copy Image card contrast target).
    static let cardFill = Color(red: 0.14, green: 0.14, blue: 0.16)
}

extension View {
    /// Elevated opaque card surface with continuous corners.
    /// `tint` overrides the default fill when a card needs a distinct wash.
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
