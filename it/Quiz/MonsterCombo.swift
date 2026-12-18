import SwiftUI
import UIKit

enum QuizAttackStyle: Int, CaseIterable {
    case slash
    case crossSlash
    case shockwave
    case lightning
    case flame
    case frost

    var effectStyle: QuizBattleEffectStyle {
        QuizBattleEffectStyle(rawValue: rawValue) ?? .slash
    }

    var finisherTitle: String {
        switch self {
        case .slash: return "閃光斬"
        case .crossSlash: return "双刃乱舞"
        case .shockwave: return "轟天波"
        case .lightning: return "雷鳴一閃"
        case .flame: return "紅蓮爆破"
        case .frost: return "氷華乱舞"
        }
    }
}

// One event per hit keeps repeated attacks with the same damage animated.
struct QuizAttackImpact: Identifiable {
    static let delay: TimeInterval = 0.15

    let id = UUID()
    let damage: Int?
    let isBoosted: Bool
    let style: QuizAttackStyle
    let comboStrength: Int
    let comboCount: Int

    var isFinisher: Bool { comboStrength >= 4 }
    var hitDelay: Double { QuizFinisherChoreography.windUp(strength: comboStrength) }

    init(damage: Int?, isBoosted: Bool, sequence: Int, comboCount: Int = 0) {
        self.damage = damage
        self.isBoosted = isBoosted
        self.style = QuizAttackStyle.allCases[(max(sequence, 1) - 1) % QuizAttackStyle.allCases.count]
        self.comboStrength = QuizComboPresentation.strength(for: comboCount)
        self.comboCount = max(0, comboCount)
    }

    func playHaptic() {
        UIImpactFeedbackGenerator(style: .rigid)
            .impactOccurred(intensity: min(1, 0.65 + Double(comboStrength) * 0.07 + (isBoosted ? 0.1 : 0)))
    }
}

struct QuizMonsterImpactView: View {
    let imageName: String
    let width: CGFloat
    let impact: QuizAttackImpact?
    var isIdleEnabled: Bool = true
    var motionStyle: QuizMonsterMotionStyle = .breathing
    var allowsHopping: Bool = false
    var lungeID: UUID? = nil
    var isMotionEnabled: Bool = true
    var usesPoseArtwork: Bool = false
    var showsImpactOverlay = true
    var showsImpactArtwork = true
    var isDefeated = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var consumedImpactID: UUID?
    @State private var isRecoiling = false
    @State private var isFlashing = false
    @State private var showsDamage = false
    @State private var damageHasRisen = false
    @State private var showsDamagePose = false

    private struct ImpactKey: Equatable {
        let imageName: String
        let id: UUID?
        let enabled: Bool
        let reduceMotion: Bool
    }

    private var impactKey: ImpactKey {
        .init(imageName: imageName, id: impact?.id,
              enabled: isMotionEnabled && scenePhase == .active, reduceMotion: reduceMotion)
    }

    private var recoilStrength: CGFloat { CGFloat(impact?.comboStrength ?? 1) }

    var body: some View {
        QuizMonsterMotionImage(
            imageName: imageName, width: width, style: motionStyle,
            isIdleEnabled: isIdleEnabled && !isDefeated, allowsHopping: allowsHopping && !isDefeated,
            lungeID: lungeID, isMotionEnabled: isMotionEnabled && !isDefeated,
            usesPoseArtwork: usesPoseArtwork, isDamaged: showsDamagePose
        )
            .id(imageName)
            .shadow(radius: 10)
            .brightness(isFlashing ? 0.5 : 0)
            .scaleEffect(reduceMotion || !isRecoiling ? 1 : 1 - 0.025 * recoilStrength)
            .rotationEffect(.degrees(reduceMotion || !isRecoiling ? 0 : -Double(3 + recoilStrength * 2)))
            .offset(x: reduceMotion || !isRecoiling ? 0 : 5 + recoilStrength * 3,
                    y: reduceMotion || !isRecoiling ? 0 : -3 - recoilStrength)
            .monsterDefeat(imageName: imageName, width: width, isDefeated: isDefeated,
                           attackStyle: impact?.style.rawValue ?? 0, isEnabled: isMotionEnabled)
            // Overlays keep the question and answer layout still during impact.
            .overlay {
                if showsImpactOverlay, showsImpactArtwork, let impact {
                    QuizAnimatedBattleEffect(
                        eventID: impact.id.uuidString,
                        style: impact.style.effectStyle,
                        strength: impact.comboStrength,
                        width: width,
                        startDelay: impact.hitDelay,
                        isMotionEnabled: isMotionEnabled
                    )
                }
            }
            .overlay {
                if showsImpactOverlay, let impact, let damage = impact.damage, damage > 0 {
                    Text("−\(damage)")
                        .font(.system(size: width < 120 ? 32 : 42, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(impact.isBoosted || impact.comboStrength >= 3 ? .yellow : .white)
                        .shadow(color: .black.opacity(0.9), radius: 2, x: 0, y: 2)
                        .shadow(color: impact.isBoosted ? .orange : .black.opacity(0.5), radius: 7)
                        .fixedSize()
                        .scaleEffect(reduceMotion ? 1 : (showsDamage ? 1 : 0.65))
                        .offset(y: -width * 0.22 - (reduceMotion || !damageHasRisen ? 0 : 28))
                        .opacity(showsDamage ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .task(id: impactKey) {
                resetImpact()
                guard let impact, consumedImpactID != impact.id else { return }
                consumedImpactID = impact.id
                guard impactKey.enabled else { return }

                do {
                    try await Task.sleep(nanoseconds: UInt64(impact.hitDelay * 1_000_000_000))
                    try Task.checkCancellation()
                    showsDamagePose = true
                    isFlashing = !reduceMotion
                    withAnimation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.55)) {
                        isRecoiling = true
                        showsDamage = true
                    }
                    try await Task.sleep(nanoseconds: 80_000_000)
                    withAnimation(.easeOut(duration: 0.1)) { isFlashing = false }
                    withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.55)) {
                        isRecoiling = false
                    }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.55)) {
                        damageHasRisen = true
                    }
                    try await Task.sleep(nanoseconds: 240_000_000)
                    try Task.checkCancellation()
                    showsDamagePose = false
                    try await Task.sleep(nanoseconds: 330_000_000)
                    withAnimation(.easeOut(duration: 0.18)) { showsDamage = false }
                } catch {
                    // SwiftUI cancels the sequence when the hit changes or the view disappears.
                }
            }
    }

    private func resetImpact() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isRecoiling = false
            isFlashing = false
            showsDamage = false
            damageHasRisen = false
            showsDamagePose = false
        }
    }
}

struct BattleComboTier {
    let requiredStreak: Int
    let multiplier: Double
    let title: String
    let colors: [Color]
}

enum MonsterComboSystem {
    static let tiers: [BattleComboTier] = [
        BattleComboTier(requiredStreak: 8, multiplier: 2.0, title: "必殺コンボ", colors: [Color.red, Color.orange]),
        BattleComboTier(requiredStreak: 5, multiplier: 1.5, title: "連撃", colors: [Color.orange, Color.yellow]),
        BattleComboTier(requiredStreak: 2, multiplier: 1.2, title: "コンボ開始", colors: [Color.blue, Color.cyan])
    ]

    static func tier(for comboCount: Int) -> BattleComboTier? {
        tiers.first { comboCount >= $0.requiredStreak }
    }

    static func multiplier(for comboCount: Int) -> Double {
        tier(for: comboCount)?.multiplier ?? 1.0
    }

    static func reducedComboCountAfterTimeout(from comboCount: Int) -> Int {
        comboCount / 2
    }
}

// MARK: - Combo Badge View

struct MonsterComboBadgeView: View {
    let comboCount: Int
    let multiplier: Double
    let isPulsing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tier: BattleComboTier? {
        MonsterComboSystem.tier(for: comboCount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(comboCount >= 12 ? "極限連撃" : (tier?.title ?? "COMBO"))
                .font(.system(size: 10, weight: .heavy, design: .rounded))

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(comboCount)")
                    .font(.system(size: 30, weight: .black, design: .rounded))
                    .monospacedDigit()
                Text("COMBO")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .tracking(0.5)
            }

            Text(String(format: "ATK x%.1f", multiplier))
                .font(.system(size: 11, weight: .heavy, design: .rounded))
        }
        .foregroundColor(.white)
        .fixedSize()
        .shadow(color: .black.opacity(0.9), radius: 2, x: 0, y: 2)
        .shadow(color: .black.opacity(0.55), radius: 7, x: 0, y: 2)
        .shadow(color: (tier?.colors.first ?? .clear).opacity(comboCount >= 5 ? 0.85 : 0), radius: 10)
        .scaleEffect(reduceMotion || !isPulsing ? 1 : 1.14)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.58), value: isPulsing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(comboCount)コンボ、攻撃倍率\(String(format: "%.1f", multiplier))倍")
    }
}

// MARK: - Combo Burst View

struct MonsterComboBurstView: View {
    let title: String
    let subtitle: String
    let colors: [Color]
    let isVisible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: title == "COMBO BREAK" ? 32 : 42, weight: .black, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundColor(.white)

            Text(subtitle)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .background {
            if title != "COMBO BREAK", !reduceMotion {
                ZStack {
                    Circle()
                        .stroke(LinearGradient(colors: colors + [.white], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
                        .frame(width: 130, height: 130)
                    Circle()
                        .trim(from: 0.05, to: 0.75)
                        .stroke((colors.first ?? .orange).opacity(0.7), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .frame(width: 155, height: 155)
                        .rotationEffect(.degrees(isVisible ? 75 : -45))
                    ForEach(0..<10) { index in
                        Capsule()
                            .fill((colors.last ?? .yellow).opacity(0.8))
                            .frame(width: 3, height: 14)
                            .offset(y: isVisible ? -92 : -40)
                            .rotationEffect(.degrees(Double(index) * 36))
                    }
                }
                .scaleEffect(isVisible ? 1.1 : 0.45)
                .opacity(isVisible ? 0.8 : 0)
                .animation(.easeOut(duration: 0.6), value: isVisible)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .shadow(color: .black.opacity(0.9), radius: 3, x: 0, y: 2)
        .shadow(color: .black.opacity(0.6), radius: 9, x: 0, y: 3)
        .scaleEffect(reduceMotion || isVisible ? 1 : 1.13)
        .opacity(isVisible ? 1.0 : 0.0)
        .offset(y: reduceMotion || isVisible ? 0 : 12)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.65), value: isVisible)
    }
}
