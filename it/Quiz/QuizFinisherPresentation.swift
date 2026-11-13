import SwiftUI
import UIKit

enum QuizFinisherChoreography {
    static func windUp(strength: Int) -> Double {
        strength >= 5 ? 0.38 : (strength >= 4 ? 0.32 : 0)
    }

    static func shakeDuration(strength: Int) -> Double { strength >= 5 ? 0.46 : 0.34 }
    static func shakeAmplitude(strength: Int) -> Double { strength >= 5 ? 12 : (strength >= 4 ? 8 : 0) }

    static func envelope(progress: Double) -> Double {
        guard progress > 0, progress < 1 else { return 0 }
        return min(1, sin(.pi * progress) * (1 - progress) * 1.8)
    }

    static func cameraOffset(progress: Double, strength: Int) -> (x: Double, y: Double) {
        let amplitude = shakeAmplitude(strength: strength) * envelope(progress: progress)
        return (sin(progress * .pi * 14) * amplitude,
                sin(progress * .pi * 10) * amplitude * 0.55)
    }
}

private struct QuizFinisherCameraEffect: GeometryEffect {
    var progress: Double
    let strength: Int

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = QuizFinisherChoreography.cameraOffset(progress: progress, strength: strength)
        // A small zoom covers the viewport edges while the whole battle shakes.
        let zoom = 1 + CGFloat(QuizFinisherChoreography.shakeAmplitude(strength: strength)
                              * QuizFinisherChoreography.envelope(progress: progress) * 2) / max(1, size.width)
        return ProjectionTransform(CGAffineTransform(a: zoom, b: 0, c: 0, d: zoom,
                                                     tx: (1 - zoom) * size.width / 2 + CGFloat(offset.x),
                                                     ty: (1 - zoom) * size.height / 2 + CGFloat(offset.y)))
    }
}

private struct QuizFinisherPresentationModifier: ViewModifier {
    let impact: QuizAttackImpact?
    let avatarName: String
    let isEnabled: Bool
    let shakesBattleContent: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var playback = QuizEffectPlayback()
    @State private var presentedImpact: QuizAttackImpact?
    @State private var showsCutIn = false
    @State private var cutInProgress: CGFloat = 0
    @State private var cameraProgress: Double = 1

    private struct PlaybackKey: Equatable {
        let id: UUID?
        let enabled: Bool
        let reduceMotion: Bool
    }

    private var playbackKey: PlaybackKey {
        .init(id: impact?.id, enabled: isEnabled && scenePhase == .active, reduceMotion: reduceMotion)
    }

    @ViewBuilder
    private func cameraContent(_ content: Content) -> some View {
        if shakesBattleContent {
            content
                .modifier(QuizFinisherCameraEffect(progress: cameraProgress,
                                                  strength: reduceMotion ? 0 : (presentedImpact?.comboStrength ?? 0)))
        } else {
            content
        }
    }

    func body(content: Content) -> some View {
        cameraContent(content)
            .overlay {
                if let presentedImpact {
                    QuizFinisherCutInView(impact: presentedImpact, avatarName: avatarName,
                                         progress: cutInProgress, reduceMotion: reduceMotion)
                        .opacity(showsCutIn ? 1 : 0)
                        .animation(.easeOut(duration: 0.12), value: showsCutIn)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .task(id: playbackKey) {
                resetPresentation()
                guard let impact, impact.isFinisher,
                      playback.begin(eventID: impact.id.uuidString, isEnabled: playbackKey.enabled) else { return }
                presentedImpact = impact
                showsCutIn = true
                do {
                    await Task.yield()
                    try Task.checkCancellation()
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { cutInProgress = 1 }
                    try await Task.sleep(nanoseconds: UInt64(impact.hitDelay * 1_000_000_000))
                    try Task.checkCancellation()
                    if !reduceMotion {
                        UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1)
                        if shakesBattleContent {
                            cameraProgress = 0
                            withAnimation(.linear(duration: QuizFinisherChoreography.shakeDuration(strength: impact.comboStrength))) {
                                cameraProgress = 1
                            }
                        }
                    }
                    try await Task.sleep(nanoseconds: 160_000_000)
                    showsCutIn = false
                } catch {
                    // A new hit, pause, or disappearance cancels the entire choreography.
                }
            }
    }

    private func resetPresentation() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            presentedImpact = nil
            showsCutIn = false
            cutInProgress = 0
            cameraProgress = 1
        }
    }
}

extension View {
    func quizFinisherPresentation(impact: QuizAttackImpact?, avatarName: String, isEnabled: Bool = true,
                                 shakesBattleContent: Bool = true) -> some View {
        modifier(QuizFinisherPresentationModifier(impact: impact, avatarName: avatarName,
                                                  isEnabled: isEnabled, shakesBattleContent: shakesBattleContent))
    }
}

private struct QuizFinisherCutInView: View {
    let impact: QuizAttackImpact
    let avatarName: String
    let progress: CGFloat
    let reduceMotion: Bool

    private var isUltimate: Bool { impact.comboStrength >= 5 }
    private var accent: Color { isUltimate ? .purple : .orange }

    var body: some View {
        if reduceMotion {
            HStack(spacing: 10) {
                Image(systemName: "bolt.fill").foregroundColor(.yellow)
                Text("\(isUltimate ? "極限奥義" : "必殺技") · \(impact.style.finisherTitle)")
                    .font(.headline)
                Text("\(impact.comboCount) COMBO").font(.caption.bold())
            }
            .foregroundColor(.white)
            .padding(14)
            .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 16)
            .padding(.top, 72)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            GeometryReader { geometry in
                let bannerWidth = min(geometry.size.width + 48, 720)
                let compact = geometry.size.width < 390
                ZStack {
                    Color.black.opacity(0.3).ignoresSafeArea()
                    ZStack {
                        QuizFinisherBandShape()
                            .fill(LinearGradient(colors: [.black, accent.opacity(0.95), .black],
                                                 startPoint: .leading, endPoint: .trailing))
                        QuizFinisherSpeedLines()
                            .stroke(.yellow.opacity(0.4), lineWidth: 1.5)
                            .offset(x: (progress - 0.5) * 80)
                        QuizFinisherBandShape()
                            .stroke(.yellow.opacity(0.9), lineWidth: isUltimate ? 4 : 2)
                        HStack(spacing: compact ? 4 : 14) {
                            Image(otomo: avatarName.isEmpty ? "defaultIcon" : avatarName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: compact ? 105 : 135, height: 175)
                                .scaleEffect(isUltimate ? 1.18 : 1.08)
                                .shadow(color: .yellow.opacity(0.8), radius: 12)
                                .offset(x: (1 - progress) * -70)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(isUltimate ? "ULTIMATE ARTS" : "SPECIAL ATTACK")
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .tracking(3)
                                    .foregroundColor(.yellow)
                                Text(isUltimate ? "極限奥義" : "必殺技")
                                    .font(.system(size: 16, weight: .black))
                                Text(impact.style.finisherTitle)
                                    .font(.system(size: compact ? 31 : 38, weight: .black, design: .rounded))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Text("\(impact.comboCount) COMBO")
                                    .font(.system(size: 23, weight: .black, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(.yellow)
                            }
                            .foregroundColor(.white)
                            .shadow(color: .black, radius: 3, y: 2)
                            .offset(x: (1 - progress) * 50)
                        }
                        .frame(maxWidth: 590)
                        .padding(.horizontal, 26)
                    }
                    .frame(width: bannerWidth, height: isUltimate ? 235 : 210)
                    .rotationEffect(.degrees(-6))
                    .offset(x: (1 - progress) * -geometry.size.width)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            }
            .ignoresSafeArea()
        }
    }
}

private struct QuizFinisherBandShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + 20))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 20))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct QuizFinisherSpeedLines: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in 0..<18 {
            let y = rect.height * CGFloat(index) / 18
            let start = CGFloat(index % 4) * rect.width * 0.05 - rect.width * 0.1
            path.move(to: CGPoint(x: start, y: y))
            path.addLine(to: CGPoint(x: start + rect.width * (index.isMultiple(of: 3) ? 0.9 : 0.36), y: y - 8))
        }
        return path
    }
}
