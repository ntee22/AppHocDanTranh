//
//  PremiumEffects.swift
//  Dan Thanh Guzheng
//
//  Visual effects for premium songs: a breathing glow that invites a purchase, and the
//  fireworks shown when one succeeds.
//
import SwiftUI
import UIKit

// MARK: - Breathing glow

/// A soft pulsing outline + halo. Static (no animation) when Reduce Motion is on.
private struct BreathingGlow<S: InsettableShape>: ViewModifier {
    let shape: S
    let color: Color
    let active: Bool

    @State private var bright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if active {
                    shape
                        .strokeBorder(color.opacity(bright ? 0.95 : 0.4), lineWidth: bright ? 2.4 : 1.4)
                        .shadow(color: color.opacity(bright ? 0.75 : 0.15), radius: bright ? 11 : 3)
                        .allowsHitTesting(false)
                }
            }
            .onAppear { restart() }
            .onChange(of: active) { _, _ in restart() }
    }

    private func restart() {
        bright = false
        guard active, !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) {
            bright = true
        }
    }
}

extension View {
    /// Pulsing gold outline around `shape` while `active`.
    func breathingGlow<S: InsettableShape>(_ shape: S, color: Color = .premiumGold, active: Bool = true) -> some View {
        modifier(BreathingGlow(shape: shape, color: color, active: active))
    }
}

// MARK: - Fireworks

/// Several staggered bursts of sparks. Purely decorative: ignores touches and plays once.
struct FireworksView: View {
    private struct Burst {
        let center: CGPoint      // unit coordinates inside the view
        let delay: Double
        let colors: [Color]
        let seed: UInt64
    }

    private let duration = 3.2
    private let start = Date()
    private let bursts: [Burst] = {
        let palettes: [[Color]] = [
            [.premiumGold, .white, Color(red: 1, green: 0.85, blue: 0.45)],
            [Color(red: 0.95, green: 0.35, blue: 0.3), .premiumGold, .white],
            [Color(red: 0.3, green: 0.8, blue: 0.75), .white, .premiumGold],
        ]
        let spots: [(CGFloat, CGFloat)] = [(0.5, 0.32), (0.22, 0.45), (0.78, 0.4), (0.38, 0.22), (0.66, 0.26), (0.5, 0.52)]
        return spots.enumerated().map { i, p in
            Burst(center: CGPoint(x: p.0, y: p.1), delay: Double(i) * 0.38,
                  colors: palettes[i % palettes.count], seed: UInt64(i + 1) &* 7919)
        }
    }()

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { gc, size in
                let t = context.date.timeIntervalSince(start)
                for burst in bursts { draw(burst, at: t - burst.delay, in: &gc, size: size) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ burst: Burst, at t: Double, in gc: inout GraphicsContext, size: CGSize) {
        let life = 1.6
        guard t > 0, t < life else { return }
        var rng = SplitMix(seed: burst.seed)
        let origin = CGPoint(x: burst.center.x * size.width, y: burst.center.y * size.height)
        let count = 34
        let progress = t / life
        let fade = pow(1 - progress, 1.4)

        for i in 0..<count {
            let angle = (Double(i) / Double(count)) * 2 * .pi + rng.next() * 0.2
            let speed = 90 + rng.next() * 110
            let color = burst.colors[Int(rng.next() * Double(burst.colors.count)) % burst.colors.count]
            // Ease-out travel plus a little gravity so sparks arc down.
            let travel = 1 - pow(1 - progress, 2.2)
            let x = origin.x + CGFloat(cos(angle) * speed * travel * 1.5)
            let y = origin.y + CGFloat(sin(angle) * speed * travel * 1.5) + CGFloat(progress * progress * 70)
            let r = CGFloat(3.2 * (1 - progress * 0.5))
            gc.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(color.opacity(fade)))
        }
    }

    /// Small deterministic generator so each burst keeps its shape from frame to frame.
    private struct SplitMix {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> Double {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            z ^= z >> 31
            return Double(z >> 11) / Double(1 << 53)
        }
    }
}

enum Celebration {
    /// Success haptic that goes with the fireworks.
    static func haptic() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
