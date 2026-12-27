import SwiftUI

/// Drawn only for the empty drop target and at build time for the app icon.
struct Horizon: View {
    var icon = false

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let center = CGPoint(x: w * (icon ? 0.5 : 0.72), y: h * (icon ? 0.42 : 0.38))
            let radius: CGFloat = h * (icon ? 0.195 : 0.16)
            let canvas = Path(CGRect(origin: .zero, size: size))
            context.fill(canvas, with: .linearGradient(
                Gradient(colors: [Color(hex: 0x3642A3), Color(hex: 0xA175CC),
                                  Color(hex: 0xFF9C8A), Color(hex: 0xFFE3A3)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.60)
            ))
            context.fill(canvas, with: .radialGradient(
                Gradient(colors: [Color(hex: 0xFFCA74), .clear]), center: center,
                startRadius: 0, endRadius: radius * 2.7
            ))
            let sun = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                             width: radius * 2, height: radius * 2))
            context.fill(sun, with: .color(Color(hex: 0xFFF7D4)))

            func wave(_ y: CGFloat, _ a: CGFloat, _ b: CGFloat, _ end: CGFloat,
                      _ top: UInt32, _ bottom: UInt32) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h * y))
                path.addCurve(to: CGPoint(x: w, y: h * end),
                              control1: CGPoint(x: w * 0.36, y: h * a),
                              control2: CGPoint(x: w * 0.68, y: h * b))
                path.addLine(to: CGPoint(x: w, y: h))
                path.addLine(to: CGPoint(x: 0, y: h))
                path.closeSubpath()
                context.fill(path, with: .linearGradient(
                    Gradient(colors: [Color(hex: top), Color(hex: bottom)]),
                    startPoint: CGPoint(x: 0, y: h * min(end, y)), endPoint: CGPoint(x: w * 0.7, y: h)
                ))
            }
            wave(0.48, 0.32, 0.80, 0.40, 0xB176BA, 0xFFB5A0)
            wave(0.63, 0.26, 0.79, 0.51, 0x755DC8, 0xA36CCD)
            wave(0.49, 0.83, 0.45, 0.60, 0x4F55B7, 0x3A369E)
            wave(0.67, 0.98, 0.43, 0.55, 0x29267D, 0x191958)

            if icon {
                var play = Path()
                play.move(to: CGPoint(x: w * 0.46, y: h * 0.34))
                play.addLine(to: CGPoint(x: w * 0.46, y: h * 0.50))
                play.addLine(to: CGPoint(x: w * 0.59, y: h * 0.42))
                play.closeSubpath()
                context.fill(play, with: .color(Color(hex: 0xF48179)))
            } else {
                for i in 1...32 {
                    let x = CGFloat((i * 109) % 311) / 311
                    let y = CGFloat((i * 17) % 29) / 100
                    let d = CGFloat(i % 3 + 1) * 0.49
                    context.fill(Path(ellipseIn: CGRect(x: x * w, y: y * h, width: d, height: d)),
                                 with: .color(.white.opacity(0.65)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}
