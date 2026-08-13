import SwiftUI

/// A compact, code-native version of the TrainBar mark for the monochrome
/// macOS status bar. The three bars remain legible at 16 points, while the
/// rising curve mirrors the full application icon.
struct TrainBarMark: View {
    var color: Color = .primary
    var active = false

    var body: some View {
        Canvas { context, size in
            let width = size.width
            let height = size.height
            let baseline = height * 0.86
            let barWidth = width * 0.19
            let gap = width * 0.09
            let startX = width * 0.10
            let heights = [height * 0.30, height * 0.49, height * 0.69]

            for (index, barHeight) in heights.enumerated() {
                let rect = CGRect(
                    x: startX + CGFloat(index) * (barWidth + gap),
                    y: baseline - barHeight,
                    width: barWidth,
                    height: barHeight
                )
                context.fill(
                    Path(roundedRect: rect, cornerRadius: barWidth * 0.34),
                    with: .color(color.opacity(active ? 0.92 : 0.76))
                )
            }

            var curve = Path()
            curve.move(to: CGPoint(x: width * 0.08, y: height * 0.76))
            curve.addCurve(
                to: CGPoint(x: width * 0.88, y: height * 0.18),
                control1: CGPoint(x: width * 0.40, y: height * 0.72),
                control2: CGPoint(x: width * 0.70, y: height * 0.46)
            )
            context.stroke(
                curve,
                with: .color(color),
                style: StrokeStyle(
                    lineWidth: max(width * 0.095, 1.35),
                    lineCap: .round,
                    lineJoin: .round
                )
            )

            let dotSize = max(width * 0.19, 2.5)
            context.fill(
                Path(ellipseIn: CGRect(
                    x: width * 0.88 - dotSize / 2,
                    y: height * 0.18 - dotSize / 2,
                    width: dotSize,
                    height: dotSize
                )),
                with: .color(color)
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
