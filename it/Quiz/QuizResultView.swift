//
//  QuizResultView.swift main
//  it
//
//  Created by hashimo ryoya on 2023/09/18.
//

import SwiftUI
import StoreKit

struct QuizResult {
    var question: String
    var userAnswer: String
    var correctAnswer: String
    var explanation: String
    var isCorrect: Bool
    var showExplanation: Bool = false
    var grantsOtomoExperience = true

    static func timedOut(_ question: QuizQuestion) -> QuizResult {
        QuizResult(
            question: question.question,
            userAnswer: "時間切れ",
            correctAnswer: question.hasValidAnswer ? question.choices[question.correctAnswerIndex] : "",
            explanation: question.explanation,
            isCorrect: false,
            grantsOtomoExperience: false
        )
    }

    static func otomoAward(name: String?, results: [QuizResult]) -> OtomoExperienceAward? {
        let experience = results.reduce(0) { total, result in
            total + (result.grantsOtomoExperience ? OtomoExperienceAward.experience(forCorrectAnswer: result.isCorrect) : 0)
        }
        return OtomoExperienceAward(name: name, experience: experience)
    }
}

struct QuizTotal {
    var totalAnswers: Int
}

struct ResultReviewUpsellCard: View {
    let incorrectCount: Int
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .font(.title2)
                    .foregroundColor(.purple)

                VStack(alignment: .leading, spacing: 3) {
                    Text("間違えた問題を今すぐ復習")
                        .font(.headline)
                    Text("今回の誤答\(incorrectCount)問を、記憶が新しいうちに解き直せます")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: "crown.fill")
                    Text("復習機能を開く")
                        .fontWeight(.bold)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    LinearGradient(
                        colors: [Color(hex: "7F5AF0"), Color(hex: "9B5DE5")],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ResultPalette.card, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct ResultActionLabel: View {
    let icon: String
    let iconColor: Color
    let title: String
    let detail: Text?
    var chevron: String? = "chevron.right"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(iconColor)
                .frame(width: 20)
            if let detail {
                let subtitle = detail.font(.footnote.weight(.semibold))
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        Text(title)
                        Spacer(minLength: 6)
                        subtitle
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                        subtitle
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let chevron {
                Image(systemName: chevron).font(.caption.bold())
            }
        }
        .font(.callout.bold())
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(Rectangle())
    }
}

struct QuizResultView: View {
    let quizLevel: QuizLevel
    @State private var showModal = false
    @State private var adFlag = false
    @State private var showLevelUpModal = false
    @State private var showTittleModal = false
    @State private var showMemoView = false
    @State private var currentMemo = ""
    @State private var selectedQuestion = ""
    @ObservedObject var authManager: AuthManager
    @ObservedObject var audioManager = AudioManager.shared
    @State private var playerExperience: Int
    @State private var playerMoney: Int
    @State private var isContentView: Bool = false
    var elapsedTime: TimeInterval
    @State var results: [QuizResult]
    let quizBossLevel: QuizBossLevel
    @State private var isShow: Bool = true
    @State private var flag: Bool = false
    @State private var showSubFlag: Bool = false
    @State private var level3flag: Bool = false
    @State private var level5flag: Bool = false
    @State private var level10flag: Bool = false
    @State private var answer30flag: Bool = false
    @State private var answer50flag: Bool = false
    @State private var answer100flag: Bool = false
    @State private var goburinflag: Bool = false
    @State private var kaijyuflag: Bool = false
    @State private var shinjyuflag: Bool = false
    @EnvironmentObject var appState: AppState
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @Binding var isPresenting: Bool
    @Binding var navigateToQuizResultView: Bool
    @State private var isHidden = false
    @ObservedObject var interstitial: Interstitial
    @ObservedObject private var quizResultRewardAd = QuizResultRewardAd.shared
    @State private var hasClaimedRewardedCoinBonus = false
    @State private var showRewardedCoinAlert = false
    @State private var shouldRequestReviewAfterCelebration = false
    @State private var hasRecordedReviewCompletion = false
    @State private var hasShownExperienceModal = false
    @Environment(\.presentationMode) var presentationMode
    private let adViewControllerRepresentable = AdViewControllerRepresentable()
    @State private var restart = false
    @State private var showingAllResults = false
    private let isCleared: Bool
    private let isFreeReviewPreview: Bool
    private let isInitialDiagnostic: Bool
    private let learningContext: LearningEntryContext?
    private let reviewResultContext: ReviewResultContext?
    @State private var reviewResult: ReviewSessionResult?
    @State private var reviewPaywallRequested = false
    @State private var reviewContinuation: ReviewContinuationPlan?
    @State private var isPresentingRemainingITReview = false
    @State private var hasLoggedReviewPreviewComplete = false
    @State private var hasRecordedAdLearningSet = false
    @State private var hasRequestedInterstitial = false
    @State private var isHandlingResultExit = false
    @State private var hasLoggedGrowthCompletion = false
    @State private var showAdFreeUpsellToast = false
    /// 通常結果の「時間」「平均」に使う解答時間。0 のときは表示しない
    private let sessionDuration: TimeInterval
    /// 「不正解を解き直す」で出題する問題（今回の不正解）
    private let retryQuestions: [QuizQuestion]
    /// 「別の問題で」。nil のときは別の問題に切り替えられない入口（日課・復習など）
    private let onStartNewSet: (() -> Void)?
    private let otomoAward: OtomoExperienceAward?
    private let quizSessionID: String?
    @State private var resultUserID: String?
    @State private var isShowingResultLesson = false
    @State private var isPresentingMistakeRetry = false
    @State private var pendingMistakeRetryAfterPurchase = false
    @State private var shouldExitAfterMistakeRetry = false
    @State private var levelBeforeLevelUp: Int?

    init(results: [QuizResult], authManager: AuthManager, isPresenting: Binding<Bool>, navigateToQuizResultView: Binding<Bool>, playerExperience: Int, playerMoney: Int, elapsedTime: TimeInterval, quizBossLevel: QuizBossLevel, quizLevel: QuizLevel, interstitial: Interstitial, isCleared: Bool? = nil, isFreeReviewPreview: Bool = false, isInitialDiagnostic: Bool = false, learningContext: LearningEntryContext? = nil, reviewResultContext: ReviewResultContext? = nil, sessionDuration: TimeInterval = 0, retryQuestions: [QuizQuestion] = [], onStartNewSet: (() -> Void)? = nil, otomoAward: OtomoExperienceAward? = nil, quizSessionID: String? = nil) {
        _results = State(initialValue: results)
        self.authManager = authManager
        self.interstitial = interstitial
        _isPresenting = isPresenting
        _navigateToQuizResultView = navigateToQuizResultView
        _playerExperience = State(initialValue: playerExperience)
        _playerMoney = State(initialValue: playerMoney)
        self.elapsedTime = elapsedTime
        self.quizBossLevel = quizBossLevel
        self.quizLevel = quizLevel
        self.isCleared = isCleared ?? (playerExperience != 5)
        self.isFreeReviewPreview = isFreeReviewPreview
        self.isInitialDiagnostic = isInitialDiagnostic
        self.learningContext = learningContext
        self.reviewResultContext = reviewResultContext
        self.sessionDuration = sessionDuration
        self.retryQuestions = retryQuestions
        self.onStartNewSet = onStartNewSet
        self.otomoAward = otomoAward
        self.quizSessionID = quizSessionID
        _resultUserID = State(initialValue: authManager.currentUserId)
    }
    
    // 正解率を計算
    var correctAnswersCount: Int {
        results.filter { $0.isCorrect }.count
    }
    
    var accuracyPercentage: Double {
        guard !results.isEmpty else { return 0 }
        return Double(correctAnswersCount) / Double(results.count) * 100
    }
    
    var body: some View {
        ZStack {
            // グラデーション背景
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(.systemBackground),
                    Color(.systemGray6)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            Group {
            if isInitialDiagnostic {
                ReviewReminderOptInView(
                    correctCount: correctAnswersCount, questionCount: results.count,
                    plan: initialLearningPlan,
                    onFinished: { handleResultExit(action: "initial_practice_complete") }, otomoAward: otomoAward
                )
            } else if let reviewResultContext {
                // 苦手克服から始めた解き直しは、専用の結果画面を出す。表示以外の処理は共通。
                reviewResultScreen(reviewResultContext)
            } else {
                normalResultScreen
            }
            }
            .accessibilityHidden(showModal)
            .interactiveSwipeBackEnabled(!isInitialDiagnostic && !showModal, onBack: { handleResultExit(action: "swipe_back") })
            .background {
                if !isInitialDiagnostic && appState.shouldShowAds {
                    adViewControllerRepresentable
                        .frame(width: .zero, height: .zero)
                }
            }
            
            if showModal {
                ExperienceModalView(
                    showModal: $showModal, addedExperience: playerExperience, addedMoney: playerMoney,
                    isCleared: isCleared, authManager: authManager, rewardMultiplier: isCleared ? nil : 1,
                    otomoAward: otomoAward, quizSessionID: quizSessionID
                )
            } else if hasShownExperienceModal {
                modalOverlays
            }

            if showAdFreeUpsellToast {
                VStack {
                    Spacer()
                    AdFreeUpsellToast()
                        .padding(.horizontal, 20)
                        .padding(.bottom, 28)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(100)
            }
        }
        .fullScreenCover(isPresented: $showSubFlag, onDismiss: handleSubscriptionDismiss) {
            PreView(
                audioManager: audioManager,
                source: reviewPaywallRequested
                    ? .review(incorrectCount: reviewPaywallIncorrectCount)
                    : .result,
                reviewContinuation: reviewContinuation,
                onPurchaseSuccess: reviewPaywallRequested ? {} : nil
            )
        }
        .fullScreenCover(isPresented: $isPresentingRemainingITReview) {
            QuizITIncorrectAnswerListView(isPresenting: $isPresentingRemainingITReview, continuation: reviewContinuation)
        }
        .fullScreenCover(isPresented: $isPresentingMistakeRetry, onDismiss: handleMistakeRetryDismiss) {
            if let retryLevel = quizLevel.mistakeRetryLevel {
                QuizView(
                    quizzes: retryQuestions,
                    quizLevel: retryLevel,
                    authManager: authManager,
                    audioManager: audioManager,
                    isPresenting: mistakeRetryPresentation,
                    interstitial: interstitial
                )
            }
        }
        .onChange(of: authManager.levelUpEvent) { _ in
            presentPendingLevelUp()
        }
        .onAppear {
            presentPendingLevelUp()
            if let reviewResultContext, reviewResult == nil {
                reviewResult = reviewResultContext.load()
            }
            logGrowthCompletionIfNeeded()
            logReviewPreviewCompletionIfNeeded()
            prepareReviewRequestIfNeeded()
            prepareInterstitialOpportunity()
            if connectivity.isConnected {
                setupOnAppear()
            }
            if isInitialDiagnostic {
                // 初回の学習ではリマインダー設定を優先する。
                hasShownExperienceModal = true
            } else if !hasShownExperienceModal {
                // モーダルを少し遅れて表示
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    guard isPresenting, !isHandlingResultExit, !hasShownExperienceModal else { return }
                    hasShownExperienceModal = true
                    showModal = true
                }
            }
        }
        .quizResultRewardPreloading(isEnabled:
            rewardedCoinBonusAmount > 0 && !isInitialDiagnostic && !hasClaimedRewardedCoinBonus && !isHandlingResultExit
                && connectivity.isConnected && appState.shouldShowAds
        )
        .achievementReviewRequest(
            isEligible: $shouldRequestReviewAfterCelebration,
            canPresent: hasShownExperienceModal && canPresentReviewRequest,
            source: .normalClear
        )
        .alert("コイン獲得！", isPresented: $showRewardedCoinAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("追加で\(rewardedCoinBonusAmount)コインを獲得しました。")
        }
    }
    
    private var normalResultScreen: some View {
        VStack(spacing: 0) {
            resultNavigationBar
            ScrollView {
                if elapsedTime != 0 {
                    // タイムアタックは従来の表示のまま
                    VStack(spacing: 12) {
                        resultSummaryCard
                        resultSupplements
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    resultsContent
                        .padding(.bottom, 24)
                } else {
                    ResultReportContent(
                        results: results,
                        duration: sessionDuration,
                        experience: playerExperience * authManager.rewardFlag,
                        coins: playerMoney * authManager.rewardFlag
                    ) {
                        resultSupplements
                    }
                }
            }
        }
        .background(ResultPalette.screen.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            resultActionBar
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var resultNavigationBar: some View {
        ResultNavigationBar(
            title: "\(quizLevel.reviewDisplayName)・結果",
            correctCount: correctAnswersCount,
            totalCount: results.count,
            onBack: { handleResultExit(action: "back_button") }
        )
    }

    @ViewBuilder
    private var resultSupplements: some View {
        if isFreeReviewPreview {
            reviewPreviewCompletionCard
        }
#if DEBUG
        if quizLevel.localReviewCategory == .itPassport && incorrectAnswersCount > 0 {
            WeaknessCourseEntryCard()
        }
#endif
        // 固定バーに解き直しがない場合だけ、従来の復習案内を残す。
        if shouldShowReviewUpsell && !canRetryMistakes {
            ResultReviewUpsellCard(
                incorrectCount: incorrectAnswersCount,
                action: presentReviewPaywall
            )
        }

        let showsOffers = !isInitialDiagnostic && appState.shouldShowAds
        VStack(spacing: 8) {
            if !isReviewQuiz, !isInitialDiagnostic, elapsedTime == 0, !retryQuestions.isEmpty,
               resultUserID == authManager.currentUserId {
                ResultLessonReview(questions: retryQuestions, accountID: resultUserID ?? "guest",
                                   sourceLevel: quizLevel.description, results: results,
                                   onPresentationChange: { isShowingResultLesson = $0 })
            }
            if showsOffers {
                if rewardedCoinBonusAmount > 0 { rewardedCoinBonusCard }
                premiumPlanCard
            }
        }
    }

    private var premiumPlanCard: some View {
        Button {
            generateHapticFeedback()
            showSubFlag = true
            audioManager.playSound()
        } label: {
            ResultActionLabel(
                icon: "crown.fill", iconColor: Color(hex: "FFDF80"),
                title: "プレミアムプラン", detail: Text("広告なし・復習し放題")
            )
            .foregroundStyle(.white)
            .background(
                LinearGradient(colors: [Color(hex: "5034BA"), Color(hex: "773BB7")],
                               startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 16)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("result.premium")
    }

    // MARK: - Action Bar
    @ViewBuilder
    private var resultActionBar: some View {
        let home = ResultBarButton(title: "ホームへ") { handleResultExit(action: "home_button") }
        let newSet = onStartNewSet == nil ? nil : ResultBarButton(title: "別の問題で", subtitle: "新しい問題", action: handleStartNewSet)
        let retry = canRetryMistakes ? mistakeRetryButton : nil
        let exitHome: () -> Void = { handleResultExit(action: "home_link") }

        if isReviewQuiz {
            // 誤答復習の結果では「別の問題」は出さず、ホームと解き直しを並べる
            ResultActionBar(secondary: retry == nil ? nil : home, primary: retry ?? home, onHome: nil)
        } else if let retry {
            ResultActionBar(secondary: newSet ?? home, primary: retry, onHome: newSet == nil ? nil : exitHome)
        } else {
            ResultActionBar(secondary: nil, primary: newSet ?? home, onHome: newSet == nil ? nil : exitHome)
        }
    }

    private var mistakeRetryButton: ResultBarButton {
        let count = retryQuestions.count
        if appState.isSubscribed {
            let minutes = max(1, Int((Double(count * 20) / 60).rounded(.up)))
            return ResultBarButton(
                title: "不正解の\(count)問を解き直す",
                subtitle: "約\(minutes)分・記憶が新しいうちに",
                action: handleMistakeRetry
            )
        }
        return ResultBarButton(
            title: "不正解の\(count)問を解き直す",
            subtitle: "プレミアム限定",
            systemImage: "crown.fill",
            action: handleMistakeRetry
        )
    }

    private var canRetryMistakes: Bool {
        elapsedTime == 0 && !retryQuestions.isEmpty && quizLevel.mistakeRetryLevel != nil
    }

    /// 不正解の解き直しはプレミアム限定。無料ユーザーはプレミアムプランへ案内する
    private func handleMistakeRetry() {
        guard !isHandlingResultExit else { return }
        if appState.isSubscribed {
            audioManager.playSound()
            isPresentingMistakeRetry = true
        } else {
            pendingMistakeRetryAfterPurchase = true
            presentReviewPaywall()
        }
    }

    /// 解き直しを閉じたら（ホームへ・途中終了とも）、この結果画面も閉じてホームに戻る
    private var mistakeRetryPresentation: Binding<Bool> {
        Binding(
            get: { isPresentingMistakeRetry },
            set: { isPresented in
                if !isPresented { shouldExitAfterMistakeRetry = true }
                isPresentingMistakeRetry = isPresented
            }
        )
    }

    private func handleMistakeRetryDismiss() {
        guard shouldExitAfterMistakeRetry, !isHandlingResultExit else { return }
        shouldExitAfterMistakeRetry = false
        isHandlingResultExit = true
        shouldRequestReviewAfterCelebration = false
        // 効果音は解き直し側の終了時に鳴っているので、ここでは鳴らさない
        isPresenting = false
    }

    private func handleStartNewSet() {
        guard !isHandlingResultExit, let onStartNewSet else { return }
        isHandlingResultExit = true
        shouldRequestReviewAfterCelebration = false
        audioManager.playSound()
        onStartNewSet()
    }

    @ViewBuilder
    private func reviewResultScreen(_ context: ReviewResultContext) -> some View {
        if let reviewResult {
            ReviewSessionResultScreen(result: reviewResult) { action in
                context.finish(action)
                handleResultExit(action: "review_result")
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Time Attack Summary Card
    private var resultSummaryCard: some View {
        // 通常結果は ResultScoreCard で表示する。ここはタイムアタック専用
        timeAttackSummary
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
        )
    }

    private var remainingITReviewCount: Int {
        guard let userId = authManager.currentUserId else { return 0 }
        return LocalReviewScheduleStore.excludingMastered(
            LocalIncorrectAnswerStore.questions(userId: userId, category: .itPassport), userID: userId
        ).count
    }

    private var incorrectAnswersCount: Int {
        results.filter { !$0.isCorrect }.count
    }

    private var isReviewQuiz: Bool { quizLevel == .incorrectAnswer || quizLevel.isLocalIncorrectReview }

    private var shouldShowReviewUpsell: Bool {
        appState.shouldShowAds
        && !isFreeReviewPreview
        && !isInitialDiagnostic
        && !isReviewQuiz
        && incorrectAnswersCount > 0
    }

    private var reviewPaywallIncorrectCount: Int {
        if isFreeReviewPreview {
            return remainingITReviewCount
        }

        guard let userId = authManager.currentUserId else {
            return incorrectAnswersCount
        }
        return max(
            incorrectAnswersCount,
            LocalIncorrectAnswerStore.count(
                userId: userId,
                category: quizLevel.localReviewCategory
            )
        )
    }

    private var reviewPreviewCompletionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: remainingITReviewCount > 0 ? "checkmark.circle.fill" : "sparkles")
                    .font(.title2)
                    .foregroundColor(remainingITReviewCount > 0 ? .green : .orange)

                VStack(alignment: .leading, spacing: 3) {
                    Text("今日の無料復習、おつかれさま！")
                        .font(.headline)
                    Text("今回、間違えた問題を\(results.count)問解き直しました")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            if remainingITReviewCount > 0 {
                Text("保存された問題はあと\(remainingITReviewCount)問。無料では1日5問、プレミアムでは続けて全問題を復習できます。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Button(action: presentReviewPaywall) {
                    HStack(spacing: 8) {
                        Image(systemName: "crown.fill")
                        Text("残り\(remainingITReviewCount)問を解放")
                            .fontWeight(.bold)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: "f093fb"), Color(hex: "f5576c")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            } else {
                Text("保存されていた誤答をすべて解き直しました。次は通常問題で新しい問題に挑戦しましょう。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ResultPalette.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func presentReviewPaywall() {
        generateHapticFeedback()
        audioManager.playSound()
        reviewContinuation = nil
        if isFreeReviewPreview, let userID = authManager.currentUserId {
            reviewContinuation = ReviewContinuationPlan(
                questions: LocalIncorrectAnswerStore.questions(userId: userID, category: .itPassport), userID: userID
            )
        }
        reviewPaywallRequested = true
        showSubFlag = true
    }

    private func handleSubscriptionDismiss() {
        guard reviewPaywallRequested else { return }
        let shouldResumeITReview = isFreeReviewPreview
        let shouldStartMistakeRetry = pendingMistakeRetryAfterPurchase
        let continuationUserID = reviewContinuation?.userID
        reviewPaywallRequested = false
        pendingMistakeRetryAfterPurchase = false

        Task { @MainActor in
            await appState.refreshSubscriptionState()
            guard continuationUserID == nil || continuationUserID == authManager.currentUserId else { return }
            if shouldStartMistakeRetry && appState.isSubscribed && canRetryMistakes {
                // 購入したら、そのまま今回の不正解の解き直しを始める
                isPresentingMistakeRetry = true
                return
            }
            guard shouldResumeITReview,
                  appState.isSubscribed,
                  remainingITReviewCount > 0 else { return }
            isPresentingRemainingITReview = true
        }
    }

    private func logReviewPreviewCompletionIfNeeded() {
        guard isFreeReviewPreview, !hasLoggedReviewPreviewComplete else { return }
        hasLoggedReviewPreviewComplete = true
        ReviewAnalytics.logReviewPreviewComplete(
            answeredCount: results.count,
            correctCount: correctAnswersCount,
            remainingCount: remainingITReviewCount
        )
    }

    private var rewardedCoinBonusAmount: Int {
        playerMoney * authManager.rewardFlag
    }

    private var rewardedCoinBonusCard: some View {
        let canTap = !hasClaimedRewardedCoinBonus && !quizResultRewardAd.isPresenting
            && resultUserID != nil && resultUserID == authManager.currentUserId
            && connectivity.isConnected && (quizResultRewardAd.isLoaded || quizResultRewardAd.loadFailed)
        let accent = hasClaimedRewardedCoinBonus ? ResultPalette.correctText : ResultPalette.dynamic("B94C00", "FFB36A")
        return Button(action: handleRewardedCoinBonus) {
            ResultActionLabel(
                icon: hasClaimedRewardedCoinBonus ? "checkmark.circle.fill" : "play.rectangle.fill",
                iconColor: accent, title: rewardedCoinBonusButtonTitle,
                detail: Text("+\(rewardedCoinBonusAmount)コイン"), chevron: canTap ? "chevron.right" : nil
            )
            .foregroundStyle(accent)
            .background(ResultPalette.card, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(!canTap)
        .accessibilityIdentifier("result.doubleCoins")
    }

    private var rewardedCoinBonusButtonTitle: String {
        if hasClaimedRewardedCoinBonus { return "コイン獲得済み" }
        if !connectivity.isConnected { return "オフライン" }
        if quizResultRewardAd.loadFailed { return "広告を再読み込み" }
        return quizResultRewardAd.isLoaded ? "広告でコイン2倍" : "広告を準備中"
    }

    private func handleRewardedCoinBonus() {
        guard rewardedCoinBonusAmount > 0, !hasClaimedRewardedCoinBonus else { return }
        guard let userID = resultUserID, authManager.currentUserId == userID else { return }
        generateHapticFeedback()

        if quizResultRewardAd.loadFailed {
            quizResultRewardAd.retryPreloading()
            return
        }

        quizResultRewardAd.present(from: adViewControllerRepresentable.viewController) {
            DispatchQueue.main.async {
                let receiptID = self.quizSessionID ?? UUID().uuidString
                guard !self.hasClaimedRewardedCoinBonus, self.authManager.currentUserId == userID,
                      let bonus = ProgressionReward(id: "exercise-ad-" + receiptID, userID: userID,
                                                    experience: 0, coins: self.rewardedCoinBonusAmount),
                      ProgressionRewardOutbox.enqueue(bonus) else { return }
                self.hasClaimedRewardedCoinBonus = true
                self.showRewardedCoinAlert = true
            }
        }
    }
    
    private var timeAttackSummary: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "stopwatch.fill")
                    .font(.title2)
                    .foregroundColor(.orange)
                Text("タイムアタック結果")
                    .font(.title2)
                    .fontWeight(.semibold)
            }
            
            Text(formatDuration(elapsedTime))
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            
            HStack(spacing: 20) {
                resultActionButton(title: "解説を見る", systemImage: "book.fill") {
                    generateHapticFeedback()
                    withAnimation(.spring()) {
                        isHidden.toggle()
                    }
                }
                
                resultActionButton(title: "ランキング", systemImage: "chart.bar.fill") {
                    generateHapticFeedback()
                    // ランキング機能の実装
                }
            }
        }
    }
    
    // MARK: - Results Content
    private var resultsContent: some View {
        VStack {
            LazyVStack(spacing: 12) {
                ForEach(results.indices, id: \.self) { index in
                    resultCard(for: results[index], index: index)
                }
            }
            .padding(.horizontal)
            .padding(.top, 16)
        }
        .opacity(elapsedTime != 0 ? (isHidden ? 1 : 0) : 1)
    }
    
    private func resultCard(for result: QuizResult, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // ヘッダー
            HStack {
                // 正解/不正解アイコン
                Image(systemName: result.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title2)
                    .foregroundColor(result.isCorrect ? .green : .red)
                
                Text("問題 \(index + 1)")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Spacer()
                
                // 正解/不正解ラベル
                Text(result.isCorrect ? "正解" : "不正解")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(result.isCorrect ? Color.green.opacity(0.2) : Color.red.opacity(0.2))
                    )
                    .foregroundColor(result.isCorrect ? .green : .red)
            }
            
            // 問題文
            Text(result.question)
                .font(.body)
                .foregroundColor(.primary)
                .lineLimit(nil)
            
            // 回答部分
            VStack(alignment: .leading, spacing: 8) {
                answerRow(title: "あなたの回答", answer: result.userAnswer,
                         isCorrect: result.isCorrect, isUserAnswer: true)
                answerRow(title: "正解", answer: result.correctAnswer,
                         isCorrect: true, isUserAnswer: false)
            }
            
            // 解説
            if !result.explanation.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "lightbulb.fill")
                            .font(.caption)
                            .foregroundColor(.orange)
                        Text("解説")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    
                    Text(result.explanation)
                        .font(.body)
                        .foregroundColor(.secondary)
                        .lineLimit(nil)
                }
                .padding(.top, 4)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
        )
    }
    
    private func answerRow(title: String, answer: String, isCorrect: Bool, isUserAnswer: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 80, alignment: .leading)
            
            Text(answer)
                .font(.body)
                .foregroundColor(isUserAnswer ? (isCorrect ? .green : .red) : .primary)
                .fontWeight(isUserAnswer ? .medium : .regular)
                .lineLimit(nil)
            
            Spacer()
        }
    }
    
    // MARK: - Helper Views
    private func resultActionButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                Text(title)
                    .font(.system(size: 14, weight: .medium))
            }
            .foregroundColor(.white)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.accentColor)
            )
        }
    }
    
    // MARK: - Modal Overlays
    @ViewBuilder
    private var modalOverlays: some View {
        if showLevelUpModal {
            LevelUpModalView(showLevelUpModal: $showLevelUpModal, previousLevel: levelBeforeLevelUp, authManager: authManager)
        }
        if answer30flag {
            ModalTittleView(showLevelUpModal: $answer30flag, authManager: authManager, tittleNumber: .constant(30))
        }
        if answer50flag {
            ModalTittleView(showLevelUpModal: $answer50flag, authManager: authManager, tittleNumber: .constant(50))
        }
        if answer100flag {
            ModalTittleView(showLevelUpModal: $answer100flag, authManager: authManager, tittleNumber: .constant(100))
        }
        if level3flag {
            ModalTittleView(showLevelUpModal: $level3flag, authManager: authManager, tittleNumber: .constant(3))
        }
        if level5flag {
            ModalTittleView(showLevelUpModal: $level5flag, authManager: authManager, tittleNumber: .constant(5))
        }
        if level10flag {
            ModalTittleView(showLevelUpModal: $level10flag, authManager: authManager, tittleNumber: .constant(10))
        }
        if goburinflag {
            ModalTittleView(showLevelUpModal: $goburinflag, authManager: authManager, tittleNumber: .constant(44))
        }
        if kaijyuflag {
            ModalTittleView(showLevelUpModal: $kaijyuflag, authManager: authManager, tittleNumber: .constant(55))
        }
        if shinjyuflag {
            ModalTittleView(showLevelUpModal: $shinjyuflag, authManager: authManager, tittleNumber: .constant(66))
        }
        
        NavigationLink("", destination: ContentView().navigationBarBackButtonHidden(true), isActive: $isContentView)
    }
    
    // MARK: - Helper Functions
    func formatDuration(_ duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .positional
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.zeroFormattingBehavior = .pad
        return formatter.string(from: duration) ?? ""
    }

    private func prepareInterstitialOpportunity() {
        if !hasRecordedAdLearningSet {
            InterstitialOpportunityCoordinator.shared.recordLearningSetCompleted()
            hasRecordedAdLearningSet = true
        }

        guard !hasRequestedInterstitial else { return }
        hasRequestedInterstitial = true

        let coordinator = InterstitialOpportunityCoordinator.shared
        let eligibilityDecision = coordinator.decision(
            subscriptionStateResolved: appState.hasResolvedSubscriptionState,
            isSubscribed: appState.isSubscribed,
            isConnected: connectivity.isConnected,
            isAdReady: true,
            exclusionReason: interstitialExclusionReason
        )

        guard eligibilityDecision.shouldShow else {
            coordinator.recordOpportunity(
                eligibilityDecision,
                surface: "normal_result",
                action: "result_appear",
                didShow: false
            )
            return
        }

        interstitial.preloadIfNeeded { isLoaded in
            DispatchQueue.main.async {
                let decision = coordinator.decision(
                    subscriptionStateResolved: appState.hasResolvedSubscriptionState,
                    isSubscribed: appState.isSubscribed,
                    isConnected: connectivity.isConnected,
                    isAdReady: isLoaded && interstitial.isReady,
                    exclusionReason: interstitialExclusionReason
                )

                guard decision.shouldShow else {
                    coordinator.recordOpportunity(
                        decision,
                        surface: "normal_result",
                        action: "result_appear",
                        didShow: false
                    )
                    return
                }

                let didPresent = interstitial.presentInterstitial(
                    from: adViewControllerRepresentable.viewController
                ) { didShow in
                    DispatchQueue.main.async {
                        coordinator.recordOpportunity(
                            decision,
                            surface: "normal_result",
                            action: "result_appear",
                            didShow: didShow
                        )
                        if didShow {
                            showAdFreeMessage()
                        }
                    }
                }

                if !didPresent {
                    coordinator.recordOpportunity(
                        decision,
                        surface: "normal_result",
                        action: "result_appear",
                        didShow: false
                    )
                }
            }
        }
    }

    private func logGrowthCompletionIfNeeded() {
        guard !hasLoggedGrowthCompletion else { return }
        hasLoggedGrowthCompletion = true
        if isInitialDiagnostic {
            InitialLearningTour.shared.skipAutomaticPresentation()
            // 名前登録の要否はホームに引き継ぎ、登録完了または後回しの操作で解除する。
            let userID = authManager.currentUserId
            if let userID {
                InitialPracticeContent.saveMissingReviewQuestions(topics: initialIncorrectTopics, userID: userID)
            }
            let owner = userID ?? InitialLearningPlanStore.localGuestID
            let isFirstCompletion = InitialLearningPlanStore.load(userID: owner) == nil
            let plan = InitialLearningPlanStore.recordCompletion(
                userID: owner, incorrectCount: results.count - correctAnswersCount, incorrectTopics: initialIncorrectTopics
            )
            if isFirstCompletion, results.count == InitialPracticeContent.questions.count, let plan {
                let missed = results.first { !$0.isCorrect }
                let question = InitialPracticeContent.questions.first { $0.question == missed?.question }
                OtomoWeekExperiment.shared.enroll(userID: owner, completedAt: plan.completedAt,
                    initialMistake: question, initialHadMistakes: missed != nil)
            }
        }
        GrowthAnalytics.logLearningSetComplete(
            quizLevel: quizLevel,
            answeredCount: results.count,
            correctCount: correctAnswersCount,
            isInitialDiagnostic: isInitialDiagnostic,
            learningContext: learningContext
        )
    }

    private func handleResultExit(action _: String) {
        guard !isHandlingResultExit else { return }
        isHandlingResultExit = true
        shouldRequestReviewAfterCelebration = false
        finishResultExit()
    }

    private var initialLearningPlan: InitialLearningPlan {
        InitialLearningPlanStore.load(userID: authManager.currentUserId ?? InitialLearningPlanStore.localGuestID)
            ?? InitialLearningPlanStore.load(userID: InitialLearningPlanStore.localGuestID)
            ?? InitialLearningPlan(completedAt: Date(), incorrectCount: results.count - correctAnswersCount,
                                   incorrectTopics: initialIncorrectTopics)
    }

    private var initialIncorrectTopics: [String] {
        let incorrectQuestions = Set(results.filter { !$0.isCorrect }.map(\.question))
        return zip(InitialPracticeContent.questions, InitialPracticeContent.reviewTopics).compactMap { question, topic in
            incorrectQuestions.contains(question.question) ? topic : nil
        }
    }

    private var interstitialExclusionReason: String? {
        if isShowingResultLesson { return "lesson_review" }
        if isFreeReviewPreview {
            return "free_review_preview"
        }
        if isInitialDiagnostic {
            return "initial_diagnostic"
        }
        if showSubFlag {
            return "paywall_presented"
        }
        return learningContext?.interstitialExclusionReason
    }

    private func showAdFreeMessage() {
        withAnimation(.easeOut(duration: 0.2)) {
            showAdFreeUpsellToast = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) {
            withAnimation(.easeOut(duration: 0.2)) {
                showAdFreeUpsellToast = false
            }
        }
    }

    private func finishResultExit() {
        audioManager.playCancelSound()
        isPresenting = false
    }
    
    private func presentPendingLevelUp() {
        guard isPresenting, !isPresentingMistakeRetry, !showSubFlag else { return }
        guard !isInitialDiagnostic, let event = authManager.consumeLevelUpEvent() else { return }
        levelBeforeLevelUp = event.previousLevel
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            guard isPresenting, !isHandlingResultExit else { return }
            showLevelUpModal = true
        }
    }

    private func setupOnAppear() {
        guard connectivity.isConnected,
              authManager.currentUserId != nil else { return }

        authManager.fetchUserStory()
        
        // タイトル獲得処理
        if isCleared {
            checkBossTitles()
        }
        
        // レベルとタイトル処理
        authManager.fetchUserExperienceAndLevel()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            checkLevelTitles()
            checkAnswerTitles()
        }
    }

    private func prepareReviewRequestIfNeeded() {
        guard !isInitialDiagnostic, !hasRecordedReviewCompletion else { return }

        hasRecordedReviewCompletion = true
        shouldRequestReviewAfterCelebration = ReviewRequestManager.shared.recordQuizCompletion(
            source: .normalClear, correctCount: correctAnswersCount,
            questionCount: results.count, didCompleteGoal: isCleared
        )
    }

    private var canPresentReviewRequest: Bool {
        isPresenting
        && !isHandlingResultExit
        && !isShowingResultLesson
        && !showModal
        && !showLevelUpModal
        && !showTittleModal
        && !showMemoView
        && !showSubFlag
        && !isPresentingMistakeRetry
        && !isPresentingRemainingITReview
        && !level3flag
        && !level5flag
        && !level10flag
        && !answer30flag
        && !answer50flag
        && !answer100flag
        && !goburinflag
        && !kaijyuflag
        && !shinjyuflag
        && !showRewardedCoinAlert
        && !quizResultRewardAd.isPresenting
        && !interstitial.isLoading
        && !interstitial.isPresenting
    }
    
    private func checkBossTitles() {
        guard let userID = resultUserID, authManager.currentUserId == userID else { return }
        if quizBossLevel == .goburin {
            authManager.checkTitles(userId: userID, title: "ゴブリン") { exists in
                if !exists && authManager.currentUserId == userID {
                    goburinflag = true
                    authManager.saveTitleForUser(userId: userID, title: "ゴブリン")
                }
            }
        }
        if quizBossLevel == .kaijyu {
            authManager.checkTitles(userId: userID, title: "ガルーラ") { exists in
                if !exists && authManager.currentUserId == userID {
                    kaijyuflag = true
                    authManager.saveTitleForUser(userId: userID, title: "ガルーラ")
                }
            }
        }
        if quizBossLevel == .shinjyu {
            authManager.checkTitles(userId: userID, title: "ルーン") { exists in
                if !exists && authManager.currentUserId == userID {
                    shinjyuflag = true
                    authManager.saveTitleForUser(userId: userID, title: "ルーン")
                }
            }
        }
    }
    
    private func checkLevelTitles() {
        guard let userID = resultUserID, authManager.currentUserId == userID else { return }
        if authManager.level > 2 {
            authManager.checkTitles(userId: userID, title: "レベル３") { exists in
                if !exists && authManager.currentUserId == userID {
                    level3flag = true
                    authManager.saveTitleForUser(userId: userID, title: "レベル３")
                }
            }
        }
        if authManager.level > 4 {
            authManager.checkTitles(userId: userID, title: "レベル５") { exists in
                if !exists && authManager.currentUserId == userID {
                    level5flag = true
                    authManager.saveTitleForUser(userId: userID, title: "レベル５")
                }
            }
        }
        if authManager.level > 9 {
            authManager.checkTitles(userId: userID, title: "レベル１０") { exists in
                if !exists && authManager.currentUserId == userID {
                    level10flag = true
                    authManager.saveTitleForUser(userId: userID, title: "レベル１０")
                }
            }
        }
    }
    
    private func checkAnswerTitles() {
        guard let userID = resultUserID, authManager.currentUserId == userID else { return }
        authManager.fetchTotalAnswersData(userId: userID) { (_, totalAnswers) in
            guard authManager.currentUserId == userID else { return }
            if totalAnswers > 30 {
                authManager.checkTitles(userId: userID, title: "回答数３０") { exists in
                    if !exists && authManager.currentUserId == userID {
                        answer30flag = true
                        authManager.saveTitleForUser(userId: userID, title: "回答数３０")
                    }
                }
            }
            if totalAnswers > 50 {
                authManager.checkTitles(userId: userID, title: "回答数５０") { exists in
                    if !exists && authManager.currentUserId == userID {
                        answer50flag = true
                        authManager.saveTitleForUser(userId: userID, title: "回答数５０")
                    }
                }
            }
            if totalAnswers > 100 {
                authManager.checkTitles(userId: userID, title: "回答数１００") { exists in
                    if !exists && authManager.currentUserId == userID {
                        answer100flag = true
                        authManager.saveTitleForUser(userId: userID, title: "回答数１００")
                    }
                }
            }
        }
    }
    
}

// MARK: - Enhanced Modal Views
struct ExperienceModalView: View {
    @Binding var showModal: Bool
    var addedExperience: Int
    var addedMoney: Int
    var itemRewards: [InventoryReward] = []
    var isCleared: Bool? = nil
    @ObservedObject var authManager: AuthManager
    var rewardMultiplier: Int? = nil
    var otomoAward: OtomoExperienceAward? = nil
    var quizSessionID: String? = nil
    @State private var pendingReward: ProgressionReward?

    private let audioManager = AudioManager.shared

    private var displaysClear: Bool { isCleared ?? (addedExperience != 5) }

    private var rewardID: String? { quizSessionID.map { "quiz-" + $0 } }

    private var experienceChange: QuizRewardExperienceChange? {
        authManager.recentQuizRewardChanges.last { $0.id == rewardID }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.33)
                .ignoresSafeArea()
                .onTapGesture(perform: dismissModal)
                .accessibilityHidden(true)

            ViewThatFits(in: .vertical) {
                rewardCard.fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    rewardCard.frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .onAppear {
            if let rewardID, let userID = authManager.currentUserId, experienceChange == nil {
                pendingReward = ProgressionRewardOutbox.pending(userID: userID).first { $0.id == rewardID }
            }
            authManager.fetchUserFlag()
            authManager.fetchUserExperienceAndLevel()
            if displaysClear {
                audioManager.playGameClearSound()
            } else {
                audioManager.playGameOverSound()
            }
        }
    }

    private var rewardCard: some View {
        let change = experienceChange
        let multiplier = rewardMultiplier ?? authManager.rewardFlag
        let savedPlayer = change.flatMap { change in
            change.currentExperience.map { ResultExperienceProgress.player(level: change.level, experience: $0) }
        }
        let player = savedPlayer ?? .player(level: authManager.level, experience: authManager.experience)
        let previousPlayer = change.flatMap { change in
            change.previousExperience.map { ResultExperienceProgress.player(level: change.previousLevel, experience: $0) }
        }
        let otomo = otomoAward.map { award in
            let current = change?.currentOtomoExperience ?? ownedExperience(for: award.name)
            let gain = change.flatMap { change in
                change.previousOtomoExperience.flatMap { previous in
                    change.currentOtomoExperience.map { $0 - previous }
                }
            } ?? award.experience
            return ResultOtomoReward(
                name: award.name, gain: gain,
                progress: current.map(ResultExperienceProgress.otomo),
                previousProgress: change?.previousOtomoExperience.map(ResultExperienceProgress.otomo)
            )
        }

        return ResultRewardCard(
            victory: displaysClear,
            playerGain: change?.experience ?? pendingReward?.experience ?? addedExperience * multiplier,
            player: player,
            previousPlayer: previousPlayer,
            otomo: otomo,
            coins: change?.coins ?? pendingReward?.coins ?? addedMoney * multiplier,
            items: itemRewards,
            isPending: pendingReward != nil && change == nil,
            onContinue: dismissModal
        )
    }

    private func ownedExperience(for name: String) -> Int? {
        let roster = authManager.avatars + (authManager.cachedOwnedAvatars ?? [])
        return roster.filter { $0.name == name }.map { $0.normalizedOtomoExperience }.max()
    }

    private func dismissModal() {
        generateHapticFeedback()
        audioManager.playCancelSound()
        showModal = false
    }
}

struct LevelUpModalView: View {
    @Binding var showLevelUpModal: Bool
    /// 上がる前のレベル。不明なときは1レベル分として表示する
    var previousLevel: Int? = nil
    @State private var showBackground = false
    @State private var showCard = false
    @State private var showMedal = false
    @State private var visibleRows = 0
    @State private var expProgress: Double = 0
    @State private var showButton = false
    @State private var confettiParticles: [LevelUpConfetti] = []
    @ObservedObject var authManager: AuthManager
    @ObservedObject var audioManager = AudioManager.shared

    var body: some View {
        ZStack {
            // 背景
            Color(red: 18 / 255, green: 16 / 255, blue: 34 / 255)
                .opacity(showBackground ? 0.62 : 0)
                .ignoresSafeArea()
                .onTapGesture { }

            // コンフェティ
            ForEach(confettiParticles) { p in
                RoundedRectangle(cornerRadius: 2)
                    .fill(p.color)
                    .frame(width: p.width, height: p.height)
                    .rotationEffect(.degrees(p.rotation))
                    .offset(x: p.x, y: p.y)
                    .opacity(p.opacity)
            }
            .allowsHitTesting(false)

            if showCard {
                LevelUpRewardCard(
                    level: authManager.level,
                    previousLevel: previousLevel ?? authManager.level - 1,
                    experience: authManager.experience,
                    showsMedal: showMedal,
                    visibleRows: visibleRows,
                    expProgress: expProgress,
                    showsButton: showButton,
                    onClose: dismissModal
                )
                .padding(.horizontal, 24)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .onAppear {
            authManager.fetchUserExperienceAndLevel()
            audioManager.playLevelUpSound()
            playSequence()
        }
    }

    private func playSequence() {
        // 背景
        withAnimation(.easeOut(duration: 0.3)) {
            showBackground = true
        }

        // カード
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                showCard = true
            }
        }

        // メダル
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.45)) {
                showMedal = true
            }
        }

        // コンフェティ
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            spawnConfetti()
        }

        // 報酬の行を 0.08 秒ずつ
        for row in 1...2 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + Double(row - 1) * 0.08) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    visibleRows = row
                }
            }
        }

        // EXP バー
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            withAnimation(.easeOut(duration: 0.6)) {
                expProgress = 1
            }
        }

        // ボタン
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                showButton = true
            }
        }
    }

    private func spawnConfetti() {
        let colors: [Color] = [.yellow, .orange, .red, .pink, .purple, .cyan]
        for i in 0..<25 {
            var piece = LevelUpConfetti(
                x: CGFloat.random(in: -180...180),
                y: -400,
                width: CGFloat.random(in: 4...8),
                height: CGFloat.random(in: 10...18),
                color: colors.randomElement()!,
                rotation: 0,
                opacity: 1.0
            )
            let delay = Double(i) * 0.025
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.easeIn(duration: Double.random(in: 1.5...3.0))) {
                    piece.y = 500
                    piece.x += CGFloat.random(in: -30...30)
                    piece.rotation = Double.random(in: 360...720)
                    piece.opacity = 0
                }
                confettiParticles.append(piece)
            }
        }
    }

    private func dismissModal() {
        generateHapticFeedback()
        audioManager.playCancelSound()
        withAnimation(.easeOut(duration: 0.2)) {
            showCard = false
            showBackground = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            showLevelUpModal = false
        }
    }
}

extension QuizLevel {
    /// 結果画面の「不正解を解き直す」で使う誤答復習モード。EXP・コインは誤答復習と同じく付与しない。
    /// 資格に属さない問題（.general）は保存先の復習モードがないので解き直しを出さない。
    var mistakeRetryLevel: QuizLevel? {
        switch localReviewCategory {
        case .itPassport: return .incorrectITAnswer
        case .fundamentalInformation: return .incorrectInfoAnswer
        case .appliedInformation: return .incorrectAppliedAnswer
        case .embeddedSystems: return .incorrectESAnswer
        case .itStrategist: return .incorrectITStrategyAnswer
        case .securityManagement: return .incorrectSGAnswer
        case .securitySpecialist: return .incorrectSCAnswer
        case .networkSpecialist: return .incorrectNWAnswer
        case .databaseSpecialist: return .incorrectDBAnswer
        case .general: return nil
        }
    }
}

struct LevelUpConfetti: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat
    var color: Color
    var rotation: Double
    var opacity: Double
}

// MARK: - Preview
struct QuizResultView_Previews: PreviewProvider {
    @State static var isPresenting = false
    @State static var navigateToQuizResultView = false

    static var previews: some View {
        let dummyResults = [
            QuizResult(question: "SwiftUIでレイアウトを作成する際に使用する基本的なコンテナビューは？", userAnswer: "VStack", correctAnswer: "VStack", explanation: "VStackは垂直方向にビューを配置するためのコンテナビューです。", isCorrect: true),
            QuizResult(question: "iOSアプリ開発で使用される主要なプログラミング言語は？", userAnswer: "Java", correctAnswer: "Swift", explanation: "Swiftは、Appleが開発したiOSアプリ開発用のプログラミング言語です。", isCorrect: false),
            QuizResult(question: "Xcodeとは何ですか？", userAnswer: "IDE", correctAnswer: "IDE", explanation: "Xcode（統合開発環境）は、Appleのプラットフォームでのソフトウェアアプリケーション開発用の統合開発環境です。", isCorrect: true)
        ]
        let authManager = AuthManager()

        QuizResultView(
            results: dummyResults,
            authManager: authManager,
            isPresenting: $isPresenting,
            navigateToQuizResultView: $navigateToQuizResultView,
            playerExperience: 25,
            playerMoney: 15,
            elapsedTime: 0,
            quizBossLevel: .none,
            quizLevel: .beginner,
            interstitial: Interstitial()
        )
        .environmentObject(AppState())
        .environmentObject(ConnectivityMonitor.shared)
    }
}

extension InitialPracticeContent {
    @MainActor @discardableResult
    static func saveMissingReviewQuestions(topics: [String], userID: String) -> Bool {
        guard !topics.isEmpty else { return true }
        let saved = Set(LocalIncorrectAnswerStore.questions(userId: userID, category: .itPassport).map(\.dailyReviewKey))
        for (question, topic) in zip(questions, reviewTopics)
            where topics.contains(topic) && !saved.contains(question.dailyReviewKey) {
            let result = LocalIncorrectAnswerStore.save(
                IncorrectAnswer(userId: userID, quizQuestion: question.question, choices: question.choices,
                                correctAnswerIndex: question.correctAnswerIndex, explanation: question.explanation,
                                sourceQuizLevel: QuizLevel.itBasic.description),
                quizLevel: .itBasic
            )
            guard result.succeeded else { return false }
        }
        return true
    }
}
