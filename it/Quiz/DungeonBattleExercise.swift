import SwiftUI

struct DungeonBattleExercise<Enemy: View, Artwork: View, Status: View>: View {
    let floor: Int
    let question: QuizQuestion
    let level: QuizLevel
    let questionIndex: Int
    let selectedAnswerIndex: Int?
    let remainingSeconds: Int
    let tutorialStep: Int
    let isInputEnabled: Bool
    let isMotionEnabled: Bool
    let impact: QuizAttackImpact?
    let combo: Int
    var timeoutMessage: String? = nil
    let onAnswer: (Int) -> Void
    let onDetailPresentationChanged: (Bool) -> Void
    let onMenu: () -> Void
    let onBookmarkPremiumRequested: () -> Void
    @ViewBuilder var enemyStatus: () -> Enemy
    @ViewBuilder var artwork: (CGFloat) -> Artwork
    @ViewBuilder var playerStatus: () -> Status

    private enum TutorialTarget: Hashable {
        case question, answers, playerStatus
    }

    private var tutorialTarget: TutorialTarget? {
        // The timer and its question card share a scroll destination.
        switch tutorialStep {
        case 4, 7: return .question
        case 5: return .answers
        case 6: return .playerStatus
        default: return nil
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let metrics = QuizBattleLayoutMetrics(availableHeight: geometry.size.height, isPad: isIPad())
            let stageHeight = metrics.passportStageHeight(topInset: geometry.safeAreaInsets.top,
                                                          bottomInset: geometry.safeAreaInsets.bottom)
            QuizBattleScrollView(questionIndex: questionIndex, scrollTarget: tutorialTarget.map(AnyHashable.init)) {
                PracticeBattleLayout(metrics: metrics, groundedStageHeight: stageHeight, minimumStageHeight: 44, showsQuestionBar: true) {
                    HStack(spacing: 8) {
                        PracticeMenuButton(action: onMenu)
                        enemyStatus()
                    }
                    .padding(.horizontal, 12)
                    PracticeBattleStage(isGrounded: true) { size in
                        artwork(size)
                            .background(alignment: .bottom) {
                                if size > 0 {
                                    platform(width: min(geometry.size.width * 0.9, size * 1.5))
                                }
                            }
                    }
                    .overlay {
                        PracticeHitFeedback(impact: impact, combo: combo,
                                            isEnabled: isMotionEnabled && selectedAnswerIndex == question.correctAnswerIndex,
                                            timeoutMessage: timeoutMessage)
                    }
                    questionCard
                        .anchorPreference(key: PracticeDeckEdge.self, value: .bounds) { $0 }
                        .id(TutorialTarget.question)
                    playerStatus()
                        .dungeonBattleTutorialTarget(6, activeStep: tutorialStep)
                        .zIndex(1)
                        .id(TutorialTarget.playerStatus)
                    PracticeAnswers(
                        question: question, selectedIndex: selectedAnswerIndex,
                        compact: geometry.size.height < 700,
                        isMotionEnabled: isMotionEnabled, onAnswer: onAnswer
                    )
                    .id(questionIndex)
                    .disabled(!isInputEnabled)
                    .dungeonBattleTutorialTarget(5, activeStep: tutorialStep)
                    .id(TutorialTarget.answers)
                }
            }
        }
        .modifier(PracticeDeckBackground())
    }

    private var questionCard: some View {
        PracticeBattleQuestion(
            question: question, level: DungeonExpansionQuestions.level(for: question.sourceQuizLevel, fallback: level),
            selectedIndex: selectedAnswerIndex, remainingSeconds: remainingSeconds,
            isBookmarkEnabled: isInputEnabled, allowsTermIntroduction: isInputEnabled,
            onBookmarkPremiumRequested: onBookmarkPremiumRequested,
            onDetailPresentationChanged: onDetailPresentationChanged
        )
        .overlay(alignment: .top) {
            Color.clear.frame(height: PracticeBattleLayout.questionBarHeight)
                .dungeonBattleTutorialTarget(7, activeStep: tutorialStep)
                .allowsHitTesting(false)
        }
        .dungeonBattleTutorialTarget(4, activeStep: tutorialStep)
        .padding(.horizontal, 16)
    }

    private func platform(width: CGFloat) -> some View {
        let height = width * 0.61
        return Image(DungeonExpansion.platformArtwork(at: floor))
            .resizable()
            .scaledToFit()
            .frame(width: width, height: height)
            // Bring the painted surface up to the sprite's footing, just above the question card.
            .offset(y: height * 0.64 - 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct DungeonBattleAllyStatus<Portrait: View>: View {
    let hp: Int
    let maximum: Int
    var shield = 0
    let combo: Int
    var isSkillReady = false
    var isPulsing = false
    let showsMultiplier: Bool
    let isMotionEnabled: Bool
    let helper: ActiveHelper?
    @ViewBuilder var portrait: () -> Portrait

    var body: some View {
        VStack(spacing: 4) {
            PracticePlayerHUD(hp: hp, maximum: maximum, shield: shield, combo: combo,
                              isSkillReady: isSkillReady, isPulsing: isPulsing,
                              showsMultiplier: showsMultiplier, isMotionEnabled: isMotionEnabled,
                              portrait: portrait)

            if let helper {
                HStack(spacing: 6) {
                    Image(otomo: helper.avatarName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                    Text("\(helper.ownerName)の助っ人と共闘中（攻撃+\(helper.attackBonus)）")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(PracticePalette.iris, in: Capsule())
            }
        }
        .padding(.horizontal, 16)
    }
}

struct DungeonBattleReviewProgress: View {
    let remaining: Int
    let total: Int

    var body: some View {
        HStack(spacing: 12) {
            Text("残り\(remaining)問")
                .monospacedDigit()
                .fixedSize()
            ProgressView(value: Double(max(0, min(remaining, total))), total: Double(max(1, total)))
                .tint(PracticePalette.sky)
                .accessibilityHidden(true)
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)
        .padding(12)
        .background(PracticePalette.night.opacity(0.82), in: Capsule())
        .padding(.horizontal, 16)
    }
}

#if DEBUG
struct DungeonBattleExercise_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            exercise(floor: 2, selectedAnswerIndex: nil)
                .previewDisplayName("ダンジョン・解答前")
            exercise(floor: 152, selectedAnswerIndex: 0)
                .previewDisplayName("ダンジョン・解答後")
        }
    }

    private static func exercise(floor: Int, selectedAnswerIndex: Int?) -> some View {
        let question = QuizQuestion(
            question: "情報セキュリティの3要素のうち、許可された利用者だけが情報にアクセスできる性質はどれか。",
            choices: ["機密性", "完全性", "可用性", "真正性"],
            correctAnswerIndex: 0,
            explanation: "許可された利用者だけが情報にアクセスできる性質を機密性という。"
        )
        let imageName = DungeonExpansion.artworkName(for: floor == 2 ? "モンスター1" : "モンスター\(1_000 + floor)")
        return ZStack {
            QuizBackgroundView(imageName: DungeonExpansion.background(at: floor), isMotionEnabled: false)
            DungeonBattleExercise(
                floor: floor, question: question, level: .itBasic, questionIndex: 0,
                selectedAnswerIndex: selectedAnswerIndex, remainingSeconds: 20, tutorialStep: 0,
                isInputEnabled: selectedAnswerIndex == nil, isMotionEnabled: false, impact: nil, combo: 3,
                onAnswer: { _ in }, onDetailPresentationChanged: { _ in },
                onMenu: {}, onBookmarkPremiumRequested: {}
            ) {
                PracticeEnemyHUD(name: "モンスター", level: 5, hp: 60, maximum: 100, isMotionEnabled: false)
            } artwork: { size in
                PracticeGroundedMonsterStage(imageName: imageName, size: size, showsShadow: true,
                                            measuresFooting: true) {
                    Image(imageName).resizable().scaledToFit().frame(width: size, height: size)
                }
            } playerStatus: {
                DungeonBattleAllyStatus(hp: 75, maximum: 100, combo: 3, showsMultiplier: true,
                                        isMotionEnabled: false, helper: nil) {
                    Image(otomo: "defaultIcon").resizable().scaledToFit().padding(3)
                }
            }
        }
    }
}
#endif
