import SwiftUI
import UIKit

struct OtomoSkillOverlay: View {
    enum Placement { case enemy, player }
    let activation: OtomoSkillActivation?
    let placement: Placement
    var delay: Double = 0
    var isEnabled = true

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

    private let duration = 0.48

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
                    let details = event.skill.details
                    let drawing = OtomoEffectDrawing(visual: details.visual, event: event, isEnemy: placement == .enemy)
                    let symbol = UIImage(systemName: drawing.symbol) == nil ? "sparkle" : drawing.symbol
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
                        let progress = reduceMotion ? 0.42 : min(1, max(0, timeline.date.timeIntervalSince(presentation.startedAt) / duration))
                        visual(drawing, title: details.title, symbol: symbol, progress: progress)
                    }
                    .id(event.id)
                }
            }
            .allowsHitTesting(false)
            .task(id: key) {
                presentation = nil
                guard let event, key.enabled,
                      playback.begin(eventID: event.id.uuidString, isEnabled: key.enabled) else { return }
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

    private func visual(_ drawing: OtomoEffectDrawing, title: String, symbol: String, progress: Double) -> some View {
        let color = Color(hue: drawing.visual.hue, saturation: 0.72, brightness: 1)
        return Canvas { context, size in
            drawing.draw(in: context, size: size, progress: progress, reducedMotion: reduceMotion)
        } symbols: {
            Image(systemName: UIImage(systemName: symbol) == nil ? "sparkle" : symbol)
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.white, color)
                .tag(0)
        }
        .frame(width: placement == .enemy ? 156 : 124, height: placement == .enemy ? 102 : 72)
        .accessibilityHidden(true)
        .overlay(alignment: .bottom) {
            Text("\(title)  \(feedback(for: drawing.event))")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.black.opacity(0.86), in: Capsule())
                .overlay { Capsule().strokeBorder(color.opacity(0.7), lineWidth: 1) }
                .frame(width: 258)
                .accessibilityIdentifier("battle.otomo.activation")
                .opacity(reduceMotion ? 1 : min(1, (1 - progress) * 5))
        }
    }

    private func feedback(for event: OtomoSkillActivation) -> String {
        if placement == .enemy { return event.followup > 0 ? "追撃 +\(event.followup)" : "準備完了" }
        var values: [String] = []
        if event.survived { values.append("踏みとどまった") }
        if event.prevented > 0 { values.append("軽減 \(event.prevented)") }
        if event.recovered > 0 { values.append("回復 +\(event.recovered)") }
        if event.shieldGained > 0 { values.append("盾 +\(event.shieldGained)") }
        return values.isEmpty ? "準備完了" : values.joined(separator: " · ")
    }
}

struct OtomoSkillStatus: View {
    let battle: OtomoBattle

    var body: some View {
        HStack(spacing: 6) {
            if battle.shield > 0 {
                Label("\(battle.shield)", systemImage: "shield.fill")
                    .accessibilityLabel("シールド \(battle.shield)")
            }
            if let progressHint = battle.progressHint { Text(progressHint) }
        }
        .font(.caption2.weight(.bold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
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

private struct OtomoEffectDrawing {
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
