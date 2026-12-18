import SwiftUI
import UIKit

struct OtomoSkillOverlay: View {
    enum Placement { case enemy, player }
    let activation: OtomoSkillActivation?
    let placement: Placement
    var delay: Double = 0
    var isEnabled = true
    var showsFollowupDamage = true
    var feedbackBackdrop = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var playback = QuizEffectPlayback()
    @State private var presentation: Presentation?

    private struct Presentation {
        let id: UUID
        let startedAt: Date
    }

    private struct PlaybackKey: Equatable {
        let id: UUID?
        let enabled: Bool
    }

    private let duration = OtomoSkillPresentation.duration

    private var event: OtomoSkillActivation? {
        guard let activation else { return nil }
        switch placement {
        case .enemy: return activation.followup > 0 || activation.preparedOnEnemy ? activation : nil
        case .player:
            return activation.hasPlayerEffect
                || (activation.prepared && !activation.preparedOnEnemy && activation.followup == 0) ? activation : nil
        }
    }

    var body: some View {
        let key = PlaybackKey(id: event?.id, enabled: isEnabled && scenePhase == .active)
        Color.clear
            .overlay {
                if key.enabled, let event, let presentation, presentation.id == event.id {
                    GeometryReader { geometry in
                        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                            let progress = reduceMotion ? 0.42 : min(1, max(0, timeline.date.timeIntervalSince(presentation.startedAt) / duration))
                            OtomoSkillDesignEffect(
                                design: OtomoSkillPresentation(event: event, isEnemy: placement == .enemy,
                                                               showsFollowupDamage: showsFollowupDamage),
                                progress: progress,
                                reduced: reduceMotion,
                                feedbackBackdrop: feedbackBackdrop
                            )
                            .scaleEffect(OtomoSkillPresentation.scale(
                                availableWidth: geometry.size.width, isEnemy: placement == .enemy
                            ))
                            .position(
                                x: geometry.size.width / 2,
                                y: geometry.size.height / 2 + (placement == .enemy
                                    ? OtomoSkillPresentation.enemyVerticalOffset(
                                        availableHeight: geometry.size.height,
                                        scale: OtomoSkillPresentation.scale(availableWidth: geometry.size.width, isEnemy: true)
                                      ) : 0)
                            )
                        }
                    }
                    .id(event.id)
                }
            }
            .allowsHitTesting(false)
            .task(id: key) {
                presentation = nil
                guard let event else { return }
                // Consume paused/background events too; returning to the battle must not replay them.
                guard playback.begin(eventID: event.id.uuidString, isEnabled: key.enabled) else { return }
                do {
                    try await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
                    try Task.checkCancellation()
                    presentation = Presentation(id: event.id, startedAt: Date())
                    try await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
                    try Task.checkCancellation()
                    presentation = nil
                } catch {
                    // A replacement task clears the presentation.
                }
            }
    }
}

struct OtomoSkillStatus: View {
    let shield: Int
    let progressHint: String?

    init(shield: Int, progressHint: String? = nil) {
        self.shield = shield
        self.progressHint = progressHint
    }

    init(battle: OtomoBattle, showsProgressHint: Bool = true) {
        self.init(shield: battle.shield, progressHint: showsProgressHint ? battle.progressHint : nil)
    }

    var body: some View {
        HStack(spacing: 6) {
            if shield > 0 {
                Label("\(shield)", systemImage: "shield.fill")
                    .accessibilityLabel("シールド \(shield)")
            }
            if let progressHint { Text(progressHint) }
        }
        .font(.caption2.weight(.bold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

struct OtomoBattlePortrait: View {
    let name: String
    let skill: OtomoSkill?
    let progress: Double?
    let isReady: Bool
    let allowsActivation: Bool
    let onActivate: () -> Void
    var joinsHealthTrack = false
    var isMotionEnabled = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var readyBurstStart: Date?
    @State private var awaitsFirstActivation = false

    private let size: CGFloat = 44
    private var animates: Bool { !reduceMotion && isMotionEnabled && scenePhase == .active }
    private var label: String { skill.map { "\(name)、\($0.details.title)" } ?? name }

    init(name: String, skill: OtomoSkill?, progress: Double?, isReady: Bool, allowsActivation: Bool,
         onActivate: @escaping () -> Void, joinsHealthTrack: Bool = false, isMotionEnabled: Bool = true) {
        self.name = name
        self.skill = skill
        self.progress = progress
        self.isReady = isReady
        self.allowsActivation = allowsActivation
        self.onActivate = onActivate
        self.joinsHealthTrack = joinsHealthTrack
        self.isMotionEnabled = isMotionEnabled
    }

    init(name: String, battle: OtomoBattle?, allowsActivation: Bool, onActivate: @escaping () -> Void,
         joinsHealthTrack: Bool = false, isMotionEnabled: Bool = true) {
        self.init(name: name, skill: battle?.skill, progress: battle?.attackGaugeProgress,
                  isReady: battle?.canUseChargedAttack == true, allowsActivation: allowsActivation,
                  onActivate: onActivate, joinsHealthTrack: joinsHealthTrack, isMotionEnabled: isMotionEnabled)
    }

    private var portrait: some View {
        Image(otomo: name)
            .resizable()
            .scaledToFit()
            .frame(width: 30, height: 30)
            .frame(width: size, height: size)
    }

    var body: some View {
        Group {
            if let progress {
                Button(action: onActivate) {
                    portrait
                        .overlay { skillGauge(progress: progress) }
                        .overlay {
                            if isReady {
                                OtomoSkillReadyEffect(size: size, animates: animates, burstStart: readyBurstStart)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                        .overlay(alignment: .bottom) {
                            if isReady && !joinsHealthTrack {
                                PracticeSkillBadge()
                                    .offset(y: 6)
                            } else if isReady {
                                Text("発動")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 5)
                                    .background(OtomoSkillReadyEffect.gold, in: Capsule())
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(OtomoSkillButtonStyle())
                .disabled(!isReady || !allowsActivation)
                .accessibilityLabel(label)
                .accessibilityValue(isReady ? "発動準備完了" : "スキルゲージ\(Int(progress * 100))%")
                .accessibilityHint(isReady && allowsActivation ? "タップして追撃スキルを発動" : "")
                .accessibilityIdentifier(isReady ? "battle.otomo.skill.activate" : "battle.otomo.skill.gauge")
            } else {
                portrait.accessibilityLabel(label)
            }
        }
        .onChange(of: isReady) { ready in
            readyBurstStart = ready && animates ? .now : nil
            // Practice charges during answer feedback, before the next playable question.
            awaitsFirstActivation = ready && !joinsHealthTrack && !allowsActivation
        }
        .onChange(of: allowsActivation) { enabled in
            guard enabled, isReady, awaitsFirstActivation else { return }
            awaitsFirstActivation = false
            if animates { readyBurstStart = .now }
        }
        .task(id: readyBurstStart) {
            guard let start = readyBurstStart else { return }
            do {
                try await Task.sleep(for: .seconds(OtomoSkillReadyEffect.burstDuration))
                if readyBurstStart == start { readyBurstStart = nil }
            } catch {
                // A spent or newly charged gauge cancels the previous burst.
            }
        }
    }

    private func skillGauge(progress: Double) -> some View {
        ZStack {
            if joinsHealthTrack {
                PracticeAllyHPTrack.portraitOutline(lineWidth: 3)
                    .foregroundStyle(.black.opacity(0.56))
            } else {
                Circle().strokeBorder(.black.opacity(0.56), lineWidth: 3)
            }
            Circle()
                .inset(by: 1.5)
                .trim(from: 0, to: progress)
                .stroke(Color(red: 1, green: 0.77, blue: 0.34),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(animates ? .easeOut(duration: 0.2) : nil, value: progress)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct OtomoSkillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.75 : 1)
    }
}

private struct OtomoSkillReadyEffect: View {
    let size: CGFloat
    let animates: Bool
    let burstStart: Date?

    static let gold = Color(red: 1, green: 0.83, blue: 0.42)
    static let burstDuration = 0.95
    private static let amber = Color(red: 1, green: 0.51, blue: 0.15)

    var body: some View {
        Circle()
            .strokeBorder(
                LinearGradient(colors: [.white, Self.gold, Self.amber],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 3
            )
            .shadow(color: Self.gold, radius: 7)
            .overlay {
                if animates {
                    TimelineView(.animation(minimumInterval: burstStart == nil ? 1.0 / 20 : 1.0 / 30)) { timeline in
                        sparkles(at: timeline.date.timeIntervalSinceReferenceDate)
                            .overlay {
                                if let burstStart {
                                    burst(elapsed: max(0, timeline.date.timeIntervalSince(burstStart)))
                                        .frame(width: size * 3, height: size * 3)
                                }
                            }
                    }
                } else {
                    sparkles(at: nil)
                }
            }
            .frame(width: size, height: size)
    }

    private func sparkles(at time: TimeInterval?) -> some View {
        ZStack {
            sparkle(at: time, phase: 0, fontSize: 15, x: 0.34, y: -0.34)
            sparkle(at: time, phase: 0.33, fontSize: 10, x: -0.28, y: -0.41)
            sparkle(at: time, phase: 0.66, fontSize: 12, x: 0.38, y: 0.29)
        }
    }

    private func sparkle(at time: TimeInterval?, phase: Double, fontSize: CGFloat,
                         x: CGFloat, y: CGFloat) -> some View {
        let brightness = time.map { (1 + cos(($0 / 1.6 + phase) * 2 * .pi)) / 2 } ?? 0.8
        return Image(systemName: "sparkle")
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundStyle(.white)
            .shadow(color: Self.gold, radius: 4)
            .opacity(0.35 + 0.65 * brightness)
            .scaleEffect(0.75 + 0.35 * brightness)
            .offset(x: size * x, y: size * y)
    }

    private func burst(elapsed: TimeInterval) -> some View {
        Canvas { context, bounds in
            let center = CGPoint(x: bounds.width / 2, y: bounds.height / 2)
            func circle(radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                       width: radius * 2, height: radius * 2))
            }

            let glow = max(0, 1 - elapsed / 0.42)
            if glow > 0 {
                let radius = size * (0.68 + 0.3 * (1 - glow))
                let colors: [Color] = [.white.opacity(0.5 * glow), Self.gold.opacity(0.4 * glow), .clear]
                context.fill(circle(radius: radius), with: .radialGradient(
                    Gradient(colors: colors), center: center, startRadius: 0, endRadius: radius
                ))
            }

            let ringColors: [Color] = [.white, Self.gold, Self.amber]
            for (index, color) in ringColors.enumerated() {
                let progress = (elapsed - Double(index) * 0.09) / 0.57
                guard (0..<1).contains(progress) else { continue }
                let expansion = 1 - pow(1 - progress, 2)
                let radius = size * (0.49 + 0.64 * expansion)
                context.stroke(circle(radius: radius), with: .color(color.opacity(pow(1 - progress, 1.4))),
                               lineWidth: 1 + 3 * (1 - progress))
            }

            for index in 0..<16 {
                let progress = (elapsed - Double(index % 3) * 0.045) / 0.78
                guard (0..<1).contains(progress) else { continue }
                let angle = (Double(index) + 0.35) * .pi / 8
                let expansion = 1 - pow(1 - progress, 2)
                let distance = size * (0.40 + (0.50 + Double(index % 4) * 0.1) * expansion)
                let point = CGPoint(x: center.x + distance * cos(angle),
                                    y: center.y + distance * sin(angle) + size * 0.12 * progress * progress)
                let isStar = index.isMultiple(of: 3)
                let radius = (isStar ? 8.0 : 3.6) * (1 - 0.65 * progress)
                let color = isStar ? Color.white : (index.isMultiple(of: 2) ? Self.gold : Self.amber)
                context.fill(spark(at: point, radius: radius), with: .color(color.opacity(pow(1 - progress, 0.8))))
            }
        }
    }

    private func spark(at center: CGPoint, radius: CGFloat) -> Path {
        Path { path in
            for index in 0..<8 {
                let angle = Double(index) * .pi / 4
                let length = index.isMultiple(of: 2) ? radius : radius * 0.25
                let point = CGPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }
}

struct OtomoSkillDetailsView: View {
    let skill: OtomoSkill

    var body: some View {
        let details = skill.details
        VStack(alignment: .leading, spacing: 5) {
            Label(details.title, systemImage: "sparkle")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
            Text(details.description)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 280, alignment: .leading)
        .padding(10)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

struct OtomoEffectDrawing {
    typealias Motion = OtomoSkill.Visual.Motion
    let visual: OtomoSkill.Visual
    let event: OtomoSkillActivation
    let isEnemy: Bool

    var symbol: String {
        switch event.skill {
        case .tsukuyomi:
            switch event.phase {
            case 1: return "moon.fill"
            case 2: return "circle.lefthalf.filled"
            default: return "circle.fill"
            }
        case .chronoa where event.survived: return "hourglass.bottomhalf.filled"
        case .witchNecky where event.prepared: return "sparkles"
        default: return visual.symbol
        }
    }

    private var motion: Motion {
        switch event.skill {
        case .rainbowDragon, .moonRainbow, .auroria:
            if isEnemy { return visual.motion }
            return event.recovered > 0 ? .rain : .ring
        case .amaterasu, .flora, .ether, .astra, .mil, .aurelio, .huanglong:
            if isEnemy { return visual.motion }
            return event.shieldGained > 0 ? .assemble : .ascend
        case .holyPhoenix where event.survived: return .assemble
        case .sora: return isEnemy ? .thrust : .dissolve
        case .ciel: return isEnemy ? .orbit : .deflect
        case .ribbon where event.recovered > 0: return .ribbon
        default: return visual.motion
        }
    }

    func draw(in context: GraphicsContext, size: CGSize, progress: Double, reducedMotion: Bool) {
        let center = CGPoint(x: size.width / 2, y: size.height * 0.51)
        let hue = visual.hue
        let color = Color(hue: hue, saturation: 0.76, brightness: 1)
        let accent = Color(hue: (hue + 0.10).truncatingRemainder(dividingBy: 1), saturation: 0.49, brightness: 1)
        let opacity = reducedMotion ? 1 : min(1, (1 - progress) * 4.5)
        let isPreparation = event.prepared && event.followup == 0 && !event.hasPlayerEffect
        var marks = context
        marks.opacity = opacity

        guard let symbol = marks.resolveSymbol(id: 0) else { return }
        if reducedMotion || isPreparation || (event.skill == .chronoa && event.survived) {
            drawSymbol(symbol, in: marks, at: center, scale: isPreparation ? 0.68 : 1, rotation: 0)
            return
        }

        let count = isEnemy && event.hitCount > 1 ? min(8, event.hitCount) : layerCount
        for index in 0..<count {
            let delayed = max(0, min(1, (progress - Double(index) * 0.065) * (count > 1 ? 1.25 : 1)))
            if index > 0 && delayed == 0 { continue }
            let origin = centerForLayer(center, index: index, count: count)
            let path = stroke(at: origin, progress: delayed, index: index)
            marks.stroke(path, with: .color(color.opacity(0.48)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            marks.stroke(path, with: .color(index.isMultiple(of: 2) ? accent : color),
                         style: StrokeStyle(lineWidth: 2, lineCap: .round))

            let offset = symbolOffset(progress: delayed, index: index)
            let point = CGPoint(x: origin.x + offset.width, y: origin.y + offset.height)
            let growth = event.skill == .awakenedLime ? 0.7 + Double(event.phase) * 0.08 : 1
            let scale = growth * (index == 0 ? 1 : 0.58) * (0.65 + sin(.pi * delayed) * 0.43)
            drawSymbol(symbol, in: marks, at: point, scale: scale, rotation: rotation(progress: delayed, index: index))
        }
    }

    private var layerCount: Int {
        switch event.skill {
        case .kohaku: return max(1, event.phase)
        case .ganzo: return max(1, 4 - event.phase)
        case .tetra: return max(1, 5 - event.phase)
        case .blueDragon where event.prevented > 0: return 1
        case .pyonkichi: return 3
        default: break
        }
        switch motion {
        case .split, .cross, .pincer, .assemble, .unravel: return 2
        case .bloom, .scatter, .rain, .packet: return 3
        default: return 1
        }
    }

    private func centerForLayer(_ center: CGPoint, index: Int, count: Int) -> CGPoint {
        guard count > 1 else { return center }
        let spread = Double(index) - Double(count - 1) / 2
        return CGPoint(x: center.x + spread * (count > 4 ? 9 : 15),
                       y: center.y + (index.isMultiple(of: 2) ? -5 : 5))
    }

    private func drawSymbol(_ symbol: GraphicsContext.ResolvedSymbol, in context: GraphicsContext,
                            at point: CGPoint, scale: Double, rotation: Double) {
        var layer = context
        layer.translateBy(x: point.x, y: point.y)
        layer.rotate(by: .degrees(rotation))
        layer.scaleBy(x: scale, y: scale)
        layer.draw(symbol, at: .zero)
    }

    private func symbolOffset(progress p: Double, index: Int) -> CGSize {
        let side: Double = (index + (event.skill == .blueDragon ? event.phase : 0)).isMultiple(of: 2) ? -1 : 1
        let wave = sin(.pi * p)
        if event.skill == .necky {
            let entry = min(1, p / 0.30)
            let scatter = max(0, (p - 0.30) / 0.70)
            return CGSize(width: -40 * (1 - entry) + side * scatter * 36, height: -scatter * 19)
        }
        switch motion {
        case .hop: return CGSize(width: -43 + p * 63, height: -abs(sin(p * .pi * 3)) * 27)
        case .thrust, .dash: return CGSize(width: -54 + min(1, p * 1.65) * 61, height: 0)
        case .slash, .cross: return CGSize(width: side * (40 - p * 69), height: 25 - p * 46)
        case .strike: return CGSize(width: side * 11, height: -44 + min(1, p * 2.5) * 46)
        case .rebound: return CGSize(width: -42 + p * 61, height: p < 0.25 ? 8 : -wave * 25)
        case .split, .dissolve: return CGSize(width: side * p * 38, height: -p * 8)
        case .assemble, .pincer: return CGSize(width: side * (1 - p) * 40, height: (1 - p) * 17)
        case .deflect: return CGSize(width: p * 41, height: -wave * 30)
        case .ribbon, .sway: return CGSize(width: sin(p * .pi * 2) * 20, height: -p * 16)
        case .spiral, .orbit: return CGSize(width: cos(p * .pi * 2) * 26, height: sin(p * .pi * 2) * 18)
        case .rain: return CGSize(width: side * 6, height: -26 + p * 51)
        case .drift, .ascend: return CGSize(width: side * wave * 13, height: 16 - p * 43)
        case .glide: return CGSize(width: -47 + p * 70, height: -wave * 24)
        case .packet: return CGSize(width: -42 + p * 55, height: side * 9)
        case .rewind: return CGSize(width: sin(p * .pi * 2) * -13, height: -wave * 9)
        case .unravel: return CGSize(width: side * p * 28, height: -wave * 12)
        case .bloom, .scatter: return CGSize(width: side * p * 16, height: -p * 26)
        case .curtain, .wall, .open: return CGSize(width: 0, height: (1 - p) * 19)
        case .fan, .ring, .ripple, .pulse, .glow, .ground, .breathe, .scan, .tether: return .zero
        }
    }

    private func rotation(progress p: Double, index: Int) -> Double {
        switch motion {
        case .rewind: return -180 * p
        case .orbit, .spiral: return 180 * p
        case .hop, .sway, .breathe: return 16 * sin(p * .pi * 2)
        case .cross, .split, .fan, .unravel: return (index.isMultiple(of: 2) ? -1 : 1) * 45 * p
        default: return 0
        }
    }

    private func stroke(at center: CGPoint, progress p: Double, index: Int) -> Path {
        let radius = 10 + 39 * p
        let side: Double = index.isMultiple(of: 2) ? -1 : 1
        var path = Path()
        switch motion {
        case .ring, .ripple, .pulse, .glow, .breathe, .ground:
            let height = motion == .ground ? radius * 0.27 : radius * 0.55
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - height,
                                       width: radius * 2, height: height * 2))
            if motion == .ripple { path.addEllipse(in: CGRect(x: center.x - radius * 0.62, y: center.y - height * 0.62,
                                                             width: radius * 1.24, height: height * 1.24)) }
        case .wall, .curtain, .assemble, .open, .scan, .packet:
            let width = motion == .scan ? 100 * p : 18 + 65 * p
            let height = motion == .packet ? 14.0 : 15 + 26 * p
            path.addRoundedRect(in: CGRect(x: center.x - width / 2, y: center.y - height / 2,
                                           width: width, height: height), cornerSize: CGSize(width: 5, height: 5))
        case .strike:
            path.move(to: CGPoint(x: center.x - 9 * side, y: center.y - 36))
            path.addLines([CGPoint(x: center.x + 6 * side, y: center.y - 16),
                           CGPoint(x: center.x - 5 * side, y: center.y - 8),
                           CGPoint(x: center.x + 4 * side, y: center.y + 22 * p)])
        case .thrust, .dash, .slash, .cross, .rain, .ascend, .split:
            let offset = symbolOffset(progress: p, index: index)
            path.move(to: CGPoint(x: center.x - offset.width * 0.8, y: center.y - offset.height))
            path.addLine(to: CGPoint(x: center.x + offset.width * 1.2, y: center.y + offset.height))
        case .orbit, .spiral, .rewind, .pincer, .fan:
            let start = side < 0 ? -168.0 : 12.0
            path.addArc(center: center, radius: radius * 0.68,
                        startAngle: .degrees(start), endAngle: .degrees(start + 42 + 134 * p), clockwise: false)
        case .hop, .rebound, .glide, .deflect, .ribbon, .sway, .drift, .tether, .unravel:
            let offset = symbolOffset(progress: p, index: index)
            path.move(to: CGPoint(x: center.x - 38 * side, y: center.y + 11))
            path.addQuadCurve(to: CGPoint(x: center.x + offset.width, y: center.y + offset.height),
                              control: CGPoint(x: center.x, y: center.y - 27 * sin(.pi * p)))
        case .bloom, .scatter, .dissolve:
            for ray in 0..<5 {
                let angle = (Double(ray) / 5 + p * 0.1) * .pi * 2
                let start = radius * 0.63
                path.move(to: CGPoint(x: center.x + cos(angle) * start, y: center.y + sin(angle) * start))
                path.addLine(to: CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius))
            }
        }
        return path
    }
}

#if DEBUG
private struct OtomoSkillEffectPreview: View {
    @State private var activation: OtomoSkillActivation?

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "target")
                .font(.system(size: 70))
                .frame(width: 180, height: 115)
                .overlay { OtomoSkillOverlay(activation: activation, placement: .enemy) }
            ProgressView(value: 0.65)
                .frame(width: 180)
                .tint(.green)
                .padding(.vertical, 28)
                .overlay { OtomoSkillOverlay(activation: activation, placement: .player) }
            HStack {
                Button("追撃") {
                    activation = OtomoBattleOutcome(hp: 100, enemyHP: 30, followup: 27, hitCount: 1)
                        .activation(for: .pyonkichi, step: 3)
                }
                Button("軽減") {
                    activation = OtomoBattleOutcome(hp: 88, enemyHP: 100, prevented: 12)
                        .activation(for: .necky, step: 1)
                }
                Button("回復") {
                    activation = OtomoBattleOutcome(hp: 88, enemyHP: 100, recovered: 8)
                        .activation(for: .ussan, step: 3)
                }
            }
            .buttonStyle(.bordered)
        }
        .padding(30)
        .background(Color(red: 0.12, green: 0.15, blue: 0.19))
        .preferredColorScheme(.dark)
    }
}

#Preview("オトモの追撃・軽減・回復") {
    OtomoSkillEffectPreview()
}

#Preview("オトモのスキル詳細") {
    OtomoSkillDetailsView(skill: .chronoa)
        .padding()
        .background(Color.black)
}
#endif
