//
//  QuizView.swift main
//  it
//
//  Created by hashimo ryoya on 2023/09/16.
//

import SwiftUI
import AVFoundation
import Firebase

struct IncorrectAnswer {
    var userId: String
    var quizQuestion: String
    var choices: [String]
    var correctAnswerIndex: Int
    var explanation: String
    var sourceQuizLevel: String? = nil
}

struct ViewPositionKey0: PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

struct ViewPositionKey1: PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

struct ViewPositionKey2: PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

struct ViewPositionKey3: PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

    struct TimerArc: Shape {
        var startAngle: Angle
        var endAngle: Angle
        
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            return path
        }
    }

struct QuizView: View {
    let quizzes: [QuizQuestion]
    let quizLevel: QuizLevel
    // `let` + 既定値だとメンバーワイズ初期化子から除外され、呼び出し側で指定できない
    var isInfiniteMode: Bool = false
    var isFreeReviewPreview: Bool = false
    var requiresPremiumReview: Bool = false
    var isInitialDiagnostic: Bool = false
    var isLearningTour: Bool = false
    @ObservedObject private var learningTour = InitialLearningTour.shared
    // 操作案内は通常の演習画面を使い、案内中の時間制限と自動進行だけを止める。
    private var isUntimedLearningSession: Bool { isInitialDiagnostic || isLearningTour }
    /// 回答（正解・不正解・わからない・時間切れ）ごとに呼ぶ。今日の復習の進捗記録に使う。
    var onAnswered: ((QuizQuestion) -> Void)? = nil
    var learningContext: LearningEntryContext? = nil
    /// Set by the recovery home: the result screen shows the review outcome and the next step.
    var reviewResultContext: ReviewResultContext? = nil
    @State private var finalStageReviewKeys: Set<String> = []
    @State private var selectedAnswerIndex: Int? = nil
    @State private var reviewSessionUserID: String?
    @State private var reviewAccessMessage: String?
    @State private var currentQuizIndex: Int = 0
    @State private var answerID: UUID?
    @State private var showCompletionMessage: Bool = false
    @State private var showSubFlag: Bool = false
    @State private var remainingSeconds: Int = 30
    @State private var isQuestionDetailPresented = false
    @State private var timer: Timer? = nil
    @State private var navigateToQuizResultView: Bool = false
    @ObservedObject var authManager : AuthManager
    @ObservedObject var audioManager : AudioManager
    @State private var showModal: Bool = false
    @State private var showTutorial: Bool = false
    @State private var quizResults: [QuizResult] = []
    @State private var otomoNameAtStart: String?
    @State private var otomoBattle: OtomoBattle?
    @State private var otomoSkillActivation: OtomoSkillActivation?
    @State private var earnedOtomoAward: OtomoExperienceAward?
    @State private var answerCount: Int = 0
    @State private var correctAnswerCount: Int = 0
    @State private var hasPersistedQuizStats = false
    @State private var quizSessionID = UUID().uuidString
    @State private var hasLoggedLearningSetStart = false
    @State private var hasInitializedQuiz = false
    @State private var isQuizReady = false
    @State private var isQuizVisible = false
    @State private var hasHandledCompletion = false
    @State private var hasLoggedInitialDiagnosticStart = false
    @State private var playerHP: Int = 1000
    @State private var playerMaxHP: Int = 1000
    @State private var monsterHP: Int = 3000
    @State private var monsterUnderHP: Int = 30
    @State private var monsterAttack: Int = 30
    @State private var monsterDifficulty: MonsterDifficulty?
    @State private var monsterLevel: Int?
    @State private var monsterLungeID: UUID?
    @State var showAlert: Bool = false
    @State private var userName: String = ""
    @State private var avator: [[String: Any]] = []
    @State private var monsterBackground: String = ""
    @State private var userMoney: Int = 0
    @State private var userHp: Int = 100
    @State private var userMaxHp: Int = 100
    @State private var userFlag: Int = 0
    @EnvironmentObject var appState: AppState
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @Environment(\.scenePhase) private var scenePhase
    @State private var avatarHp: Int = 100
    @State private var userAttack: Int = 30
    @State private var tutorialNum: Int = 0
    @State private var monsterType: Int = 0
    @State private var playerExperience: Int = 0
    @State private var playerMoney: Int = 0
    @State private var shakeEffect: Bool = false
    @State private var showAttackImage: Bool = false
    @State private var attackImpact: QuizAttackImpact?
    @State var showExplanationModal: Bool = false
    @State private var showMonsterDownImage: Bool = false
    @State private var showIncorrectBackground: Bool = false
    @State private var hasAnswered: Bool = false
    @State private var reviewUnansweredReason: ReviewUnansweredReason?
    @Binding var isPresenting: Bool
    @State var showHomeModal: Bool = false
    @State private var showsBookmarkPremium = false
    @State private var showsPracticeHelp = false
    @State private var isSoundOn: Bool = true
    @State private var showTutorial1 = true
    @State private var showTutorial2 = false
    @State private var showTutorial3 = false
    @State private var showTutorial4 = false
    @State private var buttonRect: CGRect = .zero
    @State private var buttonRect1: CGRect = .zero
    @State private var buttonRect2: CGRect = .zero
    @State private var buttonRect3: CGRect = .zero
    @State private var tutorialPulse: Bool = false
    @State private var bubbleHeight: CGFloat = 0.0
    @State private var startTime = Date()
    @State private var endTime: Date?
    @State private var elapsedTime: TimeInterval?
    @State private var navigateToQuizResult = false
    @ObservedObject var interstitial: Interstitial
    @State private var rewardFlag: Int = 0
    @State private var comboCount: Int = 0
    @State private var comboPulse: Bool = false
    @State private var comboBurstTitle: String = ""
    @State private var comboBurstSubtitle: String = ""
    @State private var comboBurstColors: [Color] = [Color.blue, Color.cyan]
    @State private var showComboBurst: Bool = false
    /// 「別の問題で」で並べ直した問題。nil の間は呼び出し元の quizzes を使う
    @State private var replacementQuizzes: [QuizQuestion]? = nil
    @State private var sessionDuration: TimeInterval = 0
    private var activeQuizzes: [QuizQuestion] {
        (replacementQuizzes ?? quizzes).filter(\.hasValidAnswer)
    }
    
    
    var currentQuiz: QuizQuestion {
        guard activeQuizzes.indices.contains(currentQuizIndex) else {
            return QuizQuestion(
                question: "問題を読み込めませんでした",
                choices: ["終了する"],
                correctAnswerIndex: 0,
                explanation: "問題データの読み込みに失敗しました。"
            )
        }
        return activeQuizzes[currentQuizIndex]
    }

    private var initialPracticeExplanation: some View {
        InitialPracticeExplanationCard(
            question: currentQuiz,
            selectedAnswerIndex: selectedAnswerIndex,
            isLastQuestion: currentQuizIndex + 1 == activeQuizzes.count,
            isLearningTour: isLearningTour,
            onContinue: continueInitialPracticeAfterExplanation
        )
    }

    @ViewBuilder
    var body: some View {
        if activeQuizzes.isEmpty {
            emptyQuizContent
        } else {
            quizContent
        }
    }

    private var emptyQuizContent: some View {
        VStack(spacing: 24) {
            Text("問題がありません")
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(Color("fontGray"))
            Button(action: {
                generateHapticFeedback()
                isPresenting = false
            }) {
                Text("戻る")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
                    .background(Color("purple2"))
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .interactiveSwipeBackEnabled(onBack: { isPresenting = false })
    }

    private var isReviewQuiz: Bool { quizLevel == .incorrectAnswer || quizLevel.isLocalIncorrectReview }

    private var isDailyLearning: Bool { learningContext?.isDailyPlan == true }

    private var appliesOtomoSkills: Bool {
        !isInfiniteMode && !isDailyLearning && !isUntimedLearningSession && !isReviewQuiz
    }

    private var canUseOtomoAttack: Bool {
        isBattleFeedbackEnabled && isPresenting && scenePhase == .active && !showAlert
            && authManager.currentUserId == reviewSessionUserID && !hasAnswered
            && playerHP > 0 && monsterHP > 0 && remainingSeconds > 0
    }

    private var displayedMonsterImageName: String {
        isReviewQuiz ? "ReviewWhiteBeardMonster" : "\(quizLevel.battleAssetLevel)Monster\(monsterType)"
    }

    private var displayedMonsterName: String {
        PracticeMonsterNames.name(for: displayedMonsterImageName)
    }

    private var isMonsterMotionEnabled: Bool {
        isBattleFeedbackEnabled && monsterHP > 0
    }

    private var usesPassportBattleGround: Bool {
        switch quizLevel {
        case .itBasic, .itStrategy, .itTechnology, .itManagement: return true
        default: return false
        }
    }

    private var practiceGroundPosition: CGFloat? {
        // Authored standing point; background framing follows the stage left above the choices.
        switch quizLevel {
        case .itBasic, .itStrategy, .itTechnology, .itManagement:
            return 0.44
        case .infoBasic, .infoStrategy, .infoTechnology,
             .appliedBasic, .appliedStrategy, .appliedTechnology, .appliedManagement:
            return 0.42
        case .infoManagement, .computerSystem, .netwarkTusin, .sekkei:
            return 0.46
        case .softHard, .ESsecurity, .kaihatu, .unyouhoshu:
            return 0.44
        case .kikaku, .sgThreats, .sgManagement, .scManagement, .dbDesign:
            return 0.46
        case .sgBasic, .sgPractice, .scRelated, .nwBasic, .nwOperations, .dbSQL, .dbOperations:
            return 0.44
        case .scTechnology, .nwDesign, .nwSecurity, .dbBasic:
            return 0.48
        case .scAttacks:
            return 0.50
        default:
            return nil
        }
    }

    private var showsPracticeTutorial: Bool {
        showTutorial && (4...7).contains(tutorialNum)
    }

    private var isBattleFeedbackEnabled: Bool {
        isQuizVisible && isQuizReady && isPresenting && scenePhase == .active
            && authManager.currentUserId == reviewSessionUserID
            && !showCompletionMessage && !navigateToQuizResultView && !showExplanationModal && !showHomeModal
            && !showSubFlag && !showModal && !showAlert && !showsBookmarkPremium && !showsPracticeHelp
            && !showsPracticeTutorial && reviewAccessMessage == nil && reviewUnansweredReason == nil
            && (!isLearningTour || learningTour.step == .question)
    }

    private var canInteractWithQuestion: Bool {
        isBattleFeedbackEnabled && !hasAnswered && !showMonsterDownImage
            && activeQuizzes.indices.contains(currentQuizIndex) && currentQuiz.hasValidAnswer
    }

    private var canRunQuestionTimer: Bool {
        canInteractWithQuestion && !isInfiniteMode && !isUntimedLearningSession && !isQuestionDetailPresented
    }

    private func canSelectAnswer(_ index: Int) -> Bool {
        canInteractWithQuestion && currentQuiz.choices.indices.contains(index)
    }

    private var practiceBattleContent: some View {
        GeometryReader { geometry in
            let layout = QuizBattleLayoutMetrics(availableHeight: geometry.size.height, isPad: isIPad())
            let topInset = geometry.safeAreaInsets.top
            let bottomInset = geometry.safeAreaInsets.bottom
            let groundedStageHeight = usesPassportBattleGround
                ? layout.passportStageHeight(topInset: topInset, bottomInset: bottomInset)
                : practiceGroundPosition.map {
                    layout.stageHeight(groundPosition: $0, topInset: topInset, bottomInset: bottomInset)
                }
            let isGrounded = groundedStageHeight != nil
            let motionStyle = QuizMonsterMotionStyle.learningStyle(for: displayedMonsterImageName)
            QuizBattleScrollView(questionIndex: currentQuizIndex) {
                PracticeBattleLayout(metrics: layout, groundedStageHeight: groundedStageHeight,
                                     minimumStageHeight: 44, showsQuestionBar: true) {
                    practiceBattleHeader
                    PracticeBattleStage(isGrounded: isGrounded, reportsGroundPosition: isGrounded) { size in
                        if isGrounded {
                            PracticeGroundedMonsterStage(imageName: displayedMonsterImageName,
                                                         size: size, showsShadow: monsterHP > 0,
                                                         measuresFooting: !usesPassportBattleGround,
                                                         isAirborne: motionStyle == .floating) {
                                practiceMonster(size: size)
                            }
                        } else {
                            practiceMonster(size: size)
                        }
                    }
                    .overlay { practiceHitFeedback }
                    practiceQuestionCard
                    if isDailyLearning {
                        HStack {
                            ProgressView(value: Double(currentQuizIndex + 1), total: Double(max(1, activeQuizzes.count)))
                                .tint(PracticePalette.sky)
                                .padding(.horizontal, 16)
                                .frame(height: 44)
                                .background(.white, in: Capsule())
                                .accessibilityLabel("演習の進み具合")
                            PracticeComboMeter(count: comboCount, isPulsing: comboPulse, showsMultiplier: false,
                                               isMotionEnabled: isBattleFeedbackEnabled)
                        }
                        .padding(.horizontal, 16)
                    } else {
                        practiceAllyVitals
                            .zIndex(1)
                    }
                    practiceAnswers(compact: geometry.size.height < 700)
                }
            }
            .onPreferenceChange(ViewPositionKey0.self) { buttonRect = $0.first ?? .zero }
            .onPreferenceChange(ViewPositionKey1.self) { buttonRect1 = $0.first ?? .zero }
            .onPreferenceChange(ViewPositionKey2.self) { buttonRect2 = $0.first ?? .zero }
            .onPreferenceChange(ViewPositionKey3.self) { buttonRect3 = $0.first ?? .zero }
        }
        .background(showIncorrectBackground ? Color.red.opacity(0.1) : .clear)
        .environment(\.practiceAreaTheme, .resolve(monsterBackground))
        .modifier(PracticeBattleBackground(imageName: monsterBackground,
                                          sourceGroundPosition: practiceGroundPosition,
                                          isMotionEnabled: isBattleFeedbackEnabled))
    }

    private var practiceBattleHeader: some View {
        HStack(spacing: 8) {
            PracticeMenuButton(action: openPracticeMenu)
            if isDailyLearning {
                Spacer()
            } else {
                PracticeEnemyHUD(name: displayedMonsterName, level: monsterLevel,
                                 hp: monsterHP, maximum: monsterUnderHP, isMotionEnabled: isBattleFeedbackEnabled)
                    .background(GeometryReader { geometry in
                        Color.clear.preference(key: ViewPositionKey2.self, value: [geometry.frame(in: .global)])
                    })
            }
        }
        .padding(.horizontal, 12)
    }

    private var practiceHitFeedback: some View {
        PracticeHitFeedback(
            impact: attackImpact, combo: comboCount,
            isEnabled: isBattleFeedbackEnabled && !isQuestionDetailPresented
                && selectedAnswerIndex == currentQuiz.correctAnswerIndex,
            timeoutMessage: showComboBurst && selectedAnswerIndex == nil && !isUntimedLearningSession
                ? comboBurstSubtitle : nil
        )
    }

    private func practiceMonster(size: CGFloat) -> some View {
        let motionStyle = QuizMonsterMotionStyle.learningStyle(for: displayedMonsterImageName)
        return QuizMonsterImpactView(
            imageName: displayedMonsterImageName,
            width: size,
            impact: attackImpact,
            isIdleEnabled: isMonsterMotionEnabled && !hasAnswered,
            motionStyle: motionStyle,
            allowsHopping: motionStyle != .floating || practiceGroundPosition == nil,
            lungeID: monsterLungeID,
            isMotionEnabled: isBattleFeedbackEnabled,
            usesPoseArtwork: true,
            showsImpactArtwork: (otomoSkillActivation?.followup ?? 0) == 0,
            isDefeated: showMonsterDownImage && monsterHP <= 0
        )
        .overlay {
            OtomoSkillOverlay(activation: otomoSkillActivation, placement: .enemy,
                              delay: attackImpact?.hitDelay ?? 0, isEnabled: isBattleFeedbackEnabled)
        }
    }

    private var practiceQuestionCard: some View {
        PracticeBattleQuestion(
            question: currentQuiz, level: quizLevel, selectedIndex: selectedAnswerIndex,
            remainingSeconds: isInfiniteMode || isUntimedLearningSession ? nil : remainingSeconds,
            showsBookmark: !isLearningTour,
            allowsTermIntroduction: isBattleFeedbackEnabled && !isUntimedLearningSession
                && !learningTour.needsPresentation,
            onBookmarkPremiumRequested: presentBookmarkPremium,
            onDetailPresentationChanged: { isQuestionDetailPresented = $0 }
        )
        .background(GeometryReader { geometry in
            Color.clear.preference(key: ViewPositionKey0.self, value: [geometry.frame(in: .global)])
        })
        .padding(.horizontal, 16)
    }

    private var practiceAllyVitals: some View {
        PracticePlayerHUD(hp: playerHP, maximum: userMaxHp, shield: otomoBattle?.shield ?? 0,
                          combo: comboCount, isSkillReady: otomoBattle?.canUseChargedAttack == true,
                          isPulsing: comboPulse, showsMultiplier: appliesOtomoSkills,
                          isMotionEnabled: isBattleFeedbackEnabled) {
            let name = (avator.first?["name"] as? String) ?? otomoNameAtStart ?? "defaultIcon"
            if let otomoBattle {
                OtomoBattlePortrait(name: name, battle: otomoBattle, allowsActivation: canUseOtomoAttack,
                                    onActivate: activateOtomoAttack,
                                    isMotionEnabled: isBattleFeedbackEnabled)
            } else {
                Image(otomo: name).resizable().scaledToFit().padding(3)
                    .accessibilityLabel("オトモ")
            }
        }
        .padding(.horizontal, 16)
        .overlay {
            OtomoSkillOverlay(activation: otomoSkillActivation, placement: .player,
                              delay: selectedAnswerIndex == currentQuiz.correctAnswerIndex ? attackImpact?.hitDelay ?? 0 : 0,
                              isEnabled: isBattleFeedbackEnabled)
        }
        .overlay {
            if showAttackImage, let selectedAnswerIndex, selectedAnswerIndex != currentQuiz.correctAnswerIndex {
                QuizPlayerDamageEffectView(
                    sequence: answerCount,
                    damage: appliesOtomoSkills ? (otomoBattle?.lastIncoming ?? monsterAttack) : nil,
                    isMotionEnabled: isBattleFeedbackEnabled
                )
                .offset(y: 15)
                .allowsHitTesting(false)
            }
        }
    }

    private func practiceAnswers(compact: Bool) -> some View {
        PracticeAnswers(
            question: currentQuiz,
            selectedIndex: selectedAnswerIndex,
            compact: compact,
            isMotionEnabled: isBattleFeedbackEnabled && !isQuestionDetailPresented,
            onAnswer: answerSelectionAction
        )
        .id(currentQuizIndex)
        .disabled(!canInteractWithQuestion)
        .onAppear { showTutorial = true }
        .background(GeometryReader { geometry in
            Color.clear.preference(key: ViewPositionKey1.self, value: [geometry.frame(in: .global)])
        })
        .learningTourTarget(.answers)
    }

    private func openPracticeMenu() {
        generateHapticFeedback()
        pauseTimer()
        showHomeModal = true
        audioManager.playSound()
    }

    private func presentBookmarkPremium() {
        pauseTimer()
        showsBookmarkPremium = true
    }

    private var quizContent: some View {
        NavigationStack {
            // 結果を演習の終了状態として表示し、画面の再表示で遷移をやり直さない。
            if navigateToQuizResultView {
                QuizResultView(
                    results: quizResults, authManager: authManager,
                    isPresenting: $isPresenting, navigateToQuizResultView: $navigateToQuizResultView,
                    playerExperience: playerExperience, playerMoney: playerMoney,
                    elapsedTime: 0, quizBossLevel: .none, quizLevel: quizLevel,
                    interstitial: interstitial, isFreeReviewPreview: isFreeReviewPreview,
                    isInitialDiagnostic: isInitialDiagnostic, learningContext: learningContext,
                    reviewResultContext: reviewResultContext, sessionDuration: sessionDuration,
                    retryQuestions: incorrectQuestions, onStartNewSet: canStartNewSet ? startNewQuestionSet : nil,
                    otomoAward: earnedOtomoAward, quizSessionID: quizSessionID
                )
            } else {
                questionContent
            }
        }
        .navigationBarBackButtonHidden(true)
        .questScreen(navigateToQuizResultView ? .results : (isInitialDiagnostic ? .diagnostic : (isReviewQuiz ? .review : .practice)))
        .onChange(of: showCompletionMessage) { newValue in
            guard newValue, !hasHandledCompletion else { return }
            hasHandledCompletion = true
            sessionDuration = Date().timeIntervalSince(startTime)
            persistQuizStatsIfPossible()
            if let userID = reviewSessionUserID ?? authManager.currentUserId {
                let award = QuizResult.otomoAward(name: otomoNameAtStart, results: quizResults)
                if authManager.enqueueQuizReward(
                    sessionID: quizSessionID, userID: userID,
                    experience: playerHP <= 0 ? 5 : playerExperience * authManager.rewardFlag,
                    coins: playerHP <= 0 ? 5 : playerMoney * authManager.rewardFlag,
                    otomoAward: award
                ) {
                    earnedOtomoAward = award
                }
            }
            guard !isLearningTour, !navigateToQuizResultView else { return }
            let completedSessionId = quizSessionID
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                guard showCompletionMessage, isPresenting, !navigateToQuizResultView,
                      quizSessionID == completedSessionId else { return }
                showModal = false
                navigateToQuizResultView = true
            }
        }
    }

    private var questionContent: some View {
            ZStack{
                if isReviewQuiz || isInitialDiagnostic {
                    ReviewGardenBackground(isMotionEnabled: isBattleFeedbackEnabled)
                }
                if isInitialDiagnostic {
                    InitialPracticeQuestionView(
                        question: currentQuiz, questionIndex: currentQuizIndex,
                        questionCount: activeQuizzes.count, selectedAnswerIndex: selectedAnswerIndex,
                        hasAnswered: hasAnswered,
                        answersDisabled: !canInteractWithQuestion,
                        preservesDisabledAnswerAppearance: isLearningTour && learningTour.step == .questionIntroduction,
                        canSelectAnswer: canSelectAnswer,
                        onAnswer: answerSelectionAction,
                        onUnknown: skipInitialPracticeQuestion,
                        onExit: {
                            pauseTimer()
                            if isLearningTour { learningTour.requestFinish() }
                            isPresenting = false
                        }
                    )
                } else if isReviewQuiz {
                    ReviewExerciseContent(
                        question: currentQuiz,
                        questionIndex: currentQuizIndex,
                        questionCount: activeQuizzes.count,
                        selectedAnswerIndex: selectedAnswerIndex,
                        hasAnswered: hasAnswered,
                        answersDisabled: !canInteractWithQuestion,
                        showsTimer: !isInfiniteMode,
                        remainingSeconds: $remainingSeconds,
                        isFinalStage: isFinalStageReview,
                        attackImpact: attackImpact,
                        comboCount: comboCount, comboPulse: comboPulse,
                        showsMonsterDown: showMonsterDownImage && monsterHP <= 0,
                        monsterName: displayedMonsterName,
                        onBookmarkPremiumRequested: presentBookmarkPremium,
                        onSettings: openPracticeMenu,
                        canSelectAnswer: canSelectAnswer,
                        onAnswer: { answerSelectionAction(index: $0) },
                        onUnknown: {
                            generateHapticFeedback()
                            recordUnansweredReview(.unknown)
                        }
                    )
                } else {
                    practiceBattleContent
                        .accessibilityHidden(showExplanationModal || showHomeModal)
                }
                if showExplanationModal {
                    ZStack {
                        Color.black.opacity(0.7).edgesIgnoringSafeArea(.all)
                        if isUntimedLearningSession {
                            initialPracticeExplanation
                        } else if let selectedIndex = selectedAnswerIndex, currentQuiz.choices.indices.contains(selectedIndex) {
                            ModalExplanationView(
                                isPresented: $showExplanationModal,
                                selectedAnswerIndex: $selectedAnswerIndex, showAlert: $showAlert, audioManager: audioManager , question: currentQuiz.question, userAnswer: currentQuiz.choices[selectedIndex],
                                correctAnswer: currentQuiz.choices.indices.contains(currentQuiz.correctAnswerIndex) ? currentQuiz.choices[currentQuiz.correctAnswerIndex] : "",
                                explanation: currentQuiz.explanation, currentQuizIndex: .constant(currentQuizIndex),
                                userFlag: $userFlag, pauseTimer: pauseTimer, startTimer: resumeTimer,
                                reviewQuestionCount: isReviewQuiz ? activeQuizzes.count : nil,
                                onContinue: continueAfterExplanation, onHideExplanation: hideExplanation,
                                bookmarkQuestion: currentQuiz,
                                isCorrect: selectedIndex == currentQuiz.correctAnswerIndex,
                                usesPracticeStyle: !isReviewQuiz, practiceCombo: comboCount
                            )
                        }else{
                            ModalReturnView(
                                isPresented: $showExplanationModal, pauseTimer: pauseTimer, startTimer: resumeTimer)
                        }
                    }
                }
                if let reason = reviewUnansweredReason {
                    Color.black.opacity(0.7).ignoresSafeArea()
                    ReviewUnansweredExplanationView(
                        reason: reason,
                        question: currentQuiz,
                        questionIndex: currentQuizIndex,
                        questionCount: activeQuizzes.count,
                        isLastQuestion: !isInfiniteMode && currentQuizIndex + 1 == activeQuizzes.count,
                        onContinue: continueAfterUnansweredReview
                    )
                }
                if showHomeModal {
                    ModalView(
                        isSoundOn: $isSoundOn, isPresented: $showHomeModal, isPresenting: $isPresenting,
                        audioManager: audioManager, showHomeModal: $showHomeModal, tutorialNum: $tutorialNum,
                        pauseTimer: pauseTimer, resumeTimer: resumeTimer, userFlag: $userFlag,
                        onHelp: isDailyLearning || isReviewQuiz ? { showsPracticeHelp = true } : nil,
                        usesPracticeMenuStyle: true
                    )
                    .accessibilityAddTraits(.isModal)
                }
                if showSubFlag {
                    ZStack {
                        Color.black.opacity(0.7)
                            .edgesIgnoringSafeArea(.all)
                        SubModalView(isSoundOn: $isSoundOn, isPresented: $showSubFlag, isPresenting: $isPresenting, audioManager: audioManager, showHomeModal: $showHomeModal,pauseTimer:pauseTimer,resumeTimer: resumeTimer, userFlag: $userFlag)
                    }
                }
// MARK: - Quiz Tutorial Overlays
                if tutorialNum == 4 && showTutorial == true {
                    quizTutorialOverlay(
                        spotlightRect: buttonRect,
                        cornerRadius: 16,
                        stepNumber: 4,
                        icon: "doc.text.fill",
                        title: "問題が出題されます",
                        description: "ここに問題文が表示されます",
                        accentColors: [Color(hex: "667eea"), Color(hex: "764ba2")],
                        messagePlacement: .below
                    )
                }
                if tutorialNum == 5 && showTutorial == true {
                    quizTutorialOverlay(
                        spotlightRect: buttonRect1,
                        cornerRadius: 20,
                        stepNumber: 5,
                        icon: "hand.tap.fill",
                        title: "選択肢をタップ",
                        description: "正解と思うものを選んでください",
                        accentColors: [Color(hex: "11998e"), Color(hex: "38ef7d")],
                        messagePlacement: .above
                    )
                }
                if tutorialNum == 6 && showTutorial == true {
                    quizTutorialOverlay(
                        spotlightRect: buttonRect2,
                        cornerRadius: 16,
                        stepNumber: 6,
                        icon: "heart.fill",
                        title: "バトルのルール",
                        description: "正解で敵にダメージ、不正解で自分がダメージ\nHPが0になるとゲームオーバーです",
                        accentColors: [Color(hex: "fa709a"), Color(hex: "fee140")],
                        messagePlacement: .below
                    )
                }
                if tutorialNum == 7 && showTutorial == true {
                    quizTutorialOverlay(
                        spotlightRect: buttonRect3,
                        cornerRadius: 30,
                        stepNumber: 7,
                        icon: "timer",
                        title: "制限時間に注意",
                        description: "時間切れになると自分がダメージを受けます",
                        accentColors: [Color(hex: "f093fb"), Color(hex: "f5576c")],
                        messagePlacement: .below
                    )
                }
                if isReviewQuiz {
                    MonsterComboBurstView(
                        title: comboBurstTitle,
                        subtitle: comboBurstSubtitle,
                        colors: comboBurstColors,
                        isVisible: showComboBurst && !isUntimedLearningSession && attackImpact?.isFinisher != true
                    )
                    .offset(y: -100)
                    .allowsHitTesting(false)
                    .accessibilityHidden(!showComboBurst || isUntimedLearningSession || attackImpact?.isFinisher == true)
                }


            }
            .sheet(isPresented: $showModal) {
                ExperienceModalView(showModal: $showModal, addedExperience: 10, addedMoney: 10, authManager: authManager)
            }
            .sheet(isPresented: $showsBookmarkPremium) {
                PreView(audioManager: audioManager, source: .questionBookmarks)
                    .environmentObject(appState)
            }
            .quizFinisherPresentation(impact: attackImpact,
                                      avatarName: (avator.first?["name"] as? String) ?? "defaultIcon",
                                      isEnabled: isBattleFeedbackEnabled)
            .fontWeight(.bold)
            .onTapGesture {
                guard showsPracticeTutorial, let userID = reviewSessionUserID,
                      authManager.currentUserId == userID else { return }
                tutorialNum = tutorialNum == 7 ? 0 : tutorialNum + 1
                authManager.updateTutorialNum(userId: userID, tutorialNum: tutorialNum) { _ in }
            }
            .learningTourOverlay(step: .questionIntroduction, target: .answers,
                onSkip: { learningTour.requestFinish(); isPresenting = false },
                onContinue: { learningTour.advance(from: .questionIntroduction) })
            .learningTourOverlay(step: .completion,
                onSkip: { learningTour.requestFinish(); isPresenting = false },
                onContinue: { learningTour.requestFinish(exit: .continueLearning); isPresenting = false },
                onHome: { learningTour.requestFinish(); isPresenting = false })
            .overlay(alignment: .topTrailing) {
                if isLearningTour && (learningTour.step == .question || learningTour.step == .explanation) {
                    Button("スキップ") { learningTour.requestFinish(); isPresenting = false }
                        .font(.subheadline.weight(.semibold))
                        .padding(12).background(.white, in: Capsule())
                        .padding(.trailing, 16)
                        .accessibilityIdentifier("learningTour.skip")
                }
            }
            .quizResultRewardPreloading(isEnabled:
                playerMoney > 0 && !isUntimedLearningSession && !navigateToQuizResultView
                    && connectivity.isConnected && appState.shouldShowAds
            )
            .onAppear {
                isQuizVisible = true
                guard !showCompletionMessage else { return }
                LaunchDiagnostics.advance(.quiz)
                if hasInitializedQuiz {
                    if isQuizReady && !hasAnswered && !showExplanationModal && !showsBookmarkPremium &&
                        !showHomeModal && !showSubFlag && tutorialNum == 0 {
                        resumeTimer()
                    }
                    return
                }
                hasInitializedQuiz = true
                if reviewSessionUserID == nil { reviewSessionUserID = authManager.currentUserId }
                if quizLevel == .incorrectAnswer, let userID = authManager.currentUserId {
                    finalStageReviewKeys = Set(LocalReviewScheduleStore.records(userID: userID)
                        .filter { $0.progress.masteredAt == nil && $0.progress.stage >= 2 }
                        .map { ReviewAccessPolicy.key($0.question) })
                }
                if isInitialDiagnostic && !hasLoggedInitialDiagnosticStart {
                    GrowthAnalytics.logInitialDiagnosticStart()
                    hasLoggedInitialDiagnosticStart = true
                }
                if appState.isSubscribed && quizLevel.isLocalIncorrectReview {
                    PremiumAnalytics.logPremiumFirstUseIfNeeded(feature: "review")
                }
                if !hasLoggedLearningSetStart {
                    InterstitialOpportunityCoordinator.shared.logLearningSetStart(
                        surface: "normal_quiz",
                        quizLevel: quizLevel,
                        learningContext: learningContext
                    )
                    hasLoggedLearningSetStart = true
                }
                if !isUntimedLearningSession && learningContext?.interstitialExclusionReason == nil && connectivity.isConnected && appState.shouldShowAds {
                    interstitial.preloadIfNeeded()
                }
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                    tutorialPulse = true
                }
                prepareQuizPlayer()
            }
            .onDisappear {
                isQuizVisible = false
                monsterLungeID = nil
                if quizLevel.localReviewCategory == .itPassport,
                   WeaknessCourseStore.shared.userID == authManager.currentUserId {
                    WeaknessCourseStore.shared.sync()
                }
                attackImpact = nil
                // 画面を離れるときは必ずタイマーを止める
                timer?.invalidate()
                timer = nil

                // 経過時間の記録だけを行う（遷移はここでは行わない）
                if playerExperience != 5 && playerMoney != 5 {
                    self.endTime = Date()
                    self.elapsedTime = self.endTime?.timeIntervalSince(self.startTime)
                    // self.navigateToQuizResult = true  // ← ここは削除
                }
            }
            .onChange(of: canRunQuestionTimer) { canRun in
                if canRun { resumeTimer() } else { pauseTimer() }
            }
            .onChange(of: authManager.currentUserId) { uid in
                if hasInitializedQuiz && uid != reviewSessionUserID && !isUntimedLearningSession {
                    isPresenting = false
                }
            }
            .alert("解説を非表示にしました", isPresented: $showAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("演習中のメニューから、いつでも解説を表示できます。")
            }
            .alert("復習のご案内", isPresented: Binding(
                get: { reviewAccessMessage != nil }, set: { if !$0 { reviewAccessMessage = nil } }
            )) {
                Button("戻る") { isPresenting = false }
            } message: {
                Text(reviewAccessMessage ?? "")
            }
            .alert("問題演習のヘルプ", isPresented: $showsPracticeHelp) {
                Button("クイズに戻る", role: .cancel) {}
            } message: {
                Text(isReviewQuiz
                     ? "選択肢をタップして回答します。「わからない」を選ぶと解説を確認できます。"
                     : "選択肢をタップして回答します。問題文の上に残り時間が表示されます。")
            }
            .onChange(of: monsterType) { newMonsterType in
                configureMonster(for: newMonsterType)
            }
            .navigationBarBackButtonHidden(true)
    }
}

struct QuizView_Previews: PreviewProvider {
    static var previews: some View {
        QuizITBasicList(isPresenting: .constant(false))
            .environmentObject(AppState())
            .environmentObject(ConnectivityMonitor.shared)
//        QuizIncorrectAnswerListView(isPresenting: .constant(false))
    }
}

extension QuizView {
    private func prepareQuizPlayer() {
        monsterType = 1
        startTime = Date()
        let userID = authManager.currentUserId
        otomoNameAtStart = authManager.cachedOwnedAvatars?.first { $0.usedFlag == 1 }?.name

        // 初回体験とオフライン演習は、端末内のプロフィールですぐに開始する。
        if isUntimedLearningSession || !connectivity.isConnected || userID == nil {
            prepareLocalQuizPlayer()
            return
        }

        let sessionID = quizSessionID
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            guard isPresenting, quizSessionID == sessionID, authManager.currentUserId == userID,
                  !isQuizReady else { return }
            prepareLocalQuizPlayer()
        }
        authManager.fetchUserInfo { [self] (name, avatar, money, hp, attack, tutorialNum) in
            guard isPresenting, quizSessionID == sessionID, authManager.currentUserId == userID,
                  !isQuizReady else { return }
            guard let hp, let attack else {
                prepareLocalQuizPlayer()
                return
            }
            userName = name ?? ""
            avator = avatar ?? []
            if let name = avatar?.first?["name"] as? String { otomoNameAtStart = name }
            userMoney = money ?? 0
            userHp = hp
            userAttack = attack
            let step = tutorialNum ?? 0
            self.tutorialNum = !isReviewQuiz && (4...7).contains(step) ? step : 0
            let growth = OtomoProgress(avatar: avator.first)
            userAttack += growth.stat(avator.first?["attack"] as? Int ?? 0)
            userMaxHp = userHp + growth.stat(avator.first?["health"] as? Int ?? 0)
            playerHP = userMaxHp
            monsterDifficulty = appliesOtomoSkills ? MonsterDifficulty(
                userLevel: max(1, (userHp - 100) / 10 + 1), companionLevel: growth.level,
                companionAttack: avator.first?["attack"] as? Int ?? 0,
                companionHP: avator.first?["health"] as? Int ?? 0) : nil
            configureMonster(for: monsterType)
            resetOtomoBattle()
            isQuizReady = true
            startTimer()
            if step == 2, let userID {
                authManager.updateTutorialNum(userId: userID, tutorialNum: 0) { _ in }
            }
        }
        authManager.fetchUserRewardFlag()
        userFlag = authManager.userFlag
        authManager.fetchUserFlag()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard isPresenting, quizSessionID == sessionID, authManager.currentUserId == userID else { return }
            if !showAlert && userFlag != 1 { userFlag = authManager.userFlag }
        }
    }

    private func prepareLocalQuizPlayer() {
        if appliesOtomoSkills {
            let level = authManager.currentUserId == nil ? 1 : min(9999, max(1, authManager.level))
            userHp = 100 + (level - 1) * 10
            userAttack = 20 + (level - 1) * 2
        }
        userMaxHp = userHp
        if appliesOtomoSkills, let avatar = authManager.cachedOwnedAvatars?.first(where: { $0.usedFlag == 1 }) {
            userAttack += avatar.effectiveAttack
            userMaxHp += avatar.effectiveHealth
        }
        let companion = authManager.cachedOwnedAvatars?.first { $0.usedFlag == 1 }
        monsterDifficulty = appliesOtomoSkills ? MonsterDifficulty(
            userLevel: max(1, (userHp - 100) / 10 + 1), companionLevel: companion?.otomoProgress.level ?? 1,
            companionAttack: companion?.attack ?? 0, companionHP: companion?.health ?? 0) : nil
        playerHP = userMaxHp
        configureMonster(for: monsterType)
        resetOtomoBattle()
        tutorialNum = 0
        isQuizReady = true
        startTimer()
    }

    func pauseTimer() {
        timer?.invalidate()
        timer = nil
    }

    func resumeTimer() {
        pauseTimer()
        guard canRunQuestionTimer else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            guard canRunQuestionTimer, self.timer === timer else {
                timer.invalidate()
                return
            }
            remainingSeconds = max(0, remainingSeconds - 1)
            guard remainingSeconds == 0 else { return }
            pauseTimer()
            if isReviewQuiz {
                recordUnansweredReview(.timedOut)
                return
            }
            hasAnswered = true
            onAnswered?(currentQuiz)
            answerCount += 1
            quizResults.append(.timedOut(currentQuiz))
            if !isDailyLearning && !isInitialDiagnostic {
                applyTimeoutComboPenalty()
                applyMonsterDamage(timedOut: true)
            }
            moveToNextQuiz()
        }
    }

    func startTimer() {
        guard !showCompletionMessage, !navigateToQuizResultView,
              activeQuizzes.indices.contains(currentQuizIndex) else { return }
        remainingSeconds = currentQuiz.recommendedTimeLimit
        resumeTimer()
    }

    private func continueAfterExplanation() {
        guard showExplanationModal, isPresenting, !showCompletionMessage, !activeQuizzes.isEmpty else { return }
        showExplanationModal = false
        currentQuizIndex = (currentQuizIndex + 1) % activeQuizzes.count
        selectedAnswerIndex = nil
        hasAnswered = false
        showIncorrectBackground = false
        startTimer()
    }

    private func hideExplanation() {
        showAlert = true
        continueAfterExplanation()
    }

    func moveToNextQuiz() {
        guard !showCompletionMessage else { return }
        guard activeQuizzes.indices.contains(currentQuizIndex) else {
            showCompletionMessage = true
            timer?.invalidate()
            navigateToQuizResultView = true
            return
        }

        // 初回は非表示設定・最終問題・戦闘の勝敗によらず、解説を読んでから進む。
        if isUntimedLearningSession {
            pauseTimer()
            if isLearningTour { learningTour.advance(from: .question) }
            showExplanationModal = true
            return
        }

        if isInfiniteMode {
            if userFlag == 0 {
                showExplanationModal = true
            } else {
                currentQuizIndex = (currentQuizIndex + 1) % activeQuizzes.count
                selectedAnswerIndex = nil
                showIncorrectBackground = false
            }
            hasAnswered = false
            return
        }

        if !isDailyLearning && !isReviewQuiz && monsterType == 2 && monsterHP <= 0 {
            showCompletionMessage = true
            timer?.invalidate()
            persistQuizStatsIfPossible()
            navigateToQuizResultView = true
        } else if !isDailyLearning && !isReviewQuiz && playerHP <= 0 {
            showCompletionMessage = true
            timer?.invalidate()
            playerExperience = 5
            playerMoney = 5
            persistQuizStatsIfPossible()
            navigateToQuizResultView = true
        } else if remainingSeconds == 0 {
            if currentQuizIndex + 1 < activeQuizzes.count {
                currentQuizIndex += 1
                selectedAnswerIndex = nil
                showIncorrectBackground = false
                hasAnswered = false
                startTimer()
            } else {
                showCompletionMessage = true
                timer?.invalidate()
                navigateToQuizResultView = true
            }
        } else if currentQuizIndex + 1 < activeQuizzes.count {
            if userFlag == 0 {
                showExplanationModal = true
            } else {
                currentQuizIndex += 1
                selectedAnswerIndex = nil
                showIncorrectBackground = false
                hasAnswered = false
                startTimer()
            }
            hasAnswered = false
        } else {
            showCompletionMessage = true
            timer?.invalidate()
            navigateToQuizResultView = true
        }
    }

    private func continueInitialPracticeAfterExplanation() {
        guard isUntimedLearningSession, showExplanationModal, hasAnswered else { return }
        showExplanationModal = false
        if isLearningTour {
            timer?.invalidate()
            persistQuizStatsIfPossible()
            showCompletionMessage = true
            learningTour.advance(from: .explanation)
            return
        }
        selectedAnswerIndex = nil
        showIncorrectBackground = false
        showAttackImage = false
        attackImpact = nil

        if currentQuizIndex + 1 == activeQuizzes.count {
            timer?.invalidate()
            persistQuizStatsIfPossible()
            showCompletionMessage = true
            navigateToQuizResultView = true
        } else {
            currentQuizIndex += 1
            hasAnswered = false
            startTimer()
        }
    }

    private func skipInitialPracticeQuestion() {
        guard isUntimedLearningSession, canInteractWithQuestion else { return }

        generateHapticFeedback()
        pauseTimer()
        selectedAnswerIndex = nil
        hasAnswered = true
        answerCount += 1
        onAnswered?(currentQuiz)
        recordWeekAnswer(correct: false)

        if let userID = authManager.currentUserId {
            WeaknessCourseStore.shared.recordMistake(
                question: currentQuiz, selectedIndex: nil, userID: userID
            )
            let incorrectAnswer = IncorrectAnswer(
                userId: userID,
                quizQuestion: currentQuiz.question,
                choices: currentQuiz.choices,
                correctAnswerIndex: currentQuiz.correctAnswerIndex,
                explanation: currentQuiz.explanation,
                sourceQuizLevel: quizLevel.description
            )
            let saveResult = LocalIncorrectAnswerStore.save(incorrectAnswer, quizLevel: quizLevel)
            ReviewAnalytics.logMistakeSave(result: saveResult, quizLevel: quizLevel)
            if connectivity.isConnected && appState.isSubscribed {
                saveIncorrectAnswerIfNeeded(incorrectAnswer)
            }
        }
        if connectivity.isConnected {
            authManager.recordAnswer(isCorrect: false)
        }
        quizResults.append(QuizResult(
            question: currentQuiz.question,
            userAnswer: "わからない",
            correctAnswer: currentQuiz.choices[currentQuiz.correctAnswerIndex],
            explanation: currentQuiz.explanation,
            isCorrect: false
        ))
        if isLearningTour { learningTour.advance(from: .question) }
        showExplanationModal = true
    }

    // MARK: - Quiz Tutorial Overlay Builder
    enum TutorialMessagePlacement {
        case above, below
    }

    @ViewBuilder
    private func quizTutorialOverlay(
        spotlightRect: CGRect,
        cornerRadius: CGFloat,
        stepNumber: Int,
        icon: String,
        title: String,
        description: String,
        accentColors: [Color],
        messagePlacement: TutorialMessagePlacement
    ) -> some View {
        TutorialSpotlight(
            spotlight: spotlightRect,
            cornerRadius: cornerRadius,
            step: stepNumber,
            icon: icon,
            title: title,
            message: description,
            accent: accentColors,
            placement: messagePlacement == .below ? .below : .above,
            onSkip: {
                generateHapticFeedback()
                tutorialNum = 0
                authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 0) { _ in }
            }
        )
    }

    func answerSelectionAction(index: Int) {
        guard canSelectAnswer(index), claimReviewAnswer() else { return }

        hasAnswered = true
        LaunchDiagnostics.advance(.answered)
        selectedAnswerIndex = index
        showIncorrectBackground = false
        let id = UUID()
        answerID = id
        otomoSkillActivation = nil
        monsterLungeID = nil
        timer?.invalidate()
        onAnswered?(currentQuiz)

        let isAnswerCorrect = selectedAnswerIndex == currentQuiz.correctAnswerIndex
        recordWeekAnswer(correct: isAnswerCorrect)
        recordLocalReview(correct: isAnswerCorrect)
        if !isInfiniteMode, !isAnswerCorrect,
           quizLevel.localReviewCategory == .itPassport,
           let userID = authManager.currentUserId {
            WeaknessCourseStore.shared.recordMistake(question: currentQuiz, selectedIndex: index, userID: userID)
        }
        if !isInfiniteMode, connectivity.isConnected,
           let userID = reviewSessionUserID, authManager.currentUserId == userID {
            authManager.recordLearningAnswer(isCorrect: isAnswerCorrect, quizLevel: quizLevel, isReview: isReviewQuiz)
        }
        if isAnswerCorrect {
            let feedbackDelay = QuizFinisherChoreography.windUp(strength: QuizComboPresentation.strength(for: comboCount + 1))
            let damage = comboAdjustedDamage()
            audioManager.playCorrectSound()
            DispatchQueue.main.asyncAfter(deadline: .now() + QuizAttackImpact.delay) {
                guard isCurrentAnswer(id) else { return }
                if !isUntimedLearningSession {
                    audioManager.playAttackSound()
                }
                registerSuccessfulCombo()
                correctAnswerCount += 1
                answerCount += 1
                var displayedDamage: Int?
                if appliesOtomoSkills {
                    if var battle = otomoBattle {
                        let outcome = battle.correct(otomoTurn, damage: damage, storesSkillCharge: true)
                        playerHP = outcome.hp
                        monsterHP = outcome.enemyHP
                        otomoBattle = battle
                        otomoSkillActivation = battle.activation
                    } else {
                        monsterHP = max(0, monsterHP - damage)
                    }
                    displayedDamage = damage
                }
                let impact = QuizAttackImpact(
                    damage: displayedDamage,
                    isBoosted: damage > userAttack,
                    sequence: correctAnswerCount,
                    comboCount: comboCount
                )
                attackImpact = impact
                impact.playHaptic()
                GuildManager.shared.attackRaidBossIfPossible(damage: damage)
                if !isInfiniteMode && monsterHP <= 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + impact.hitDelay) {
                        guard isCurrentAnswer(id) else { return }
                        audioManager.playDownSound()
                        showMonsterDownImage = true
                    }
                } else if !isInfiniteMode && !isDailyLearning && !isUntimedLearningSession && playerHP <= 0 {
                    showCompletionMessage = true
                    timer?.invalidate()
                }
            }

            if !isInfiniteMode,
               quizLevel.isLocalIncorrectReview,
               let userId = authManager.currentUserId {
                LocalIncorrectAnswerStore.remove(
                    userId: userId,
                    category: quizLevel.localReviewCategory,
                    matching: currentQuiz
                )
            }

            if !isInfiniteMode,
               connectivity.isConnected,
               let userId = authManager.currentUserId {
                switch quizLevel {
                case .incorrectITAnswer:
                    removeCorrectAnswer(at: "IncorrectITAnswers", userId: userId, matching: currentQuiz)
                case .incorrectInfoAnswer:
                    removeCorrectAnswer(at: "IncorrectInfoAnswers", userId: userId, matching: currentQuiz)
                case .incorrectAppliedAnswer:
                    removeCorrectAnswer(at: "IncorrectAppliedAnswers", userId: userId, matching: currentQuiz)
                case .incorrectAnswer:
                    if let questionId = currentQuiz.id, !questionId.hasPrefix("scheduled_local_"),
                       ReviewStorageKey.isValid(questionId) {
                        ReviewScheduleService.recordCorrectReview(userId: userId, questionId: questionId)
                    }
                case .incorrectESAnswer:
                    removeCorrectAnswer(at: "IncorrectESAnswers", userId: userId, matching: currentQuiz)
                case .incorrectITStrategyAnswer:
                    removeCorrectAnswer(at: "IncorrectITStrategyAnswers", userId: userId, matching: currentQuiz)
                default:
                    break
                }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + feedbackDelay) {
                guard isCurrentAnswer(id) else { return }
                // Check victory before changing the monster: the final enemy is type 2.
                moveToNextQuiz()
                showMonsterDownImage = false
                if !isInfiniteMode && monsterHP <= 0 && !showCompletionMessage {
                    // Clear the previous hit before the new image recreates its effect view.
                    attackImpact = nil
                    otomoSkillActivation = nil
                    monsterType += 1
                }
            }
        } else {
            resetCombo(withTitle: "COMBO BREAK", subtitle: "倍率リセット", colors: [Color.gray, Color.black.opacity(0.8)])
            if !isInfiniteMode, let userId = authManager.currentUserId {
                if quizLevel == .incorrectAnswer {
                    if connectivity.isConnected, let questionId = currentQuiz.id,
                       !questionId.hasPrefix("scheduled_local_"), ReviewStorageKey.isValid(questionId) {
                        ReviewScheduleService.recordIncorrectReview(userId: userId, questionId: questionId)
                    }
                } else if !quizLevel.isLocalIncorrectReview {
                    let incorrectAnswer = IncorrectAnswer(
                        userId: userId,
                        quizQuestion: currentQuiz.question,
                        choices: currentQuiz.choices,
                        correctAnswerIndex: currentQuiz.correctAnswerIndex,
                        explanation: currentQuiz.explanation,
                        sourceQuizLevel: quizLevel.description
                    )
                    let saveResult = LocalIncorrectAnswerStore.save(incorrectAnswer, quizLevel: quizLevel)
                    ReviewAnalytics.logMistakeSave(result: saveResult, quizLevel: quizLevel)

                    if connectivity.isConnected && appState.isSubscribed {
                        saveIncorrectAnswerIfNeeded(incorrectAnswer)
                    }
                }
            }

            answerCount += 1
            audioManager.playUnCorrectSound()
            monsterLungeID = UUID()
            DispatchQueue.main.asyncAfter(deadline: .now() + QuizMonsterLungeTiming.impactDelay) {
                guard isCurrentAnswer(id) else { return }
                showIncorrectBackground = true
                if !isUntimedLearningSession {
                    audioManager.playMonsterAttackSound()
                }
                if appliesOtomoSkills {
                    applyMonsterDamage()
                }
                showAttackImage = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard isCurrentAnswer(id) else { return }
                moveToNextQuiz()
            }
        }

        let result = QuizResult(
            question: currentQuiz.question,
            userAnswer: currentQuiz.choices[index],
            correctAnswer: currentQuiz.choices[currentQuiz.correctAnswerIndex],
            explanation: currentQuiz.explanation,
            isCorrect: isAnswerCorrect
        )
        if !isInfiniteMode {
            quizResults.append(result)
        }
        showAttackImage = false
    }

    private func isCurrentAnswer(_ id: UUID) -> Bool {
        isPresenting && !showCompletionMessage && hasAnswered && answerID == id
            && authManager.currentUserId == reviewSessionUserID
    }

    private var otomoTurn: OtomoBattleTurn {
        OtomoBattleTurn(hp: playerHP, maxHP: userMaxHp, attack: userAttack,
                        enemyHP: monsterHP, enemyMaxHP: monsterUnderHP, enemyID: monsterType)
    }

    private func resetOtomoBattle() {
        let skill = appliesOtomoSkills ? OtomoSkill(companionName: otomoNameAtStart) : nil
        otomoBattle = skill.map { OtomoBattle(skill: $0, maxHP: userMaxHp, singleEnemy: false) }
        otomoSkillActivation = otomoBattle?.activation
    }

    private func applyMonsterDamage(timedOut: Bool = false) {
        if var battle = otomoBattle {
            playerHP = battle.miss(otomoTurn, damage: monsterAttack, timedOut: timedOut).hp
            otomoBattle = battle
            otomoSkillActivation = battle.activation
        } else {
            playerHP = max(0, playerHP - monsterAttack)
        }
    }

    private func activateOtomoAttack() {
        guard canUseOtomoAttack, var battle = otomoBattle,
              let outcome = battle.useChargedAttack(otomoTurn) else { return }
        otomoBattle = battle
        otomoSkillActivation = battle.activation
        playerHP = outcome.hp
        monsterHP = outcome.enemyHP
        attackImpact = nil
        monsterLungeID = nil
        audioManager.playAttackSound()
        generateHapticFeedback()

        guard monsterHP == 0 else { return }
        pauseTimer()
        showMonsterDownImage = true
        audioManager.playDownSound()
        let sessionID = quizSessionID
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard isPresenting, !showCompletionMessage, quizSessionID == sessionID,
                  authManager.currentUserId == reviewSessionUserID else { return }
            otomoSkillActivation = nil
            showMonsterDownImage = false
            if monsterType == 2 {
                moveToNextQuiz()
            } else {
                monsterType += 1
                if !showHomeModal && !showSubFlag && !showAlert && !showsBookmarkPremium { resumeTimer() }
            }
        }
    }

    private func recordWeekAnswer(correct: Bool) {
        var question = currentQuiz
        if question.sourceQuizLevel == nil { question.sourceQuizLevel = quizLevel.description }
        OtomoWeekExperiment.shared.recordAnswer(userID: authManager.currentUserId ?? InitialLearningPlanStore.localGuestID,
                                                question: question, correct: correct)
    }

    private func recordUnansweredReview(_ reason: ReviewUnansweredReason) {
        guard isReviewQuiz, canInteractWithQuestion else { return }
        guard claimReviewAnswer() else { return }
        if reason == .unknown { recordWeekAnswer(correct: false) }
        recordLocalReview(correct: false)

        // タイマーと連打の両方を止めてから、未習得を一度だけ記録する。
        hasAnswered = true
        timer?.invalidate()
        timer = nil
        selectedAnswerIndex = nil
        reviewUnansweredReason = reason
        showAttackImage = false
        answerCount += 1

        if reason == .timedOut {
            applyTimeoutComboPenalty()
        } else {
            resetCombo(withTitle: "COMBO BREAK", subtitle: "倍率リセット", colors: [.gray, .black.opacity(0.8)])
        }

        guard !isInfiniteMode else { return }
        onAnswered?(currentQuiz)
        if quizLevel.localReviewCategory == .itPassport, let userID = authManager.currentUserId {
            WeaknessCourseStore.shared.recordMistake(question: currentQuiz, selectedIndex: nil, userID: userID)
        }
        if connectivity.isConnected {
            authManager.recordAnswer(isCorrect: false)
            recordReviewFailureIfNeeded()
        }
        // 資格別の誤答は削除せず残す。期限付き復習は不正解と同じく翌日に戻す。
        quizResults.append(QuizResult(
            question: currentQuiz.question,
            userAnswer: reason.rawValue,
            correctAnswer: currentQuiz.choices.indices.contains(currentQuiz.correctAnswerIndex)
                ? currentQuiz.choices[currentQuiz.correctAnswerIndex] : "",
            explanation: currentQuiz.explanation,
            isCorrect: false,
            grantsOtomoExperience: reason != .timedOut
        ))
    }

    private func continueAfterUnansweredReview() {
        guard reviewUnansweredReason != nil, hasAnswered else { return }
        generateHapticFeedback()
        audioManager.playCancelSound()
        reviewUnansweredReason = nil

        if !isInfiniteMode && currentQuizIndex + 1 >= activeQuizzes.count {
            timer?.invalidate()
            persistQuizStatsIfPossible()
            showCompletionMessage = true
            navigateToQuizResultView = true
            return
        }

        currentQuizIndex = (currentQuizIndex + 1) % activeQuizzes.count
        selectedAnswerIndex = nil
        hasAnswered = false
        showIncorrectBackground = false
        attackImpact = nil
        startTimer()
    }

    private func comboAdjustedDamage() -> Int {
        let multiplier = MonsterComboSystem.multiplier(for: comboCount + 1)
        return max(Int((Double(userAttack) * multiplier).rounded()), userAttack)
    }

    private func registerSuccessfulCombo() {
        let previousTier = MonsterComboSystem.tier(for: comboCount)
        comboCount += 1
        triggerComboPulse()

        guard let currentTier = MonsterComboSystem.tier(for: comboCount) else { return }
        // Tier changes and the extended combo milestone celebrate progress.
        guard previousTier?.requiredStreak != currentTier.requiredStreak || comboCount == 12 else { return }
        let subtitle = "\(comboCount >= 12 ? "極限連撃" : currentTier.title)  ·  ATK x\(String(format: "%.1f", currentTier.multiplier))"
        presentComboBurst(title: "\(comboCount) COMBO", subtitle: subtitle, colors: currentTier.colors)
    }

    private func applyTimeoutComboPenalty() {
        guard comboCount > 0 else { return }
        let reducedCombo = MonsterComboSystem.reducedComboCountAfterTimeout(from: comboCount)
        comboCount = reducedCombo
        comboPulse = false

        if reducedCombo >= 3, let tier = MonsterComboSystem.tier(for: reducedCombo) {
            presentComboBurst(
                title: "TIME OUT",
                subtitle: "\(reducedCombo) COMBO まで減少",
                colors: tier.colors
            )
        } else {
            comboCount = 0
            presentComboBurst(
                title: "TIME OUT",
                subtitle: "コンボ消失",
                colors: [Color.gray, Color.black.opacity(0.8)]
            )
        }
    }

    private func resetCombo(withTitle title: String, subtitle: String, colors: [Color]) {
        guard comboCount > 0 else { return }
        comboCount = 0
        comboPulse = false
        presentComboBurst(title: title, subtitle: subtitle, colors: colors)
    }

    private func triggerComboPulse() {
        comboPulse = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            comboPulse = false
        }
    }

    private func presentComboBurst(title: String, subtitle: String, colors: [Color]) {
        comboBurstTitle = title
        comboBurstSubtitle = subtitle
        comboBurstColors = colors
        showComboBurst = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
            showComboBurst = false
        }
    }

    func saveIncorrectAnswer(_ answer: IncorrectAnswer) {
        ReviewScheduleService.syncLocalReview(QuizQuestion(question: answer.quizQuestion, choices: answer.choices,
            correctAnswerIndex: answer.correctAnswerIndex, explanation: answer.explanation,
            sourceQuizLevel: answer.sourceQuizLevel), userId: answer.userId, subscribed: true)
    }

    func saveIncorrectITAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectITAnswers")
    }

    func saveIncorrectInfoAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectInfoAnswers")
    }

    func saveIncorrectAppliedAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectAppliedAnswers")
    }

    func saveIncorrectESAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectESAnswers")
    }

    func saveIncorrectITStrategyAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectITStrategyAnswers")
    }

    private func persistQuizStatsIfPossible() {
        if quizLevel.localReviewCategory == .itPassport,
           WeaknessCourseStore.shared.userID == authManager.currentUserId {
            WeaknessCourseStore.shared.sync()
        }
        guard !hasPersistedQuizStats, !isInfiniteMode, answerCount > 0,
              let userId = reviewSessionUserID ?? authManager.currentUserId,
              authManager.currentUserId == userId else { return }
        guard RateManager.shared.recordQuizSession(userId: userId, quizType: quizLevel, sessionId: quizSessionID,
                                                   correctAnswers: correctAnswerCount, totalAnswers: answerCount) else { return }
        hasPersistedQuizStats = true
    }

    private func saveIncorrectAnswerIfNeeded(_ answer: IncorrectAnswer) {
        guard !isReviewQuiz else {
            return
        }

        switch quizLevel {
        case .itBasic, .itStrategy, .itTechnology, .itManagement:
            saveIncorrectITAnswer(answer)
        case .infoBasic, .infoStrategy, .infoTechnology, .infoManagement:
            saveIncorrectInfoAnswer(answer)
        case .appliedBasic, .appliedStrategy, .appliedTechnology, .appliedManagement:
            saveIncorrectAppliedAnswer(answer)
        case .computerSystem, .softHard, .netwarkTusin, .ESsecurity:
            saveIncorrectESAnswer(answer)
        case .kikaku, .sekkei, .kaihatu, .unyouhoshu:
            saveIncorrectITStrategyAnswer(answer)
        case .sgBasic, .sgThreats, .sgManagement, .sgPractice,
             .scTechnology, .scAttacks, .scManagement, .scRelated,
             .nwBasic, .nwDesign, .nwOperations, .nwSecurity,
             .dbBasic, .dbSQL, .dbDesign, .dbOperations:
            break // New exams sync through the existing scheduled/local-review path.
        default:
            saveIncorrectAnswer(answer)
        }
        if quizLevel.localReviewCategory != .general {
            ReviewScheduleService.syncLocalReview(QuizQuestion(question: answer.quizQuestion, choices: answer.choices,
                correctAnswerIndex: answer.correctAnswerIndex, explanation: answer.explanation,
                sourceQuizLevel: answer.sourceQuizLevel), userId: answer.userId, subscribed: true)
        }
    }

    private func saveIncorrectAnswer(_ answer: IncorrectAnswer, at path: String) {
        let ref = Database.database().reference().child(path).child(answer.userId).childByAutoId()
        ref.setValue([
            "quizQuestion": answer.quizQuestion,
            "choices": answer.choices,
            "correctAnswerIndex": answer.correctAnswerIndex,
            "explanation": answer.explanation,
        ])
    }

    private func removeCorrectAnswer(at path: String, userId: String, matching question: QuizQuestion) {
        LegacyIncorrectAnswerService.removeCorrectAnswer(
            matching: question, at: path, userID: userId,
            exam: quizLevel.localReviewCategory.revisionExam,
            isCurrentUser: { authManager.currentUserId == userId }
        )
    }

    private func recordReviewFailureIfNeeded() {
        guard connectivity.isConnected,
              quizLevel == .incorrectAnswer,
              let userId = authManager.currentUserId,
              let questionId = currentQuiz.id, !questionId.hasPrefix("scheduled_local_"),
              ReviewStorageKey.isValid(questionId) else { return }
        ReviewScheduleService.recordIncorrectReview(userId: userId, questionId: questionId)
    }

    private func claimReviewAnswer() -> Bool {
        guard isReviewQuiz, !isInfiniteMode else { return true }
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ReviewExercisePreview") { return true }
#endif
        guard let userID = authManager.currentUserId, userID == reviewSessionUserID else {
            timer?.invalidate()
            reviewAccessMessage = "アカウントが変わりました。復習画面を開き直してください。"
            return false
        }
        guard !requiresPremiumReview || appState.isSubscribed else {
            timer?.invalidate()
            reviewAccessMessage = "分野を選ぶ集中特訓はプレミアムで利用できます。無料のおすすめ復習は苦手克服ホームから続けられます。"
            return false
        }
        guard ReviewAccessPolicy.record(currentQuiz, userID: userID, subscribed: appState.isSubscribed) else {
            timer?.invalidate()
            reviewAccessMessage = "今日の無料復習は終了しました。明日はまた5問復習できます。プレミアムでは全問題を復習できます。"
            return false
        }
        return true
    }

    /// The schedule is read once on appear, so the badge stays on the question after it is answered.
    private var isFinalStageReview: Bool {
        quizLevel == .incorrectAnswer && !isInfiniteMode
            && finalStageReviewKeys.contains(ReviewAccessPolicy.key(currentQuiz))
    }

    private func recordLocalReview(correct: Bool) {
        guard isReviewQuiz, !isInfiniteMode, let userID = authManager.currentUserId else { return }
        if quizLevel == .incorrectAnswer && currentQuiz.id?.hasPrefix("scheduled_local_") != true { return }
        if LocalReviewScheduleStore.recordAnswer(currentQuiz, correct: correct, userID: userID, subscribed: appState.isSubscribed) {
            MissionManager.shared.updateMissionProgress(type: .review, increment: 1) { _ in }
            GuildManager.shared.recordReviewCompleted()
        }
        if connectivity.isConnected {
            ReviewScheduleService.syncLocalReview(currentQuiz, userId: userID, subscribed: appState.isSubscribed)
        }
    }
}

// MARK: - 結果画面からの再挑戦
extension QuizView {
    /// 今回の不正解を、出題した問題データに戻す（結果画面の「不正解を解き直す」用）。
    var incorrectQuestions: [QuizQuestion] {
        var seen = Set<String>()
        return quizResults.filter { !$0.isCorrect }.compactMap { result in
            guard seen.insert(result.question).inserted else { return nil }
            return activeQuizzes.first { $0.question == result.question }
        }
    }

    /// 日課・初回体験・復習は決まった問題を解くので、別の問題には切り替えない。
    var canStartNewSet: Bool {
        !isInfiniteMode && !isReviewQuiz && !isUntimedLearningSession
            && learningContext == nil && reviewResultContext == nil && activeQuizzes.count > 1
    }

    /// 同じカテゴリの問題を並べ直し、直前に出た問題は後ろに回して新しいバトルを始める。
    func startNewQuestionSet() {
        let playedQuestions = Set(quizResults.map(\.question))
        let shuffled = quizzes.shuffled()
        replacementQuizzes = shuffled.filter { !playedQuestions.contains($0.question) }
            + shuffled.filter { playedQuestions.contains($0.question) }

        timer?.invalidate()
        timer = nil
        currentQuizIndex = 0
        answerID = nil
        remainingSeconds = currentQuiz.recommendedTimeLimit
        selectedAnswerIndex = nil
        hasAnswered = false
        quizResults = []
        earnedOtomoAward = nil
        answerCount = 0
        correctAnswerCount = 0
        hasPersistedQuizStats = false
        hasHandledCompletion = false
        quizSessionID = UUID().uuidString
        showExplanationModal = false
        reviewUnansweredReason = nil
        showMonsterDownImage = false
        showAttackImage = false
        attackImpact = nil
        monsterLungeID = nil
        showIncorrectBackground = false
        comboCount = 0
        playerHP = userMaxHp
        resetOtomoBattle()
        startTime = Date()
        endTime = nil
        elapsedTime = nil
        sessionDuration = 0
        monsterType = 1
        configureMonster(for: 1)
        showCompletionMessage = false
        navigateToQuizResultView = false
        InterstitialOpportunityCoordinator.shared.logLearningSetStart(
            surface: "normal_quiz",
            quizLevel: quizLevel,
            learningContext: learningContext
        )
        isQuizReady = false
        monsterDifficulty = nil
        monsterLevel = nil
        prepareQuizPlayer()
    }

    /// 敵のHP・攻撃力と、クリア時の経験値・コインを設定する。
    func configureMonster(for newMonsterType: Int) {
        switch quizLevel {
        case .beginner:
            monsterBackground = "beginnerBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 10
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 15
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 20
            default:
                monsterHP = 30
            }
        case .intermediate:
            monsterBackground = "intermediateBackground"
            playerExperience = 30
            playerMoney = 20
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 15
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 20
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 25
            default:
                monsterHP = 50
            }
        case .advanced:
            monsterBackground = "advancedBackground"
            playerExperience = 40
            playerMoney = 30
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 20
            case 2:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 25
            case 3:
                monsterHP = 200
                monsterUnderHP = 200
                monsterAttack = 30
            default:
                monsterHP = 80
            }
        case .network, .nwBasic, .nwDesign, .nwOperations, .nwSecurity:
            monsterBackground = "networkBackground"
            playerExperience = 40
            playerMoney = 30
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 20
            case 2:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 25
            case 3:
                monsterHP = 200
                monsterUnderHP = 200
                monsterAttack = 30
            default:
                monsterHP = 80
            }
        case .security, .sgBasic, .sgThreats, .sgManagement, .sgPractice, .scTechnology, .scAttacks, .scManagement, .scRelated:
            monsterBackground = "securityBackground"
            playerExperience = 40
            playerMoney = 30
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 15
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 20
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 25
            default:
                monsterHP = 50
            }
        case .database, .dbBasic, .dbSQL, .dbDesign, .dbOperations:
            monsterBackground = "databaseBackground"
            playerExperience = 40
            playerMoney = 30
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 15
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 20
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 25
            default:
                monsterHP = 50
            }
        case .daily:
            monsterBackground = "dailyBackground"
            playerExperience = 60
            playerMoney = 60
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 50
                monsterUnderHP = 50
                monsterAttack = 20
            case 2:
                monsterHP = 60
                monsterUnderHP = 60
                monsterAttack = 30
            case 3:
                monsterHP = 70
                monsterUnderHP = 70
                monsterAttack = 40
            default:
                monsterHP = 50
            }
        case .god:
            monsterBackground = "godBackground"
            playerExperience = 200
            playerMoney = 200
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 500
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 1000
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 1500
            default:
                monsterHP = 1000
            }

        case .timeBeginner:
            monsterBackground = "timeBeginnerBackground"
            playerExperience = 20
            playerMoney = 20
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 20
                monsterUnderHP = 20
                monsterAttack = 20
            case 2:
                monsterHP = 30
                monsterUnderHP = 30
                monsterAttack = 30
            case 3:
                monsterHP = 40
                monsterUnderHP = 40
                monsterAttack = 40
            default:
                monsterHP = 1000
            }
        case .timeIntermediate:
            monsterBackground = "timeIntermediateBackground"
            playerExperience = 30
            playerMoney = 30
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 40
                monsterUnderHP = 40
                monsterAttack = 40
            case 2:
                monsterHP = 50
                monsterUnderHP = 50
                monsterAttack = 50
            case 3:
                monsterHP = 60
                monsterUnderHP = 60
                monsterAttack = 60
            default:
                monsterHP = 1000
            }
        case .timeAdvanced:
            monsterBackground = "timeAdvancedBackground"
            playerExperience = 40
            playerMoney = 40
            if userHp <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 50
                monsterUnderHP = 50
                monsterAttack = 50
            case 2:
                monsterHP = 60
                monsterUnderHP = 60
                monsterAttack = 60
            case 3:
                monsterHP = 70
                monsterUnderHP = 70
                monsterAttack = 70
            default:
                monsterHP = 1000
            }
        case .incorrectAnswer,.incorrectITAnswer,.incorrectInfoAnswer,.incorrectAppliedAnswer,.incorrectESAnswer,.incorrectITStrategyAnswer, .incorrectSGAnswer, .incorrectSCAnswer, .incorrectNWAnswer, .incorrectDBAnswer:
            monsterBackground = "incorrectAnswerBackground"
            playerExperience = 0
            playerMoney = 0
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 10
                monsterUnderHP = 10
                monsterAttack = 0
            case 2:
                monsterHP = 10
                monsterUnderHP = 10
                monsterAttack = 0
            case 3:
                monsterHP = 10
                monsterUnderHP = 10
                monsterAttack = 0
            default:
                monsterHP = 10
            }
        case .beginnerStory1:
            monsterBackground = "beginnerBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 40
            default:
                monsterHP = 30
            }
        case .beginnerStory2:
            monsterBackground = "beginnerBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 40
            default:
                monsterHP = 30
            }
        case .beginnerStory3:
            monsterBackground = "beginnerBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 40
            default:
                monsterHP = 30
            }
        case .itStrategy:
            monsterBackground = "itStrategyBattleBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 15
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 20
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 25
            default:
                monsterHP = 30
            }
        case .infoStrategy:
            monsterBackground = "infoStrategyBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 15
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 20
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 25
            default:
                monsterHP = 30
            }
        case .appliedStrategy:
            monsterBackground = "appliedStrategyBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 40
            default:
                monsterHP = 30
            }
        case .itTechnology:
            monsterBackground = "itTechnologyBattleBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 25
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 30
            default:
                monsterHP = 30
            }
        case .infoTechnology:
            monsterBackground = "infoTechnologyBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 25
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 30
            default:
                monsterHP = 30
            }
        case .appliedTechnology:
            monsterBackground = "appliedTechnologyBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 25
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 30
            default:
                monsterHP = 30
            }
        case .itManagement:
            monsterBackground = "itManagementBattleBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 25
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 35
            default:
                monsterHP = 30
            }
        case .infoManagement:
            monsterBackground = "infoManagementBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 25
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 35
            default:
                monsterHP = 30
            }
        case .appliedManagement:
            monsterBackground = "appliedManagementBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 25
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 35
            default:
                monsterHP = 30
            }
        case .itBasic:
            monsterBackground = "itBasicBattleBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 10
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 15
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 20
            default:
                monsterHP = 30
            }
        case .infoBasic:
            monsterBackground = "infoBasicBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 10
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 15
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 20
            default:
                monsterHP = 30
            }
        case .appliedBasic:
            monsterBackground = "appliedBasicBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 10
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 15
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 20
            default:
                monsterHP = 30
            }
        case .mugen:
            monsterBackground = "appliedBasicBackground"
            playerExperience = 20
            playerMoney = 10
            // print(playerExperience)
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 40
            default:
                monsterHP = 30
            }
        case .computerSystem:
            monsterBackground = "computerSystemBackground"
            playerExperience = 20
            playerMoney = 10
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 25
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 30
            default:
                monsterHP = 30
            }
        case .softHard:
            monsterBackground = "softHardBackground"
            playerExperience = 20
            playerMoney = 10
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 20
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 25
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 30
            default:
                monsterHP = 30
            }
        case .netwarkTusin:
            monsterBackground = "netwarkTusinBackground"
            playerExperience = 20
            playerMoney = 10
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 25
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 35
            default:
                monsterHP = 30
            }
        case .ESsecurity:
            monsterBackground = "ESsecurityBackground"
            playerExperience = 20
            playerMoney = 10
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 30
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack = 35
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 40
            default:
                monsterHP = 30
            }
            case .kikaku:
                monsterBackground = "kikakuBackground"
                playerExperience = 20
                playerMoney = 10
                if playerHP <= 0 {
                    playerExperience = 5
                    playerMoney = 5
                }
                switch newMonsterType {
                case 1:
                    monsterHP = 80
                    monsterUnderHP = 80
                    monsterAttack = 20
                case 2:
                    monsterHP = 120
                    monsterUnderHP = 120
                    monsterAttack = 25
                case 3:
                    monsterHP = 160
                    monsterUnderHP = 160
                    monsterAttack = 30
                default:
                    monsterHP = 30
            }
        case .sekkei:
            monsterBackground = "sekkeiBackground"
            playerExperience = 20
            playerMoney = 10
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 25
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack =  30
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 35
            default:
                monsterHP = 30
        }
        case .kaihatu:
            monsterBackground = "kaihatuBackground"
            playerExperience = 20
            playerMoney = 10
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 30
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack =  35
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 40
            default:
                monsterHP = 30
        }
        case .unyouhoshu:
            monsterBackground = "unyouHoshuBackground"
            playerExperience = 20
            playerMoney = 10
            if playerHP <= 0 {
                playerExperience = 5
                playerMoney = 5
            }
            switch newMonsterType {
            case 1:
                monsterHP = 80
                monsterUnderHP = 80
                monsterAttack = 35
            case 2:
                monsterHP = 120
                monsterUnderHP = 120
                monsterAttack =  40
            case 3:
                monsterHP = 160
                monsterUnderHP = 160
                monsterAttack = 45
            default:
                monsterHP = 30
        }
        }
        if let background = quizLevel.additionalExamBackgroundName {
            monsterBackground = background
        }
        if let difficulty = monsterDifficulty, appliesOtomoSkills, playerHP > 0 {
            let stats = difficulty.stats(hp: monsterUnderHP, attack: monsterAttack,
                                         experience: playerExperience, coins: playerMoney)
            monsterLevel = stats.level
            monsterHP = stats.hp
            monsterUnderHP = stats.hp
            monsterAttack = stats.attack
            playerExperience = stats.experience
            playerMoney = stats.coins
        } else {
            monsterLevel = nil
        }
    }
}
