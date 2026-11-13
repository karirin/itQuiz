//
//  StoryQuizResultView.swift
//  it
//
//  Created by Apple on 2024/11/17.
//

import SwiftUI
import StoreKit

struct StoryQuizResultView: View {
    let quizLevel: QuizLevel
    @State private var showModal = false
    @State private var showLevelUpModal = false
    @State private var showTittleModal = false
    @State private var showMemoView = false
    @State private var currentMemo = ""
    @State private var selectedQuestion = ""
    @ObservedObject var authManager: AuthManager
    @ObservedObject var audioManager = AudioManager.shared
    @State private var playerExperience: Int
    @State private var playerMoney: Int
    @State private var itemRewards: [InventoryReward]
    @State private var isContentView: Bool = false
    var elapsedTime: TimeInterval
    @State var results: [QuizResult]
    @State private var isShow: Bool = true
    @State private var flag: Bool = false
    @State private var showSubFlag: Bool = false
    @State private var level3flag: Bool = false
    @State private var level5flag: Bool = false
    @State private var level10flag: Bool = false
    @State private var answer30flag: Bool = false
    @State private var answer50flag: Bool = false
    @State private var answer100flag: Bool = false
    @State private var rankUpFlag: Bool = false
    @State private var rankDownFlag: Bool = false
    @EnvironmentObject var appState: AppState
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @Binding var isPresenting: Bool
    @Binding var navigateToQuizResultView: Bool
    @ObservedObject var interstitial: Interstitial
    @ObservedObject private var quizResultRewardAd = QuizResultRewardAd.shared
    @State private var hasClaimedRewardedCoinBonus = false
    @State private var showRewardedCoinAlert = false
    @State private var shouldRequestReviewAfterCelebration = false
    @State private var hasRecordedReviewCompletion = false
    @State private var hasShownExperienceModal = false
    @Environment(\.presentationMode) var presentationMode
    private let adViewControllerRepresentable = AdViewControllerRepresentable()
    @Binding var victoryFlag: Bool
    @Binding var isUserStoryFlag: Bool
    @ObservedObject var viewModel: PositionViewModel
    @State private var hasRecordedDungeonSummary = false
    @State private var reviewPaywallRequested = false
    @State private var hasRecordedAdLearningSet = false
    @State private var hasRequestedInterstitial = false
    @State private var isHandlingResultExit = false
    @State private var hasSettledBattle = false
    @State private var isSettlingBattle = false
    @State private var settlementError: String?
    @State private var settlementID: String
    @State private var battleStartPosition: Int
    @State private var battleUserID: String?
    @State private var showAdFreeUpsellToast = false
    private let sourceQuestions: [QuizQuestion]
    private let otomoAward: OtomoExperienceAward?
    @State private var isPresentingMistakeRetry = false
    @State private var pendingMistakeRetryAfterPurchase = false
    @State private var shouldExitAfterMistakeRetry = false
    @State private var levelBeforeLevelUp: Int?

    init(results: [QuizResult], authManager: AuthManager, isPresenting: Binding<Bool>, navigateToQuizResultView: Binding<Bool>, playerExperience: Int, playerMoney: Int, itemRewards: [InventoryReward], elapsedTime: TimeInterval, quizLevel: QuizLevel, victoryFlag: Binding<Bool>, isUserStoryFlag: Binding<Bool>, viewModel: PositionViewModel, interstitial: Interstitial, sourceQuestions: [QuizQuestion] = [], battleID: String = UUID().uuidString, battleUserID: String? = nil, battleStartPosition: Int? = nil, rewardMultiplier: Int? = nil, otomoAward: OtomoExperienceAward? = nil) {
        _results = State(initialValue: results)
        self.authManager = authManager
        self.interstitial = interstitial
        _isPresenting = isPresenting
        _navigateToQuizResultView = navigateToQuizResultView
        let multiplier = rewardMultiplier ?? (victoryFlag.wrappedValue ? max(authManager.rewardFlag, 1) : 1)
        _playerExperience = State(initialValue: playerExperience * multiplier)
        _playerMoney = State(initialValue: playerMoney * multiplier)
        _itemRewards = State(initialValue: itemRewards)
        self.elapsedTime = elapsedTime
        self.quizLevel = quizLevel
        _victoryFlag = victoryFlag
        _isUserStoryFlag = isUserStoryFlag
        self.viewModel = viewModel
        self.sourceQuestions = sourceQuestions
        self.otomoAward = otomoAward
        _settlementID = State(initialValue: battleID)
        _battleStartPosition = State(initialValue: battleStartPosition ?? viewModel.userPosition)
        _battleUserID = State(initialValue: battleUserID ?? authManager.currentUserId)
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
            resultScreen
            .background {
                if appState.shouldShowAds {
                    adViewControllerRepresentable
                        .frame(width: .zero, height: .zero)
                }
            }
            
            // モーダル類
            modalOverlays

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
        .interactiveSwipeBackEnabled(onBack: { handleResultExit(action: "swipe_back") })
        .fullScreenCover(isPresented: $showSubFlag, onDismiss: handleSubscriptionDismiss) {
            PreView(
                audioManager: audioManager,
                source: reviewPaywallRequested
                    ? .review(incorrectCount: reviewPaywallIncorrectCount)
                    : .result,
                onPurchaseSuccess: reviewPaywallRequested ? {} : nil
            )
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
        .overlay {
            if isSettlingBattle {
                ZStack {
                    Color.black.opacity(0.3).ignoresSafeArea()
                    ProgressView("進行状況を保存中…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .interactiveDismissDisabled(isSettlingBattle)
        .alert("進行状況を保存できませんでした", isPresented: Binding(
            get: { settlementError != nil }, set: { if !$0 { settlementError = nil } }
        )) {
            Button("もう一度保存") { finishResultExit() }
            Button("結果に戻る", role: .cancel) {}
        } message: { Text(settlementError ?? "") }
        .onChange(of: authManager.levelUpEvent) { _ in
            presentPendingLevelUp()
        }
        .onChange(of: authManager.rankUp) { newValue in
            if newValue {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    rankUpFlag = true
                    audioManager.playLevelUpSound()
                }
            }
        }
        .onChange(of: authManager.rankDown) { newValue in
            if newValue {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    rankDownFlag = true
                    audioManager.playLevelUpSound()
                }
            }
        }
        .onAppear {
            presentPendingLevelUp()
            prepareReviewRequestIfNeeded()
            prepareInterstitialOpportunity()
            setupOnAppear()
            if !hasRecordedDungeonSummary {
                viewModel.recordBattleSession(
                    accuracy: accuracyPercentage,
                    maxConsecutiveCorrect: maxConsecutiveCorrect(),
                    correctCount: correctAnswersCount,
                    totalCount: results.count,
                    victory: victoryFlag
                )
                if victoryFlag {
                    authManager.recordStoryCompleted(isBoss: viewModel.monsterName.hasPrefix("ボス"))
                }
                hasRecordedDungeonSummary = true
            }
            // モーダルを少し遅れて表示
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                showModal = true
            }
        }
        .quizResultRewardPreloading(isEnabled:
            !isUserStoryFlag && !hasClaimedRewardedCoinBonus && !isHandlingResultExit
                && connectivity.isConnected && appState.shouldShowAds
        )
        .onChange(of: showModal) { isShowing in
            if isShowing { hasShownExperienceModal = true }
        }
        .achievementReviewRequest(
            isEligible: $shouldRequestReviewAfterCelebration,
            canPresent: hasShownExperienceModal && canPresentReviewRequest,
            source: .storyVictory
        )
        .alert("コイン獲得！", isPresented: $showRewardedCoinAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("追加で\(rewardedCoinBonusAmount)コインを獲得しました。")
        }
    }
    
    // MARK: - Result report
    private var resultScreen: some View {
        VStack(spacing: 0) {
            ResultNavigationBar(
                title: "ダンジョン・結果",
                correctCount: correctAnswersCount,
                totalCount: results.count,
                onBack: { handleResultExit(action: "back_button") }
            )
            ScrollView {
                ResultReportContent(
                    results: results,
                    duration: elapsedTime,
                    experience: playerExperience,
                    coins: playerMoney
                ) {
                    if let otomoAward { OtomoExperienceResultCard(award: otomoAward) }
                    battleRewardsCard
                    if shouldShowReviewUpsell {
                        ResultReviewUpsellCard(
                            incorrectCount: incorrectAnswersCount,
                            action: handleMistakeRetry
                        )
                    }
                    if appState.shouldShowAds {
                        if !isUserStoryFlag { rewardedCoinBonusCard }
                        ResultPremiumPlanCard {
                            reviewPaywallRequested = false
                            showSubFlag = true
                            audioManager.playSound()
                        }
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

    private var battleRewardsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(victoryFlag ? "勝利" : "敗北", systemImage: victoryFlag ? "trophy.fill" : "shield.slash.fill")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundColor(victoryFlag ? ResultPalette.coinText : ResultPalette.incorrectText)
            if !itemRewards.isEmpty {
                Text("獲得アイテム")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(itemRewards.enumerated()), id: \.offset) { entry in
                            let reward = entry.element
                            HStack(spacing: 8) {
                                InventoryItemArtworkView(type: reward.type, width: 34, height: 34, cornerRadius: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(reward.type.shortName)
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("x\(reward.amount)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(10)
                            .background(ResultPalette.track, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ResultPalette.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var resultActionBar: some View {
        let back = ResultBarButton(title: "ダンジョンへ") {
            handleResultExit(action: "dungeon_button")
        }
        return ResultActionBar(
            secondary: canRetryMistakes ? back : nil,
            primary: canRetryMistakes ? mistakeRetryButton : back,
            onHome: nil
        )
    }

    /// 回答済みの誤答だけを元の問題データに対応付ける。未出題の問題は含めない。
    private var retryQuestions: [QuizQuestion] {
        results.filter { !$0.isCorrect }.compactMap { result in
            sourceQuestions.first {
                $0.question == result.question
                && $0.explanation == result.explanation
                && $0.choices.indices.contains($0.correctAnswerIndex)
                && $0.choices[$0.correctAnswerIndex] == result.correctAnswer
            }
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
        !retryQuestions.isEmpty && quizLevel.mistakeRetryLevel != nil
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

    /// 解き直しを終えたら戦闘を一度だけ精算してダンジョンに戻る。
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
        settleBattleIfNeeded()
    }

    private var incorrectAnswersCount: Int {
        results.filter { !$0.isCorrect }.count
    }

    private var isReviewQuiz: Bool {
        switch quizLevel {
        case .incorrectAnswer, .incorrectITAnswer, .incorrectInfoAnswer,
             .incorrectAppliedAnswer, .incorrectESAnswer, .incorrectITStrategyAnswer:
            return true
        default:
            return false
        }
    }

    private var shouldShowReviewUpsell: Bool {
        appState.shouldShowAds && !isReviewQuiz && canRetryMistakes
    }

    private var reviewPaywallIncorrectCount: Int {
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

    private func presentReviewPaywall() {
        generateHapticFeedback()
        audioManager.playSound()
        reviewPaywallRequested = true
        showSubFlag = true
    }

    private func handleSubscriptionDismiss() {
        let shouldStartMistakeRetry = pendingMistakeRetryAfterPurchase
        reviewPaywallRequested = false
        pendingMistakeRetryAfterPurchase = false
        Task { @MainActor in
            await appState.refreshSubscriptionState()
            if shouldStartMistakeRetry && appState.isSubscribed && canRetryMistakes {
                isPresentingMistakeRetry = true
            }
        }
    }

    private var rewardedCoinBonusAmount: Int {
        playerMoney
    }

    private var rewardedCoinBonusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.orange)

                VStack(alignment: .leading, spacing: 3) {
                    Text("広告を見てコイン2倍")
                        .font(.headline)
                    Text("今回の獲得コインと同額を追加します")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Text("+\(rewardedCoinBonusAmount)")
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundColor(.orange)
            }

            Button(action: handleRewardedCoinBonus) {
                HStack(spacing: 8) {
                    if quizResultRewardAd.isLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: hasClaimedRewardedCoinBonus ? "checkmark.circle.fill" : "play.fill")
                    }

                    Text(rewardedCoinBonusButtonTitle)
                        .fontWeight(.semibold)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(hasClaimedRewardedCoinBonus ? Color.green : Color.orange)
                )
            }
            .disabled(
                hasClaimedRewardedCoinBonus
                || quizResultRewardAd.isPresenting
                || (!quizResultRewardAd.isLoaded && !quizResultRewardAd.loadFailed)
            )
        }
        .padding(16)
        .background(ResultPalette.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var rewardedCoinBonusButtonTitle: String {
        if hasClaimedRewardedCoinBonus {
            return "獲得済み"
        }
        if quizResultRewardAd.loadFailed {
            return "広告を再読み込み"
        }
        if quizResultRewardAd.isLoaded {
            return "広告を見て +\(rewardedCoinBonusAmount)コイン"
        }
        return "広告を準備中"
    }

    private func handleRewardedCoinBonus() {
        generateHapticFeedback()

        if quizResultRewardAd.loadFailed {
            quizResultRewardAd.retryPreloading()
            return
        }

        quizResultRewardAd.present(from: adViewControllerRepresentable.viewController) {
            DispatchQueue.main.async {
                guard !self.hasClaimedRewardedCoinBonus else { return }

                self.hasClaimedRewardedCoinBonus = true
                self.authManager.addMoney(amount: self.rewardedCoinBonusAmount)
                self.showRewardedCoinAlert = true
            }
        }
    }
    
    // MARK: - Modal Overlays
    @ViewBuilder
    private var modalOverlays: some View {
        if showModal {
            ExperienceModalView(showModal: $showModal, addedExperience: playerExperience, addedMoney: playerMoney, itemRewards: itemRewards, isCleared: victoryFlag, authManager: authManager, rewardMultiplier: 1)
        }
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
        if rankUpFlag {
            // ランクアップモーダルの実装
        }
        if rankDownFlag {
            // ランクダウンモーダルの実装
        }
        
        NavigationLink("", destination: ContentView().navigationBarBackButtonHidden(true), isActive: $isContentView)
    }
    
    // MARK: - Helper Functions
    private func maxConsecutiveCorrect() -> Int {
        var maxStreak = 0
        var currentStreak = 0
        
        for result in results {
            if result.isCorrect {
                currentStreak += 1
                maxStreak = max(maxStreak, currentStreak)
            } else {
                currentStreak = 0
            }
        }
        
        return maxStreak
    }
    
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
        let exclusionReason = showSubFlag ? "paywall_presented" : nil
        let eligibilityDecision = coordinator.decision(
            subscriptionStateResolved: appState.hasResolvedSubscriptionState,
            isSubscribed: appState.isSubscribed,
            isConnected: connectivity.isConnected,
            isAdReady: true,
            exclusionReason: exclusionReason
        )

        guard eligibilityDecision.shouldShow else {
            coordinator.recordOpportunity(
                eligibilityDecision,
                surface: "story_result",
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
                    exclusionReason: showSubFlag ? "paywall_presented" : nil
                )

                guard decision.shouldShow else {
                    coordinator.recordOpportunity(
                        decision,
                        surface: "story_result",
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
                            surface: "story_result",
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
                        surface: "story_result",
                        action: "result_appear",
                        didShow: false
                    )
                }
            }
        }
    }

    private func handleResultExit(action _: String) {
        guard !isHandlingResultExit else { return }
        isHandlingResultExit = true
        shouldRequestReviewAfterCelebration = false
        finishResultExit()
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
        guard !isSettlingBattle else { return }
        isHandlingResultExit = true
        audioManager.playCancelSound()
        settleBattleIfNeeded()
    }

    private func settleBattleIfNeeded() {
        if hasSettledBattle { isPresenting = false; return }
        guard !isSettlingBattle else { return }
        guard battleUserID != nil, authManager.currentUserId == battleUserID else {
            isHandlingResultExit = false
            settlementError = "アカウントが変更されました。元のアカウントで保存してください。"
            return
        }
        guard connectivity.isConnected else {
            isHandlingResultExit = false
            settlementError = "通信に接続してから、もう一度保存してください。"
            return
        }
        isSettlingBattle = true
        viewModel.settleDungeonBattle(id: settlementID, expectedPosition: battleStartPosition,
            victory: victoryFlag, isRival: isUserStoryFlag,
            useDefeatShield: !victoryFlag && viewModel.hasDefeatShield) { [self] result in
            isSettlingBattle = false
            switch result {
            case .success:
                hasSettledBattle = true
                isPresenting = false
            case .failure:
                isHandlingResultExit = false
                settlementError = "進行状況を保存できませんでした。通信状態を確認して、もう一度お試しください。"
            }
        }
    }

    private func presentPendingLevelUp() {
        guard isPresenting, !isPresentingMistakeRetry, !showSubFlag else { return }
        guard let event = authManager.consumeLevelUpEvent() else { return }
        levelBeforeLevelUp = event.previousLevel
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
            guard isPresenting, !isHandlingResultExit else { return }
            showLevelUpModal = true
            audioManager.playLevelUpSound()
        }
    }

    private func setupOnAppear() {
        authManager.fetchUserStory()
        
        // レベルとタイトル処理
        authManager.fetchUserExperienceAndLevel()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            checkLevelTitles()
            checkAnswerTitles()
        }
    }

    private func prepareReviewRequestIfNeeded() {
        guard !hasRecordedReviewCompletion else { return }

        hasRecordedReviewCompletion = true
        shouldRequestReviewAfterCelebration = ReviewRequestManager.shared.recordQuizCompletion(
            source: .storyVictory, correctCount: correctAnswersCount,
            questionCount: results.count, didCompleteGoal: victoryFlag
        )
    }

    private var canPresentReviewRequest: Bool {
        isPresenting
        && !isHandlingResultExit
        && !showModal
        && !showLevelUpModal
        && !showTittleModal
        && !showMemoView
        && !showSubFlag
        && !isPresentingMistakeRetry
        && !level3flag
        && !level5flag
        && !level10flag
        && !answer30flag
        && !answer50flag
        && !answer100flag
        && !rankUpFlag
        && !rankDownFlag
        && settlementError == nil
        && !showRewardedCoinAlert
        && !quizResultRewardAd.isPresenting
        && !interstitial.isLoading
        && !interstitial.isPresenting
    }
    
    private func checkLevelTitles() {
        if authManager.level > 2 {
            authManager.checkTitles(userId: authManager.currentUserId!, title: "レベル３") { exists in
                if !exists {
                    level3flag = true
                    authManager.saveTitleForUser(userId: authManager.currentUserId!, title: "レベル３")
                }
            }
        }
        if authManager.level > 4 {
            authManager.checkTitles(userId: authManager.currentUserId!, title: "レベル５") { exists in
                if !exists {
                    level5flag = true
                    authManager.saveTitleForUser(userId: authManager.currentUserId!, title: "レベル５")
                }
            }
        }
        if authManager.level > 9 {
            authManager.checkTitles(userId: authManager.currentUserId!, title: "レベル１０") { exists in
                if !exists {
                    level10flag = true
                    authManager.saveTitleForUser(userId: authManager.currentUserId!, title: "レベル１０")
                }
            }
        }
    }
    
    private func checkAnswerTitles() {
        authManager.fetchTotalAnswersData(userId: authManager.currentUserId!) { (totalData, totalAnswers) in
            if totalAnswers > 30 {
                authManager.checkTitles(userId: authManager.currentUserId!, title: "回答数３０") { exists in
                    if !exists {
                        answer30flag = true
                        authManager.saveTitleForUser(userId: authManager.currentUserId!, title: "回答数３０")
                    }
                }
            }
            if totalAnswers > 50 {
                authManager.checkTitles(userId: authManager.currentUserId!, title: "回答数５０") { exists in
                    if !exists {
                        answer50flag = true
                        authManager.saveTitleForUser(userId: authManager.currentUserId!, title: "回答数５０")
                    }
                }
            }
            if totalAnswers > 100 {
                authManager.checkTitles(userId: authManager.currentUserId!, title: "回答数１００") { exists in
                    if !exists {
                        answer100flag = true
                        authManager.saveTitleForUser(userId: authManager.currentUserId!, title: "回答数１００")
                    }
                }
            }
        }
    }
    
}

// MARK: - Preview
struct StoryQuizResultView_Previews: PreviewProvider {
    @State static var isPresenting = false
    @State static var navigateToQuizResultView = false

    static var previews: some View {
        let dummyResults = [
            QuizResult(question: "SwiftUIでレイアウトを作成する際に使用する基本的なコンテナビューは？", userAnswer: "VStack", correctAnswer: "VStack", explanation: "VStackは垂直方向にビューを配置するためのコンテナビューです。", isCorrect: true),
            QuizResult(question: "iOSアプリ開発で使用される主要なプログラミング言語は？", userAnswer: "Java", correctAnswer: "Swift", explanation: "Swiftは、Appleが開発したiOSアプリ開発用のプログラミング言語です。", isCorrect: false),
            QuizResult(question: "Xcodeとは何ですか？", userAnswer: "IDE", correctAnswer: "IDE", explanation: "Xcode（統合開発環境）は、Appleのプラットフォームでのソフトウェアアプリケーション開発用の統合開発環境です。", isCorrect: true)
        ]
        let authManager = AuthManager()

        StoryQuizResultView(
            results: dummyResults,
            authManager: authManager,
            isPresenting: $isPresenting,
            navigateToQuizResultView: $navigateToQuizResultView,
            playerExperience: 25,
            playerMoney: 15,
            itemRewards: [InventoryReward(type: .normalGachaTicket, amount: 1)],
            elapsedTime: 0,
            quizLevel: .beginner,
            victoryFlag: .constant(true),
            isUserStoryFlag: .constant(false),
            viewModel: PositionViewModel.shared,
            interstitial: Interstitial()
        )
    }
}
