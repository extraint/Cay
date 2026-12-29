import SwiftUI

/// What the island is made of.
struct Surface: View {
    let look: Look
    let shape: AnyShape
    var isMoving = false

    var body: some View {
        switch look {
        case .normal:
            shape.fill(.black).overlay { shape.stroke(.white.opacity(0.1), lineWidth: 1) }.clipShape(shape)
        case .glass:
            // Regular glass turns solid grey in a window that is never active. The black keeps white text readable.
            Color.clear.glassEffect(.clear, in: shape).overlay { shape.fill(.black.opacity(0.4)).allowsHitTesting(false) }
        case .siri:
            Color.clear.glassEffect(.clear, in: shape)
                .overlay {
                    ZStack {
                        LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.92), location: 0.55),
                                               .init(color: .black.opacity(0.45), location: 1)], startPoint: .top, endPoint: .bottom)
                        Spectrum(isMoving: isMoving)
                    }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                }
        }
    }
}

/// Siri's band of light: white in the middle, warm above and blue below, brightest where it drifts to.
struct Spectrum: View {
    var isMoving: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !isMoving)) { time in
            let now = isMoving ? time.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, size in
                let unit = min(12, size.height * 0.16)
                let bands: [(Color, CGFloat, CGFloat, Double)] = [
                    (Color(red: 1, green: 0.32, blue: 0.12), -1.15, 1.0, 0.75), (Color(red: 1, green: 0.72, blue: 0.25), -0.6, 0.7, 0.85),
                    (Color(red: 0.25, green: 0.8, blue: 1), 0.55, 0.8, 0.8), (Color(red: 0.2, green: 0.35, blue: 1), 1.25, 1.3, 0.8),
                    (.white, 0, 0.35, 1),
                ]
                let breath = CGFloat(sin(now * 1.7)) * unit * 0.25
                context.blendMode = .plusLighter
                for (color, offset, width, strength) in bands {
                    // A shallow arc along the bottom edge.
                    var arc = Path()
                    let y = size.height - unit * 0.9 + offset * unit * 0.8 + breath
                    arc.move(to: CGPoint(x: 0, y: y + unit * 1.4))
                    arc.addQuadCurve(to: CGPoint(x: size.width, y: y + unit * 1.4), control: CGPoint(x: size.width / 2, y: y - unit * 1.4))
                    context.drawLayer { layer in
                        layer.addFilter(.blur(radius: unit * width * 0.55))
                        layer.stroke(arc, with: .color(color.opacity(strength)), lineWidth: unit * width)
                    }
                }
            }
            .mask {
                let center = 0.5 + 0.2 * sin(now * 0.9)
                LinearGradient(stops: [.init(color: .clear, location: max(0, center - 0.48)), .init(color: .black, location: center),
                                       .init(color: .clear, location: min(1, center + 0.48))], startPoint: .leading, endPoint: .trailing)
            }
        }
        .accessibilityHidden(true)
    }
}
