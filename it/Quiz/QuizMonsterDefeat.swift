import SwiftUI

enum QuizMonsterDefeatStyle: Int, CaseIterable {
    case starlight, crystal, vortex, burst

    static func resolve(imageName: String, attackStyle: Int) -> Self {
        // Stable across renders; different artwork and finishing attacks vary the exit.
        let seed = imageName.utf8.reduce(0) { ($0 + Int($1)) % allCases.count }
        return allCases[(seed + max(0, attackStyle) % allCases.count) % allCases.count]
    }

    var color: Color {
        switch self {
        case .starlight: return Color(red: 1, green: 0.82, blue: 0.35)
        case .crystal: return Color(red: 0.4, green: 0.9, blue: 1)
        case .vortex: return Color(red: 0.78, green: 0.57, blue: 1)
        case .burst: return Color(red: 1, green: 0.57, blue: 0.3)
        }
    }
}

enum QuizMonsterDefeatChoreography {
    // Fits the shortest existing interval: down at 0.65s, next question at 1.2s.
    static let duration = 0.48

    static func phase(_ progress: Double, from start: Double, to end: Double) -> Double {
        let p = min(1, max(0, (progress - start) / (end - start)))
        return p * p * (3 - 2 * p)
    }

    static func pose(style: QuizMonsterDefeatStyle, progress: Double, reduceMotion: Bool)
        -> (scaleX: Double, scaleY: Double, rotation: Double, rise: Double, opacity: Double) {
        let p = min(1, max(0, progress))
        guard !reduceMotion else { return (1, 1, 0, 0, 1 - p) }
        let release = phase(p, from: 0.12, to: 0.88)
        let impact = sin(min(1, p / 0.3) * .pi)
        let fade = 1 - phase(p, from: 0.12, to: 0.75)
        switch style {
        case .starlight:
            return (1 - release * 0.24, 1 + release * 0.2, -impact * 2, -release * 0.22, fade)
        case .crystal:
            return (1 + impact * 0.06, 1 - impact * 0.06, -impact * 3, 0, fade)
        case .vortex:
            let scale = max(0.01, 1 - release)
            return (scale, scale, release * 210, -release * 0.08, 1 - release)
        case .burst:
            return (1 + impact * 0.14, 1 - impact * 0.14, impact * 4, 0, fade)
        }
    }

    static func fragment(index: Int, style: QuizMonsterDefeatStyle, progress: Double)
        -> (x: Double, y: Double, rotation: Double, scale: Double, opacity: Double) {
        let p = phase(progress, from: 0.09, to: 0.94)
        let column = (index / 2) % 3
        let row = index / 6
        let direction = Double(column - 1) + (index.isMultiple(of: 2) ? -0.28 : 0.28)
        let power = style == .burst ? 1.3 : 0.85
        let x = direction * p * 0.46 * power
        let y = (Double(row) - 0.7) * p * 0.55 * power + p * p * 0.23
        let rotation = Double((index * 7) % 11 - 5) * p * 13
        return (x, y, rotation, 1 - p * 0.3, 1 - phase(progress, from: 0.32, to: 0.96))
    }
}

struct QuizMonsterDefeatPlayback {
    private var imageName: String?
    private var consumed = false

    mutating func begin(imageName: String, isDefeated: Bool, isEnabled: Bool) -> Bool {
        if self.imageName != imageName || !isDefeated {
            self.imageName = imageName
            consumed = false
        }
        guard isDefeated, !consumed else { return false }
        consumed = true
        return isEnabled
    }
}

private struct QuizMonsterDefeatModifier: ViewModifier {
    let imageName: String
    let width: CGFloat
    let isDefeated: Bool
    let attackStyle: Int
    let isEnabled: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var playback = QuizMonsterDefeatPlayback()
    @State private var startedAt = Date()
    @State private var isRunning = false
    @State private var hasFinished = false
    @State private var presentedStyle = QuizMonsterDefeatStyle.starlight

    private struct PlaybackKey: Equatable {
        let imageName: String
        let defeated: Bool
        let enabled: Bool
        let reduceMotion: Bool
    }

    private var playbackKey: PlaybackKey {
        .init(imageName: imageName, defeated: isDefeated,
              enabled: isEnabled && scenePhase == .active, reduceMotion: reduceMotion)
    }

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isRunning)) { timeline in
            let progress = !isDefeated ? 0 : (isRunning
                ? min(1, max(0, timeline.date.timeIntervalSince(startedAt) / QuizMonsterDefeatChoreography.duration))
                : (hasFinished ? 1.0 : 0))
            QuizMonsterDefeatFrame(style: presentedStyle, width: width, progress: progress,
                                   showsEffect: isDefeated && playbackKey.enabled,
                                   isRunning: isRunning, reduceMotion: reduceMotion) {
                content
            }
        }
        .task(id: playbackKey) {
            isRunning = false
            hasFinished = isDefeated
            guard playback.begin(imageName: imageName, isDefeated: isDefeated,
                                 isEnabled: playbackKey.enabled) else { return }
            presentedStyle = .resolve(imageName: imageName, attackStyle: attackStyle)
            startedAt = Date()
            isRunning = true
            do {
                try await Task.sleep(nanoseconds: UInt64(QuizMonsterDefeatChoreography.duration * 1_000_000_000))
                try Task.checkCancellation()
                isRunning = false
            } catch {
                // The successor task settles the defeated sprite; it never replays on resume.
            }
        }
    }
}

extension View {
    func monsterDefeat(imageName: String, width: CGFloat, isDefeated: Bool,
                       attackStyle: Int = 0, isEnabled: Bool = true) -> some View {
        modifier(QuizMonsterDefeatModifier(imageName: imageName, width: width, isDefeated: isDefeated,
                                          attackStyle: attackStyle, isEnabled: isEnabled))
    }
}

/// Shared by the battle and the rendered preview, including the actual sprite fragments.
struct QuizMonsterDefeatFrame<Artwork: View>: View {
    let style: QuizMonsterDefeatStyle
    let width: CGFloat
    let progress: Double
    let showsEffect: Bool
    let isRunning: Bool
    let reduceMotion: Bool
    @ViewBuilder var artwork: () -> Artwork

    private var fragmentsArtwork: Bool {
        showsEffect && !reduceMotion && (style == .crystal || style == .burst)
    }

    var body: some View {
        let pose = QuizMonsterDefeatChoreography.pose(style: style, progress: progress,
                                                    reduceMotion: reduceMotion)
        artwork()
            .scaleEffect(x: pose.scaleX, y: pose.scaleY)
            .rotationEffect(.degrees(pose.rotation))
            .offset(y: width * pose.rise)
            .opacity(fragmentsArtwork ? 0 : pose.opacity)
            .background {
                if showsEffect, isRunning, !reduceMotion {
                    Canvas { context, size in
                        QuizMonsterDefeatRenderer(style: style)
                            .drawBackdrop(in: &context, size: size, progress: progress)
                    }
                    .frame(width: width * 1.9, height: width * 1.7)
                }
            }
            .overlay {
                if fragmentsArtwork, isRunning {
                    Canvas { context, size in
                        if let sprite = context.resolveSymbol(id: 0) {
                            QuizMonsterDefeatRenderer(style: style)
                                .drawFragments(sprite, in: &context, size: size, width: width, progress: progress)
                        }
                    } symbols: {
                        artwork().frame(width: width, height: width).tag(0)
                    }
                    .frame(width: width * 1.9, height: width * 1.7)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .overlay {
                if showsEffect, isRunning, !reduceMotion {
                    Canvas { context, size in
                        QuizMonsterDefeatRenderer(style: style)
                            .drawParticles(in: &context, size: size, progress: progress)
                    }
                    .frame(width: width * 1.9, height: width * 1.7)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}

private struct QuizMonsterDefeatRenderer {
    let style: QuizMonsterDefeatStyle

    private func point(_ center: CGPoint, angle: Double, radius: Double) -> CGPoint {
        CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }

    private func glow(in context: inout GraphicsContext, center: CGPoint, radius: Double, opacity: Double) {
        guard radius > 0, opacity > 0 else { return }
        var layer = context
        layer.opacity *= opacity
        layer.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                          width: radius * 2, height: radius * 2)),
                   with: .radialGradient(Gradient(colors: [style.color.opacity(0.8), style.color.opacity(0.2), .clear]),
                                         center: center, startRadius: 0, endRadius: radius))
    }

    func drawBackdrop(in context: inout GraphicsContext, size: CGSize, progress p: Double) {
        guard p > 0, p < 1 else { return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) * 0.44
        let release = QuizMonsterDefeatChoreography.phase(p, from: 0.08, to: 0.92)
        let fade = 1 - QuizMonsterDefeatChoreography.phase(p, from: 0.48, to: 1)
        context.opacity = fade
        glow(in: &context, center: center, radius: radius * (0.5 + release * 0.5),
             opacity: sin(p * .pi) * 0.75)

        switch style {
        case .starlight:
            // Long rising columns give this exit a vertical silhouette.
            for index in 0..<7 {
                let x = center.x + Double(index - 3) * radius * 0.16
                let height = radius * (0.55 + Double(index % 3) * 0.17) * sin(p * .pi)
                let rect = CGRect(x: x - radius * 0.025, y: center.y - height,
                                  width: radius * 0.05, height: height * 1.4)
                context.fill(Path(roundedRect: rect, cornerRadius: radius * 0.025),
                             with: .linearGradient(Gradient(colors: [.clear, style.color.opacity(0.65), .clear]),
                                                   startPoint: CGPoint(x: x, y: rect.minY),
                                                   endPoint: CGPoint(x: x, y: rect.maxY)))
            }
        case .crystal:
            // Three long cuts cross before the actual sprite separates into shards.
            for index in 0..<3 {
                let angle = Double(index) * .pi / 3 + 0.25
                var cut = Path()
                cut.move(to: point(center, angle: angle, radius: radius * (0.15 + release * 0.9)))
                cut.addLine(to: point(center, angle: angle + .pi, radius: radius * (0.15 + release * 0.9)))
                context.stroke(cut, with: .color(style.color.opacity((1 - release) * 0.8)), lineWidth: 2)
            }
        case .vortex:
            let core = radius * (0.45 - release * 0.3)
            context.fill(Path(ellipseIn: CGRect(x: center.x - core, y: center.y - core,
                                                width: core * 2, height: core * 2)),
                         with: .radialGradient(Gradient(colors: [Color(red: 0.08, green: 0.04, blue: 0.15),
                                                                 style.color.opacity(0.45), .clear]),
                                               center: center, startRadius: 0, endRadius: core))
            for index in 0..<4 {
                let r = radius * (0.91 - release * 0.73) * (1 - Double(index) * 0.13)
                let angle = Double(index) * 90 + release * 290
                var arc = Path()
                arc.addArc(center: center, radius: r, startAngle: .degrees(angle),
                           endAngle: .degrees(angle + 195), clockwise: false)
                context.stroke(arc, with: .color(index.isMultiple(of: 2) ? style.color : .white.opacity(0.8)),
                               style: StrokeStyle(lineWidth: index == 0 ? 3 : 1.5, lineCap: .round))
            }
        case .burst:
            let r = radius * (0.3 + release * 0.72)
            var burst = Path()
            for index in 0..<24 {
                let a = Double(index) * .pi / 12
                let reach = r * (index.isMultiple(of: 2) ? (index.isMultiple(of: 6) ? 1.18 : 0.92) : 0.5)
                let position = point(center, angle: a, radius: reach)
                if index == 0 { burst.move(to: position) } else { burst.addLine(to: position) }
            }
            burst.closeSubpath()
            context.fill(burst, with: .radialGradient(Gradient(colors: [.yellow.opacity(0.65), style.color.opacity(0.4), .clear]),
                                                     center: center, startRadius: 0, endRadius: r))
            context.stroke(burst, with: .color(style.color.opacity((1 - release) * 0.6)), lineWidth: 1.5)
        }
        if style != .vortex {
            let r = radius * (0.25 + release * 0.85)
            let squash = style == .starlight ? 0.32 : 0.72
            context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r * squash,
                                                  width: r * 2, height: r * squash * 2)),
                           with: .color(style.color.opacity((1 - release) * 0.8)), lineWidth: 2)
        }
    }

    func drawFragments(_ sprite: GraphicsContext.ResolvedSymbol, in context: inout GraphicsContext,
                       size: CGSize, width: CGFloat, progress: Double) {
        guard progress < 1 else { return }
        for index in 0..<12 {
            let column = (index / 2) % 3
            let row = index / 6
            let x = Double(column) * width / 3 - width / 2
            let y = Double(row) * width / 2 - width / 2
            let w = width / 3
            let h = width / 2
            let points: [CGPoint] = index.isMultiple(of: 2)
                ? [.init(x: x, y: y), .init(x: x + w, y: y), .init(x: x, y: y + h)]
                : [.init(x: x + w, y: y), .init(x: x + w, y: y + h), .init(x: x, y: y + h)]
            let pivot = CGPoint(x: points.map(\.x).reduce(0, +) / 3,
                                y: points.map(\.y).reduce(0, +) / 3)
            let pose = QuizMonsterDefeatChoreography.fragment(index: index, style: style, progress: progress)
            var piece = context
            piece.opacity *= pose.opacity
            piece.translateBy(x: size.width / 2 + pivot.x + width * pose.x,
                              y: size.height / 2 + pivot.y + width * pose.y)
            piece.rotate(by: .degrees(pose.rotation))
            piece.scaleBy(x: pose.scale, y: pose.scale)
            piece.translateBy(x: -pivot.x, y: -pivot.y)
            var clip = Path()
            clip.addLines(points)
            clip.closeSubpath()
            piece.clip(to: clip)
            piece.draw(sprite, at: .zero)
        }
    }

    func drawParticles(in context: inout GraphicsContext, size: CGSize, progress p: Double) {
        guard p > 0, p < 1 else { return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) * 0.44
        let release = QuizMonsterDefeatChoreography.phase(p, from: 0.05, to: 0.98)
        context.opacity = 1 - QuizMonsterDefeatChoreography.phase(p, from: 0.55, to: 1)
        context.blendMode = .plusLighter
        for index in 0..<32 {
            let angle = Double(index) * 2.39996
            let speed = 0.55 + Double(index % 5) * 0.1
            let position: CGPoint
            switch style {
            case .starlight:
                position = CGPoint(x: center.x + sin(angle) * radius * (0.15 + release * 0.5),
                                   y: center.y + cos(angle) * radius * 0.32 - release * radius * 0.9)
            case .crystal:
                position = CGPoint(x: center.x + cos(angle) * radius * release * speed,
                                   y: center.y + sin(angle) * radius * release * speed + release * release * radius * 0.35)
            case .vortex:
                position = point(center, angle: angle + release * 5.4,
                                 radius: radius * (1 - release) * speed)
            case .burst:
                position = point(center, angle: angle, radius: radius * (0.08 + release * speed))
                if index.isMultiple(of: 2) {
                    var ray = Path()
                    ray.move(to: position)
                    ray.addLine(to: point(center, angle: angle, radius: radius * max(0, release * speed - 0.15)))
                    context.stroke(ray, with: .color(style.color.opacity(0.7)),
                                   style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
            let r = radius * (0.018 + Double(index % 3) * 0.012) * (1 - release * 0.65)
            var particle = Path()
            if style == .crystal {
                particle.move(to: CGPoint(x: position.x - r, y: position.y + r))
                particle.addLine(to: CGPoint(x: position.x + r * 0.4, y: position.y - r * 2.6))
                particle.addLine(to: CGPoint(x: position.x + r, y: position.y + r * 0.7))
            } else if style == .vortex {
                particle.addEllipse(in: CGRect(x: position.x - r, y: position.y - r, width: r * 2, height: r * 2))
            } else {
                for corner in 0..<8 {
                    let a = Double(corner) * .pi / 4 + release * 0.5
                    let reach = r * (corner.isMultiple(of: 2) ? 1.8 : 0.35)
                    let vertex = point(position, angle: a, radius: reach)
                    if corner == 0 { particle.move(to: vertex) } else { particle.addLine(to: vertex) }
                }
            }
            particle.closeSubpath()
            context.fill(particle, with: .color(index.isMultiple(of: 4) ? .white : style.color))
        }
    }
}

#if DEBUG
struct QuizMonsterDefeatPreview: View {
    @State private var defeated = false
    var body: some View {
        VStack(spacing: 32) {
            ForEach(QuizMonsterDefeatStyle.allCases, id: \.rawValue) { style in
                Image(systemName: "ladybug.fill")
                    .resizable().scaledToFit().foregroundStyle(.mint)
                    .frame(width: 90, height: 90)
                    .monsterDefeat(imageName: "", width: 90, isDefeated: defeated, attackStyle: style.rawValue)
            }
            Button(defeated ? "もう一度" : "撃破") { defeated.toggle() }
                .buttonStyle(.borderedProminent)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.09, green: 0.13, blue: 0.2))
    }
}

struct QuizMonsterDefeatPreview_Previews: PreviewProvider {
    static var previews: some View { QuizMonsterDefeatPreview() }
}
#endif
