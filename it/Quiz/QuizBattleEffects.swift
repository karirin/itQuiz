import SwiftUI

/// Presentation tiers are independent of damage multipliers.
enum QuizComboPresentation {
    static func strength(for comboCount: Int) -> Int {
        switch comboCount {
        case 12...: return 5
        case 8...: return 4
        case 5...: return 3
        case 2...: return 2
        default: return 1
        }
    }
}

struct QuizEffectPlayback {
    private(set) var consumedEventID: String?

    mutating func begin(eventID: String, isEnabled: Bool) -> Bool {
        guard consumedEventID != eventID else { return false }
        consumedEventID = eventID
        return isEnabled
    }
}

enum QuizBattleEffectStyle: Int, CaseIterable {
    case slash, crossSlash, shockwave, lightning, flame, frost
    case claw, darkPulse, rubble

    var color: Color {
        switch self {
        case .slash, .crossSlash, .shockwave: return .cyan
        case .lightning: return .yellow
        case .flame: return .orange
        case .frost: return Color(red: 0.4, green: 0.8, blue: 1)
        case .claw: return .red
        case .darkPulse: return .purple
        case .rubble: return Color(red: 0.9, green: 0.65, blue: 0.35)
        }
    }

    static func damageStyle(sequence: Int) -> Self {
        let styles: [Self] = [.claw, .darkPulse, .rubble, .lightning, .flame, .frost]
        return styles[max(0, sequence) % styles.count]
    }
}

/// Runs only for a hit's lifetime. Pausing/foregrounding never replays a consumed hit.
struct QuizAnimatedBattleEffect: View {
    let eventID: String
    let style: QuizBattleEffectStyle
    let strength: Int
    let width: CGFloat
    var startDelay: Double = 0
    var isMotionEnabled = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt = Date()
    @State private var isRunning = false
    @State private var playback = QuizEffectPlayback()

    private struct PlaybackKey: Equatable {
        let eventID: String
        let enabled: Bool
        let reduceMotion: Bool
    }

    private var playbackKey: PlaybackKey {
        .init(eventID: eventID, enabled: isMotionEnabled && scenePhase == .active,
              reduceMotion: reduceMotion)
    }

    private var duration: Double { 0.48 + Double(min(5, max(1, strength))) * 0.065 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isRunning || reduceMotion)) { timeline in
            Canvas { context, size in
                guard isRunning else { return }
                let progress = reduceMotion ? 0.28 : min(1, max(0, timeline.date.timeIntervalSince(startedAt) / duration))
                QuizBattleEffectRenderer(style: style, strength: strength, reduceMotion: reduceMotion)
                    .draw(in: &context, size: size, progress: progress)
            }
        }
        .frame(width: width * 1.8, height: width * 1.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: playbackKey) {
            isRunning = false
            guard playback.begin(eventID: eventID, isEnabled: playbackKey.enabled) else { return }
            do {
                try await Task.sleep(nanoseconds: UInt64(max(0, startDelay) * 1_000_000_000))
                try Task.checkCancellation()
                startedAt = Date()
                isRunning = true
                try await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
                try Task.checkCancellation()
                isRunning = false
            } catch {
                // The replacement task owns state after cancellation.
            }
        }
    }
}

/// All geometry changes over time; no raster attack artwork is needed.
private struct QuizBattleEffectRenderer {
    let style: QuizBattleEffectStyle
    let strength: Int
    let reduceMotion: Bool

    func draw(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width / 2, size.height / 2) * 0.83
        let level = min(5, max(1, strength))
        let color = level >= 4 ? Color.orange : style.color
        if reduceMotion {
            // One steady mark avoids flashes, travelling particles, and camera motion.
            let ring = Path(ellipseIn: CGRect(x: center.x - radius * 0.38, y: center.y - radius * 0.38,
                                             width: radius * 0.76, height: radius * 0.76))
            context.stroke(ring, with: .color(color.opacity(0.7)), lineWidth: 3)
            return
        }

        context.opacity = min(1, (1 - progress) * 4)
        context.blendMode = .plusLighter
        let pulses = level >= 5 ? 5 : (level >= 4 ? 4 : (level >= 3 ? 2 : 1))
        for pulse in 0..<pulses {
            let local = (progress - Double(pulse) * 0.12) / (1 - Double(pulse) * 0.12)
            guard local >= 0, local < 1 else { continue }
            var layer = context
            layer.opacity *= 1 - local
            drawStrike(in: &layer, center: center, radius: radius,
                       progress: local, pulse: pulse, color: color)
        }

        drawParticles(in: &context, center: center, radius: radius,
                      progress: progress, count: level >= 4 ? 64 : 8 + level * 7, color: color)
        if level >= 2 || style == .shockwave || style == .darkPulse {
            let rings = level >= 4 ? 3 : (level >= 3 ? 2 : 1)
            for ring in 0..<rings {
                let local = max(0, progress - Double(ring) * 0.1)
                guard local > 0 else { continue }
                let r = radius * CGFloat(0.15 + local * (0.65 + Double(level) * 0.05))
                var layer = context
                layer.opacity *= (1 - local) * 0.75
                layer.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                             with: .color(color), lineWidth: CGFloat(2 + level - ring))
            }
        }
        if level >= 4 {
            // An expanding energy core and broad beams amplify the finisher impact.
            let coreRadius = radius * CGFloat(0.12 + min(progress * 3, 1) * 0.36)
            let core = Path(ellipseIn: CGRect(x: center.x - coreRadius, y: center.y - coreRadius,
                                             width: coreRadius * 2, height: coreRadius * 2))
            var coreLayer = context
            coreLayer.opacity *= max(0, 1 - progress * 2.5)
            coreLayer.fill(core, with: .radialGradient(Gradient(colors: [.white, .yellow, .orange.opacity(0)]),
                                                      center: center, startRadius: 0, endRadius: coreRadius))
            for beam in 0..<(level == 5 ? 6 : 4) {
                let angle = Double(beam) * .pi / (level == 5 ? 3 : 2) + .pi / 4
                let spread = 0.035 + (1 - progress) * 0.07
                var path = Path()
                path.move(to: center)
                path.addLine(to: point(center, angle: angle - spread, radius: radius))
                path.addLine(to: point(center, angle: angle + spread, radius: radius))
                path.closeSubpath()
                context.fill(path, with: .color(.yellow.opacity((1 - progress) * 0.28)))
            }
            // Rotating arcs and radial speed lines form the combo finisher.
            for index in 0..<(level == 5 ? 12 : 8) {
                let angle = Double(index) * .pi / (level == 5 ? 6 : 4) + progress * 0.7
                let inner = radius * CGFloat(0.36 + progress * 0.25)
                let outer = radius * CGFloat(0.6 + progress * 0.34)
                var ray = Path()
                ray.move(to: point(center, angle: angle, radius: inner))
                ray.addLine(to: point(center, angle: angle, radius: outer))
                context.stroke(ray, with: .color(.yellow.opacity(1 - progress)), lineWidth: level == 5 ? 3 : 2)
            }
            for index in 0..<(level == 5 ? 3 : 2) {
                var arc = Path()
                let angle = progress * 160 + Double(index) * 120
                arc.addArc(center: center, radius: radius * CGFloat(0.6 + progress * 0.24),
                           startAngle: .degrees(angle), endAngle: .degrees(angle + 72), clockwise: false)
                context.stroke(arc, with: .color(.yellow.opacity(1 - progress)),
                               style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
        }
    }

    private func drawStrike(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat,
                            progress: Double, pulse: Int, color: Color) {
        switch style {
        case .slash, .crossSlash, .claw:
            let count = style == .claw ? 3 : (style == .crossSlash ? 2 : 1)
            for index in 0..<count {
                var layer = context
                layer.translateBy(x: center.x, y: center.y)
                layer.rotate(by: .degrees((style == .crossSlash && index == 1 ? 55 : -35) + Double(pulse) * 18))
                let travel = CGFloat(progress) * radius * 0.5
                let offset = style == .claw ? CGFloat(index - 1) * radius * 0.22 : 0
                var slash = Path()
                slash.move(to: CGPoint(x: -radius * 0.75 + travel, y: radius * 0.1 + offset))
                slash.addQuadCurve(to: CGPoint(x: radius * 0.65 + travel, y: -radius * 0.16 + offset),
                                   control: CGPoint(x: 0, y: -radius * 0.45 + offset))
                stroke(slash, in: &layer, color: color, width: max(2, radius * 0.11 * CGFloat(1 - progress)))
            }
        case .lightning:
            for bolt in 0..<(strength >= 3 ? 3 : 2) {
                let x = center.x + CGFloat(bolt - 1) * radius * 0.42
                var path = Path()
                path.move(to: CGPoint(x: x - radius * 0.25, y: center.y - radius * 0.9))
                let reach = min(1, progress * 3)
                for step in 1...6 {
                    let jitter = sin(Double(step * 7 + bolt * 13)) * 0.21
                    path.addLine(to: CGPoint(x: x + radius * CGFloat(jitter),
                                            y: center.y - radius * 0.9 + radius * CGFloat(Double(step) / 6 * 1.5 * reach)))
                }
                stroke(path, in: &context, color: color, width: 5)
            }
        case .flame, .darkPulse:
            let count = style == .flame ? 7 : 5
            for index in 0..<count {
                let angle = Double(index) * .pi * 2 / Double(count) + progress * 1.8
                let distance = radius * CGFloat(0.1 + progress * 0.65)
                let location = point(center, angle: angle, radius: distance)
                let r = radius * CGFloat((style == .flame ? 0.24 : 0.3) * (1 - progress))
                let orb = Path(ellipseIn: CGRect(x: location.x - r, y: location.y - r, width: r * 2, height: r * 2))
                context.fill(orb, with: .radialGradient(Gradient(colors: [.white, color, color.opacity(0)]),
                                                       center: location, startRadius: 0, endRadius: r))
            }
        case .frost, .rubble:
            for index in 0..<8 {
                let angle = Double(index) * .pi / 4 + Double(pulse) * 0.25
                let location = point(center, angle: angle, radius: radius * CGFloat(0.1 + progress * 0.7))
                let r = radius * CGFloat(0.17 * (1 - progress))
                var shard = Path()
                shard.move(to: CGPoint(x: location.x, y: location.y - r * 1.7))
                shard.addLine(to: CGPoint(x: location.x + r * 0.55, y: location.y))
                shard.addLine(to: CGPoint(x: location.x, y: location.y + r))
                shard.addLine(to: CGPoint(x: location.x - r * 0.55, y: location.y))
                shard.closeSubpath()
                context.fill(shard, with: .linearGradient(Gradient(colors: [.white, color]),
                                                         startPoint: CGPoint(x: location.x, y: location.y - r),
                                                         endPoint: CGPoint(x: location.x, y: location.y + r)))
            }
        case .shockwave:
            let r = radius * CGFloat(0.15 + progress * 0.7)
            var burst = Path()
            for index in 0..<24 {
                let position = point(center, angle: Double(index) * .pi / 12,
                                     radius: r * (index.isMultiple(of: 2) ? 1 : 0.4))
                if index == 0 { burst.move(to: position) } else { burst.addLine(to: position) }
            }
            burst.closeSubpath()
            context.fill(burst, with: .radialGradient(Gradient(colors: [.white, color, color.opacity(0)]),
                                                     center: center, startRadius: 0, endRadius: r))
        }
    }

    private func drawParticles(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat,
                               progress: Double, count: Int, color: Color) {
        for index in 0..<count {
            let angle = Double(index) * 2.39996 + Double(style.rawValue) * 0.4
            let speed = 0.5 + Double(index % 5) * 0.1
            let location = point(center, angle: angle, radius: radius * CGFloat(progress * speed))
            let length = radius * CGFloat(0.045 + Double(index % 3) * 0.02) * CGFloat(1 - progress)
            var spark = Path()
            spark.move(to: location)
            spark.addLine(to: point(location, angle: angle, radius: length))
            context.stroke(spark, with: .color(index.isMultiple(of: 3) ? .white : color),
                           style: StrokeStyle(lineWidth: index.isMultiple(of: 4) ? 3 : 2, lineCap: .round))
        }
    }

    private func stroke(_ path: Path, in context: inout GraphicsContext, color: Color, width: CGFloat) {
        context.stroke(path, with: .color(color.opacity(0.45)), style: StrokeStyle(lineWidth: width * 2.5, lineCap: .round))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
        context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: max(1, width * 0.28), lineCap: .round))
    }

    private func point(_ center: CGPoint, angle: Double, radius: CGFloat) -> CGPoint {
        CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
    }
}

/// Appears at the player's HP bar and never participates in its layout.
struct QuizPlayerDamageEffectView: View {
    let sequence: Int
    var damage: Int? = nil
    var isMotionEnabled = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsDamage = false
    @State private var hasRisen = false
    @State private var consumedSequence: Int?

    private var canPresent: Bool { isMotionEnabled && scenePhase == .active }

    var body: some View {
        Color.clear
            .frame(width: 240, height: 90)
            .overlay {
                QuizAnimatedBattleEffect(eventID: "damage.\(sequence)",
                                         style: .damageStyle(sequence: sequence), strength: 1, width: 110,
                                         isMotionEnabled: isMotionEnabled)
            }
            .overlay {
                if let damage, damage > 0 {
                    Text("−\(damage)")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundColor(.red)
                        .shadow(color: .white, radius: 2)
                        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                        .offset(y: reduceMotion ? -12 : (hasRisen ? -24 : 0))
                        .opacity(showsDamage && canPresent ? 1 : 0)
                }
            }
            // Keep the effect centered on the HP bars without enlarging their ZStack.
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: "\(sequence).\(canPresent).\(reduceMotion)") {
                showsDamage = false
                hasRisen = false
                guard consumedSequence != sequence else { return }
                consumedSequence = sequence
                guard canPresent else { return }
                showsDamage = true
                do {
                    try await Task.sleep(nanoseconds: 30_000_000)
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) { hasRisen = true }
                    try await Task.sleep(nanoseconds: 350_000_000)
                    withAnimation(.easeOut(duration: 0.12)) { showsDamage = false }
                } catch { }
            }
    }
}
