import SwiftUI
import UIKit

enum QuizMonsterMotionStyle: Equatable {
    case breathing, squishy, floating, heavy, swaying

    /// Match the existing artwork; shared dungeon/review views keep their gentle breathing.
    static func learningStyle(for imageName: String) -> Self {
        switch imageName {
        case "nwBasicMonster1", "scRelatedMonster1", "dbSQLMonster1", "computerSystemMonster1", "computerSystemMonster2", "sekkeiMonster2", "beginnerMonster2":
            return .squishy
        case "sgThreatsMonster1", "scManagementMonster1", "nwBasicMonster2", "nwSecurityMonster2",
             "infoStrategyMonster1",
             "infoManagementMonster2", "appliedBasicMonster1", "appliedBasicMonster2",
             "appliedStrategyMonster2",
             "netwarkTusinMonster2", "networkMonster1", "networkMonster2",
             "intermediateMonster1", "intermediateMonster2", "godMonster1":
            return .floating
        case "sgBasicMonster2", "sgThreatsMonster2", "scTechnologyMonster1", "scTechnologyMonster2",
             "scAttacksMonster2", "nwOperationsMonster2", "dbBasicMonster2", "dbDesignMonster2",
             "itTechnologyMonster1", "itTechnologyMonster2",
             "infoManagementMonster1", "infoStrategyMonster2",
             "softHardMonster2", "kikakuMonster2", "unyouhoshuMonster2",
             "databaseMonster1", "databaseMonster2", "advancedMonster1", "advancedMonster2":
            return .heavy
        default:
            return .swaying
        }
    }

    fileprivate var idleDuration: Double {
        switch self {
        case .breathing: return 1.6
        case .squishy: return 1.15
        case .floating: return 1.7
        case .heavy: return 2.1
        case .swaying: return 1.35
        }
    }

    fileprivate func idlePose(width: CGFloat) -> QuizMonsterPose {
        switch self {
        case .breathing:
            return .init(scaleX: 0.988, scaleY: 1.018, y: -min(3, width * 0.02))
        case .squishy:
            return .init(scaleX: 1.045, scaleY: 0.95)
        case .floating:
            return .init(rotation: 1.8, x: min(2, width * 0.015), y: -min(7, width * 0.045))
        case .heavy:
            return .init(scaleX: 1.008, scaleY: 1.018, rotation: -0.8)
        case .swaying:
            return .init(scaleX: 0.995, scaleY: 1.012, rotation: 2, x: min(2, width * 0.015))
        }
    }
}

enum QuizMonsterLungeTiming {
    static let windUp: Double = 0.35
    static let strike: Double = 0.15
    static let impactDelay = windUp + strike
}

private struct QuizMonsterPose {
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
    var rotation: Double = 0
    var x: CGFloat = 0
    var y: CGFloat = 0
}

enum QuizMonsterArtworkState {
    case idle, attack, damage

    static func resolve(isEnabled: Bool, isDamaged: Bool, isAttacking: Bool,
                        hasAttack: Bool, hasDamage: Bool) -> Self {
        guard isEnabled else { return .idle }
        if isDamaged { return hasDamage ? .damage : .idle }
        return isAttacking && hasAttack ? .attack : .idle
    }
}

/// A single cancellable sequence owns the image transform: a lunge interrupts idle/hopping.
/// Transforms never change the question, HP bar, or answer layout.
struct QuizMonsterMotionImage: View {
    let imageName: String
    let width: CGFloat
    var style: QuizMonsterMotionStyle = .breathing
    var isIdleEnabled = true
    var allowsHopping = false
    var lungeID: UUID?
    var isMotionEnabled = true
    var usesPoseArtwork = false
    var isDamaged = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var pose = QuizMonsterPose()
    @State private var consumedLungeID: UUID?
    @State private var isAttacking = false

    private struct AnimationKey: Equatable {
        let canAnimate: Bool
        let idle: Bool
        let hopping: Bool
        let style: QuizMonsterMotionStyle
        let width: CGFloat
        let lungeID: UUID?
        let isDamaged: Bool
        let reduceMotion: Bool
    }

    private var animationKey: AnimationKey {
        AnimationKey(canAnimate: isMotionEnabled && scenePhase == .active,
                     idle: isIdleEnabled, hopping: allowsHopping, style: style,
                     width: width, lungeID: lungeID, isDamaged: isDamaged,
                     reduceMotion: reduceMotion)
    }

    var body: some View {
        let hasAttack = usesPoseArtwork && UIImage(named: "\(imageName)-attack") != nil
        let hasDamage = usesPoseArtwork && UIImage(named: "\(imageName)-damage") != nil
        let artworkState = QuizMonsterArtworkState.resolve(
            isEnabled: isMotionEnabled && scenePhase == .active, isDamaged: isDamaged,
            isAttacking: isAttacking, hasAttack: hasAttack, hasDamage: hasDamage
        )
        return ZStack {
            R2Artwork(imageName, isVisible: artworkState == .idle, displayWidth: width)
                .scaledToFit()
                .opacity(artworkState == .idle ? 1 : 0)
            if hasAttack {
                R2Artwork("\(imageName)-attack", isVisible: artworkState == .attack, displayWidth: width)
                    .scaledToFit()
                    .opacity(artworkState == .attack ? 1 : 0)
            }
            if hasDamage {
                R2Artwork("\(imageName)-damage", isVisible: artworkState == .damage, displayWidth: width)
                    .scaledToFit()
                    .opacity(artworkState == .damage ? 1 : 0)
            }
        }
            .frame(width: width, height: usesPoseArtwork ? width : nil)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: artworkState)
            .scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom)
            .rotationEffect(.degrees(pose.rotation), anchor: .bottom)
            .offset(x: pose.x, y: pose.y)
            .task(id: animationKey) {
                await animate(animationKey)
            }
            .onDisappear { resetPose() }
    }

    @MainActor
    private func animate(_ key: AnimationKey) async {
        guard !Task.isCancelled else { return }
        resetPose()
        let hasNewLunge = key.lungeID != nil && key.lungeID != consumedLungeID
        // Consume even while paused so an old attack never replays on foreground/resume.
        consumedLungeID = key.lungeID
        guard key.canAnimate, !key.isDamaged else { return }

        do {
            await Task.yield()
            try Task.checkCancellation()
            if hasNewLunge {
                if key.reduceMotion {
                    isAttacking = true
                    try await Task.sleep(nanoseconds: 350_000_000)
                    try Task.checkCancellation()
                    isAttacking = false
                } else {
                    try await lunge()
                }
            }
            guard !key.reduceMotion else { return }
            guard key.idle else { return }

            var nextHop = Date().addingTimeInterval(Double.random(in: 7...12))
            while !Task.isCancelled {
                try await transition(to: style.idlePose(width: width), duration: style.idleDuration)
                try await transition(to: QuizMonsterPose(), duration: style.idleDuration)
                if key.hopping && Date() >= nextHop {
                    try await hop()
                    nextHop = Date().addingTimeInterval(Double.random(in: 7...12))
                }
            }
        } catch {
            // The next task resets the pose. A cancelled task must not overwrite its successor.
        }
    }

    @MainActor
    private func hop() async throws {
        let height = min(style == .heavy ? 8 : 15, width * (style == .heavy ? 0.05 : 0.09))
        try await transition(to: .init(scaleX: 1.035, scaleY: 0.955), duration: 0.13)
        try await transition(to: .init(scaleX: 0.975, scaleY: 1.035, y: -height),
                             duration: 0.2, animation: .easeOut(duration: 0.2))
        try await transition(to: .init(scaleX: 1.045, scaleY: 0.95),
                             duration: 0.18, animation: .easeIn(duration: 0.18))
        try await transition(to: QuizMonsterPose(), duration: 0.26,
                             animation: .spring(response: 0.26, dampingFraction: 0.6))
    }

    @MainActor
    private func lunge() async throws {
        try await transition(to: .init(scaleX: 1.04, scaleY: 0.9, rotation: -3, y: -2),
                             duration: QuizMonsterLungeTiming.windUp)
        isAttacking = true
        try await transition(to: .init(scaleX: 1.14, scaleY: 1.12, rotation: 2,
                                      y: min(16, width * 0.1)),
                             duration: QuizMonsterLungeTiming.strike,
                             animation: .easeIn(duration: QuizMonsterLungeTiming.strike))
        try await Task.sleep(nanoseconds: 80_000_000)
        try Task.checkCancellation()
        isAttacking = false
        try await transition(to: QuizMonsterPose(), duration: 0.26,
                             animation: .spring(response: 0.26, dampingFraction: 0.72))
    }

    @MainActor
    private func transition(to nextPose: QuizMonsterPose, duration: Double,
                            animation: Animation? = nil) async throws {
        try Task.checkCancellation()
        withAnimation(animation ?? .easeInOut(duration: duration)) { pose = nextPose }
        try await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
    }

    private func resetPose() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            pose = QuizMonsterPose()
            isAttacking = false
        }
    }
}

#if DEBUG
struct QuizMonsterMotionPreview: View {
    @State private var imageName = "computerSystemMonster1"
    @State private var lungeID: UUID?
    @State private var impact: QuizAttackImpact?
    @State private var paused = false

    var body: some View {
        VStack(spacing: 28) {
            Text("モンスターの動き").font(.title2.bold())
            Picker("モンスター", selection: $imageName) {
                Text("スライム").tag("computerSystemMonster1")
                Text("飛行").tag("infoStrategyMonster1")
                Text("重量級").tag("itTechnologyMonster2")
                Text("獣").tag("kaihatuMonster1")
            }
            .pickerStyle(.segmented)
            Text("待機中は、ときどき小さく跳ねます。")
                .font(.subheadline)
            QuizMonsterImpactView(
                imageName: imageName, width: 160, impact: impact,
                isIdleEnabled: !paused, motionStyle: .learningStyle(for: imageName),
                allowsHopping: true, lungeID: lungeID, isMotionEnabled: !paused,
                usesPoseArtwork: true
            )
            .id(imageName)
            .frame(height: 210)
            HStack(spacing: 32) {
                Button("正解") {
                    lungeID = nil
                    impact = QuizAttackImpact(damage: 30, isBoosted: false, sequence: 1)
                }
                Button("不正解") {
                    impact = nil
                    lungeID = UUID()
                }
            }
            .buttonStyle(.borderedProminent)
            Toggle("一時停止", isOn: $paused)
        }
        .padding(24)
    }
}

struct QuizMonsterMotionPreview_Previews: PreviewProvider {
    static var previews: some View { QuizMonsterMotionPreview() }
}
#endif
