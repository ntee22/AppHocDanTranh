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

/// Staggered bursts of large glowing sparks with short trails. Decorative only: ignores touches.
struct FireworksView: View {
    private struct Burst {
        let center: CGPoint      // unit coordinates inside the view
        let delay: Double
        let colors: [Color]
        let seed: UInt64
    }

    private let start = Date()
    private let bursts: [Burst] = {
        let palettes: [[Color]] = [
            [Color(red: 1, green: 0.84, blue: 0.3), .white, Color(red: 1, green: 0.65, blue: 0.2)],
            [Color(red: 1, green: 0.3, blue: 0.35), Color(red: 1, green: 0.84, blue: 0.3), .white],
            [Color(red: 0.25, green: 0.9, blue: 0.8), .white, Color(red: 0.6, green: 0.9, blue: 1)],
            [Color(red: 0.8, green: 0.45, blue: 1), .white, Color(red: 1, green: 0.84, blue: 0.3)],
        ]
        let spots: [(CGFloat, CGFloat)] = [
            (0.5, 0.30), (0.2, 0.42), (0.8, 0.36), (0.35, 0.18), (0.68, 0.22),
            (0.5, 0.55), (0.15, 0.2), (0.85, 0.58), (0.5, 0.15), (0.3, 0.62),
        ]
        return spots.enumerated().map { i, p in
            Burst(center: CGPoint(x: p.0, y: p.1), delay: Double(i) * 0.34,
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
        let life = 2.2
        guard t > 0, t < life else { return }
        let origin = CGPoint(x: burst.center.x * size.width, y: burst.center.y * size.height)
        let scale = min(size.width, size.height) / 390     // sparks scale with the screen
        let count = 64
        let progress = t / life

        // Flash at the moment of the burst.
        if progress < 0.12 {
            let flash = (1 - progress / 0.12)
            let r = 60 * scale * (1 + progress * 6)
            gc.fill(Path(ellipseIn: CGRect(x: origin.x - r, y: origin.y - r, width: r * 2, height: r * 2)),
                    with: .color(Color.white.opacity(0.55 * flash)))
        }

        var rng = SplitMix(seed: burst.seed)
        for i in 0..<count {
            let angle = (Double(i) / Double(count)) * 2 * .pi + rng.next() * 0.15
            let speed = (150 + rng.next() * 140) * Double(scale)
            let color = burst.colors[Int(rng.next() * Double(burst.colors.count)) % burst.colors.count]

            // Position at progress p: ease-out travel plus gravity so sparks arc down.
            func point(_ p: Double) -> CGPoint {
                let travel = 1 - pow(1 - p, 2.4)
                return CGPoint(
                    x: origin.x + CGFloat(cos(angle) * speed * travel * 1.5),
                    y: origin.y + CGFloat(sin(angle) * speed * travel * 1.5) + CGFloat(p * p * 110 * Double(scale)))
            }

            let fade = pow(1 - progress, 1.2)
            // Short trail: three fading dots behind the head.
            for k in 1...3 {
                let p = max(0, progress - Double(k) * 0.025)
                let tp = point(p)
                let r = CGFloat(4.5) * scale * CGFloat(1 - Double(k) * 0.22)
                gc.fill(Path(ellipseIn: CGRect(x: tp.x - r, y: tp.y - r, width: r * 2, height: r * 2)),
                        with: .color(color.opacity(fade * (0.5 - Double(k) * 0.12))))
            }
            let head = point(progress)
            let r = CGFloat(6.5) * scale * CGFloat(1 - progress * 0.45)
            // Soft halo under a bright core.
            gc.fill(Path(ellipseIn: CGRect(x: head.x - r * 1.9, y: head.y - r * 1.9, width: r * 3.8, height: r * 3.8)),
                    with: .color(color.opacity(fade * 0.28)))
            gc.fill(Path(ellipseIn: CGRect(x: head.x - r, y: head.y - r, width: r * 2, height: r * 2)),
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

// MARK: - Unlock celebration

/// Full-screen "unlocked" moment: dimmed backdrop, fireworks and a banner that springs in.
struct UnlockCelebrationView: View {
    let title: String
    let subtitle: String
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            FireworksView().ignoresSafeArea()

            VStack(spacing: 10) {
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(Color.premiumGold)
                Text(title)
                    .font(.system(size: 28, weight: .bold, design: .serif))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(.system(size: 15))
                    .foregroundColor(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color.black.opacity(0.55))
                    .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.premiumGold, lineWidth: 1.5))
            )
            .shadow(color: Color.premiumGold.opacity(0.5), radius: 24)
            .scaleEffect(shown ? 1 : 0.6)
            .opacity(shown ? 1 : 0)
            .padding(.horizontal, 24)
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { shown = true }
        }
    }
}

enum Celebration {
    /// Success haptic that goes with the fireworks.
    static func haptic() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
