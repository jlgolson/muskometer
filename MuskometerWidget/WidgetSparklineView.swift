import SwiftUI

/// Glanceable intraday sparkline for WidgetKit — chart only, no scrub and no
/// “Day’s swing” caption (popover owns interactive scrub separately).
struct WidgetSparklineView: View {
    let samples: [GainSample]
    var minHeight: CGFloat = 44

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let gainPositive = Color("GainPositive")
    private let gainNegative = Color("GainNegative")

    var body: some View {
        if samples.count >= 2 {
            Canvas { context, size in
                draw(samples: samples, size: size, in: &context)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: minHeight)
            .accessibilityLabel(accessibilityLabel)
        }
    }

    private var accessibilityLabel: String {
        guard let last = samples.last?.combinedPaperGain else { return "Intraday gain sparkline" }
        let side = last >= 0 ? "above" : "below"
        return "Intraday gain sparkline, \(side) breakeven, current \(CurrencyFormatter.formatCurrency(last))"
    }

    private func draw(samples: [GainSample], size: CGSize, in context: inout GraphicsContext) {
        guard size.width > 0, size.height > 0 else { return }
        let layout = SparklineLayout(samples: samples, size: size)
        let points = samples.map { layout.point(for: $0) }
        guard points.count >= 2 else { return }

        let lastGain = samples.last?.combinedPaperGain ?? 0
        let stroke = lastGain >= 0 ? gainPositive : gainNegative
        let highContrast = contrast == .increased
        let dark = colorScheme == .dark

        if !reduceTransparency {
            let baseline = layout.containsZero
                ? layout.zeroY
                : (lastGain >= 0 ? layout.bottomY : layout.topY)
            var fill = Path()
            fill.addLines(points)
            fill.addLine(to: CGPoint(x: points.last!.x, y: baseline))
            fill.addLine(to: CGPoint(x: points.first!.x, y: baseline))
            fill.closeSubpath()
            let opacity = highContrast ? 0.32 : (dark ? 0.25 : 0.18)
            context.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [stroke.opacity(opacity), stroke.opacity(0.015)]),
                    startPoint: CGPoint(x: 0, y: lastGain >= 0 ? layout.topY : layout.bottomY),
                    endPoint: CGPoint(x: 0, y: baseline)
                )
            )
        }

        if layout.containsZero {
            var zero = Path()
            zero.move(to: CGPoint(x: layout.leftX, y: layout.zeroY))
            zero.addLine(to: CGPoint(x: layout.rightX, y: layout.zeroY))
            context.stroke(
                zero,
                with: .color(.secondary.opacity(highContrast ? 0.7 : 0.4)),
                style: StrokeStyle(lineWidth: 0.5, dash: [3, 3])
            )
        }

        var line = Path()
        line.addLines(points)
        context.stroke(
            line,
            with: .color(stroke),
            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        )

        if let last = points.last {
            let dot = Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6))
            context.fill(dot, with: .color(stroke))
        }
    }
}
