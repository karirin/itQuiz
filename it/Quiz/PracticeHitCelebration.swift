import SwiftUI

/// Listen for a *new* battle hit. Returning from a sheet or reusing the last
/// impact on the next question must not replay the celebration.
struct PracticeHitCelebration: View {
    let impactID: UUID?
    let combo: Int
    let isEnabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?

    var body: some View {
        let enabled = isEnabled && !reduceMotion
        ZStack {
            if enabled, let start {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    PracticeHitFrame(combo: combo, elapsed: timeline.date.timeIntervalSince(start))
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: impactID) { id in start = enabled && id != nil ? .now : nil }
        .onChange(of: enabled) { if !$0 { start = nil } }
        .task(id: start) {
            guard let start else { return }
            do {
                try await Task.sleep(for: .seconds(PracticeHitFrame.duration))
                if self.start == start { self.start = nil }
            } catch {
                // Cancelled when the scene pauses or another hit takes over.
            }
        }
    }
}

/// A short spray of stars follows the hit. Larger bursts punctuate combo tiers.
/// Only this overlay redraws during the effect, never the text or the buttons.
struct PracticeHitFrame: View {
    static let duration: TimeInterval = 0.98
    let combo: Int
    let elapsed: TimeInterval

    private var milestone: Bool {
        MonsterComboSystem.tiers.contains { $0.requiredStreak == combo }
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let t = min(1, max(0, elapsed / Self.duration))
            let pop = min(1, max(0, (t - 0.1) * 5))
            stars(phase: t)
            if combo >= 2, size.height > 92 {
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill")
                    Text("\(combo)").font(.system(size: 26, weight: .black, design: .rounded))
                    Text("COMBO").font(.system(size: 11, weight: .black, design: .rounded))
                }
                .fixedSize()
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(PracticePalette.night)
                .padding(.horizontal, 10)
                .padding(.vertical, 2)
                .background(PracticePalette.gold.gradient, in: Capsule())
                .overlay { Capsule().strokeBorder(.white, lineWidth: 2) }
                .shadow(color: PracticePalette.night.opacity(0.5), radius: 2, y: 3)
                .rotationEffect(.degrees(9))
                .scaleEffect(0.6 + pop * 0.4 + 0.28 * sin(.pi * pop))
                .opacity(min(pop * 2, (1 - t) * 5))
                .position(x: size.width - 74, y: 32 + 14 * (1 - t))
            }
        }
    }

    private func stars(phase: Double) -> some View {
        let count = milestone ? 26 : 14
        let shades: [Color] = [PracticePalette.gold, .white, Color(hex: "6CFFF0"), Color(hex: "FFC1E1")]
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height * 0.55)
            for index in 0..<count {
                let angle = Double(index) * 2.4
                let t = min(1, max(0, (phase - Double(index % 4) * 0.045) * 1.18))
                guard t > 0, t < 1 else { continue }
                let distance = 0.12 + (1 - pow(1 - t, 3)) * (0.26 + 0.04 * Double(index % 5))
                let x = center.x + size.width * distance * cos(angle)
                let y = center.y + size.height * (distance * sin(angle) + 0.45 * t * t - 0.18 * t)
                let radius = (index.isMultiple(of: 3) ? 11.0 : 6.5) * min(1, 7 * t) * min(1, 3 * (1 - t))
                var particle = context
                particle.translateBy(x: x, y: y)
                particle.rotate(by: .radians(angle + t * 4))
                var star = Path()
                let points = index.isMultiple(of: 3) ? 10 : 8
                for point in 0..<points {
                    let a = Double(point) * 2 * .pi / Double(points)
                    let r = point.isMultiple(of: 2) ? radius : radius * 0.4
                    let vertex = CGPoint(x: r * cos(a), y: r * sin(a))
                    if point == 0 { star.move(to: vertex) } else { star.addLine(to: vertex) }
                }
                star.closeSubpath()
                particle.fill(star, with: .color(shades[index % shades.count]))
                particle.stroke(star, with: .color(.white.opacity(0.8)), lineWidth: min(1.4, radius * 0.22))
            }
        }
    }
}
