//
//  InfoManagerListView.swift
//  it
//
//  Created by Apple on 2024/03/09.
//

import SwiftUI
import AVFoundation
import Firebase

struct InfoManagerListView: View {
    @State private var isIntermediateQuizActive: Bool = false
    @State private var isPresentingQuizBeginnerList: Bool = false
    @ObservedObject var authManager = AuthManager.shared
    @State private var isButtonEnabled: Bool = true
    @State private var lastClickedDate: Date = Date()
    @State private var audioPlayerKettei: AVAudioPlayer?
    @State private var isPresentingQuizBeginner: Bool = false
    @State private var isPresentingQuizIntermediate: Bool = false
    @State private var isPresentingQuizAdvanced: Bool = false
    @State private var isPresentingQuizNetwork: Bool = false
    @State private var isPresentingQuizSecurity: Bool = false
    @State private var isPresentingQuizDatabase: Bool = false
    @State private var isPresentingQuizGod: Bool = false
    @State private var isPresentingQuizIncorrectAnswer: Bool = false
    @State private var isSoundOn: Bool = true
    @ObservedObject var audioManager = AudioManager.shared
    @Environment(\.presentationMode) var presentationMode
    @Binding var isPresenting: Bool
    private let onOpenWeakness: (() -> Void)?
    private var isEmbedded: Bool { onOpenWeakness != nil }
    @StateObject private var reviewCount = LearningModeReviewCountStore()
    private var incorrectCount: Int { reviewCount.count ?? 0 }
    private var isLoading: Bool { reviewCount.count == nil }
    private var isIncorrectAnswersEmpty: Bool { incorrectCount == 0 }
    @State private var tutorialNum: Int = 0
    @State private var buttonRect: CGRect = .zero
    @State private var bubbleHeight: CGFloat = 0.0
    @StateObject var reward = Reward()
    @State private var showLoginModal: Bool = false
    @State private var isButtonClickable: Bool = false
    @State private var showAlert: Bool = false
    @State private var preFlag: Bool = false
    @EnvironmentObject var appState: AppState
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @State private var animateCards: Bool = false
    @StateObject private var accuracyStore = LearningModeAccuracyStore()

    init(isPresenting: Binding<Bool>, onOpenWeakness: (() -> Void)? = nil) {
        _isPresenting = isPresenting
        self.onOpenWeakness = onOpenWeakness
        _lastClickedDate = State(initialValue: Date())
    }


    var body: some View {
        if isEmbedded {
            listContent
        } else {
            listContent.navigationBarHidden(true)
        }
    }

    private var listContent: some View {
        ZStack {
            if !isEmbedded { backgroundView }

            VStack(spacing: 0) {
                if !isEmbedded { navigationBar }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: isEmbedded ? 16 : 24) {
                        if let onOpenWeakness {
                            LearningModeReviewActions(
                                reviewSubtitle: compactReviewSubtitle,
                                reviewEnabled: reviewEnabled,
                                reviewIdentifier: "learning.info.review",
                                onReview: openReview,
                                onWeakness: onOpenWeakness
                            )
                        } else {
                            reviewSection
                        }
                        categorySection
                    }
                    .padding(.top, isEmbedded ? 12 : 16)
                    .padding(.bottom, 120)
                }
            }

            if !isEmbedded { floatingRewardButton }
            if !isEmbedded && tutorialNum == 2 { tutorialOverlay }
        }
        .onAppear(perform: setupView)
        .task(id: reviewCountRefreshID) {
            if !isShowingQuiz { await refreshReviewCount() }
        }
        .task(id: accuracyRefreshID) {
            await accuracyStore.refresh(
                userID: authManager.currentUserId,
                isConnected: connectivity.isConnected,
                isShowingQuiz: isShowingQuiz
            )
        }
        .onChange(of: connectivity.isConnected) { _ in setupView() }
        .background {
            if !isEmbedded {
                Color.clear.interactiveSwipeBackEnabled(onBack: { presentationMode.wrappedValue.dismiss() })
            }
        }
        .fullScreenCover(isPresented: $preFlag) {
            PreView(
                audioManager: audioManager,
                source: .review(incorrectCount: incorrectCount)
            )
        }
        .fullScreenCover(isPresented: $isPresentingQuizIncorrectAnswer) {
            QuizInfoIncorrectAnswerListView(isPresenting: $isPresentingQuizIncorrectAnswer)
        }
        .fullScreenCover(isPresented: $isPresentingQuizIntermediate) {
            QuizInfoBasicListView(
                isPresenting: $isPresentingQuizIntermediate,
                isInfiniteMode: false
            )
        }
        .fullScreenCover(isPresented: $isPresentingQuizNetwork) {
            QuizInfoStrategyListView(
                isPresenting: $isPresentingQuizNetwork,
                isInfiniteMode: false
            )
        }
        .fullScreenCover(isPresented: $isPresentingQuizGod) {
            QuizInfoTechnologyListView(
                isPresenting: $isPresentingQuizGod,
                isInfiniteMode: false
            )
        }
        .fullScreenCover(isPresented: $isPresentingQuizAdvanced) {
            QuizInfoManagementListView(
                isPresenting: $isPresentingQuizAdvanced,
                isInfiniteMode: false
            )
        }
        .alert(isPresented: $showAlert) {
            Alert(
                title: Text("報酬獲得！"),
                message: Text("1時間だけ獲得した経験値とコインが2倍"),
                dismissButton: .default(Text("OK")) {
                    showAlert = false
                    reward.rewardEarned = false
                }
            )
        }
    }

    
    private var floatingRewardButton: some View {
        VStack {
            Spacer()
            HStack {
                rewardButton
                    .padding(.leading, 16)
                    .padding(.bottom, 30)
                Spacer()
            }
        }
    }

    @State private var rewardAnimating = false

    private var rewardButton: some View {
        Button(action: {
            generateHapticFeedback()
            reward.ExAndMoReward()
        }) {
            ZStack {
                // Outer glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "ffd700").opacity(0.4),
                                Color(hex: "ffd700").opacity(0)
                            ],
                            center: .center,
                            startRadius: 30,
                            endRadius: 60
                        )
                    )
                    .frame(width: 120, height: 120)
                    .scaleEffect(rewardAnimating ? 1.2 : 1.0)
                    .opacity(reward.rewardLoaded ? 1 : 0)
                
                // Main button
                ZStack {
                    Circle()
                        .fill(
                            reward.rewardLoaded ?
                            LinearGradient(
                                colors: [Color(hex: "ffd700"), Color(hex: "ff8c00")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ) :
                            LinearGradient(
                                colors: [Color.gray.opacity(0.5), Color.gray.opacity(0.3)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 90, height: 90)
                        .shadow(color: reward.rewardLoaded ? Color(hex: "ffd700").opacity(0.5) : .clear, radius: 10)
                    
                    VStack(spacing: 2) {
                        Text("動画視聴で")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.9))
                        
                        Text("経験値とコインが")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("2倍に")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white.opacity(0.9))
                    }
                }
            }
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(!reward.rewardLoaded)
        .onChange(of: reward.rewardEarned) { earned in
            showAlert = earned
        }
        .onAppear {
            if reward.rewardLoaded {
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                    rewardAnimating = true
                }
            }
        }
        .onChange(of: reward.rewardLoaded) { loaded in
            if loaded {
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                    rewardAnimating = true
                }
            }
        }
    }
    
    private var tutorialOverlay: some View {
        TutorialSpotlight(
            spotlight: buttonRect,
            cornerRadius: 20,
            step: 3,
            icon: "hand.tap.fill",
            title: "「基礎理解」をタップ",
            message: "まずは基礎から始めてみましょう",
            accent: [Color(hex: "4facfe"), Color(hex: "00f2fe")],
            placement: .auto,
            onSkip: {
                generateHapticFeedback()
                tutorialNum = 0
                authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 0) { _ in }
            }
        )
        .onTapGesture {
            audioManager.playSound()
            tutorialNum = 0
            authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 3) { _ in }
        }
    }

    private func setupView() {
        animateCards = true
        guard !isEmbedded, connectivity.isConnected else { return }
        reward.LoadReward()

        authManager.fetchUserInfo { _, _, _, _, _, tutorial in
            if let tutorial { tutorialNum = tutorial }
        }
    }


    private var isShowingQuiz: Bool {
        isPresentingQuizIntermediate || isPresentingQuizAdvanced || isPresentingQuizNetwork
            || isPresentingQuizDatabase || isPresentingQuizGod || isPresentingQuizIncorrectAnswer || preFlag
    }

    private var reviewCountRefreshID: String { accuracyRefreshID }

    private func refreshReviewCount() async {
        await reviewCount.refresh(
            path: "IncorrectInfoAnswers", userID: authManager.currentUserId, useRemote: connectivity.isConnected
        )
    }

    private var accuracyRefreshID: String {
        "\(authManager.currentUserId ?? "")-\(connectivity.isConnected)-\(isShowingQuiz)"
    }

    private var accuracyStatus: String? {
        accuracyStore.status(userID: authManager.currentUserId, isConnected: connectivity.isConnected)
    }

    private var showsPreviousAccuracy: Bool {
        accuracyStore.showsPreviousAccuracy(userID: authManager.currentUserId, isConnected: connectivity.isConnected)
    }

    private var backgroundView: some View {
        LearningModeGlassBackground()
    }

    private var navigationBar: some View {
        HStack {
            Button(action: {
                generateHapticFeedback()
                audioManager.playCancelSound()
                presentationMode.wrappedValue.dismiss()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                    Text("戻る")
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(Color(hex: "11998e"))
            }
            .buttonStyle(.plain)

            Spacer()

            Text("基本情報技術者試験")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.primary)

            Spacer()

            HStack(spacing: 6) { Image(systemName: "chevron.left"); Text("戻る") }
                .opacity(0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(LinearGradient(
                        colors: [Color(hex: "f093fb"), Color(hex: "f5576c")],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .frame(width: 4, height: 20)

                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: "f093fb"))

                Text("不正解した問題を復習")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.secondary)

                Spacer()
            }
            .padding(.horizontal, 20)

            reviewButton
                .padding(.horizontal, 16)
                .opacity(animateCards ? 1 : 0)
                .offset(y: animateCards ? 0 : 20)
                .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.1), value: animateCards)
        }
    }

    private var compactReviewSubtitle: String {
        if isLoading { return "読み込み中" }
        if incorrectCount > 0 { return "\(incorrectCount)問" }
        return appState.isBannerVisible ? "Premium" : "復習問題なし"
    }

    private var reviewEnabled: Bool { appState.isBannerVisible || !isIncorrectAnswersEmpty }

    private func openReview() {
        generateHapticFeedback()
        audioManager.playKetteiSound()
        if appState.isBannerVisible {
            preFlag = true
        } else {
            if !isIncorrectAnswersEmpty {
                isPresentingQuizIncorrectAnswer = true
            }
        }
    }

    private var reviewButton: some View {
        Button(action: openReview) {
            LearningModeGlassCard(
                title: "復習問題",
                subtitle: isLoading ? "復習問題を読み込み中" : (!isIncorrectAnswersEmpty ? "\(incorrectCount)問の復習問題" : "復習問題なし"),
                count: accuracyStore.count(for: .incorrectInfoAnswer, userID: authManager.currentUserId),
                status: accuracyStatus,
                showsPreviousAccuracy: showsPreviousAccuracy,
                icon: "arrow.counterclockwise",
                badge: appState.isBannerVisible ? "Premium" : (!isIncorrectAnswersEmpty ? "\(incorrectCount)問" : nil),
                isCompact: true,
                gradient: QuizColors.review
            )
            .opacity(isIncorrectAnswersEmpty && !appState.isBannerVisible && !isLoading ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!reviewEnabled)
        .accessibilityIdentifier("learning.info.review")
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(LinearGradient(
                        colors: [Color(hex: "11998e"), Color(hex: "38ef7d")],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .frame(width: 4, height: 20)

                Image(systemName: "folder.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: "11998e"))

                Text("問題カテゴリを選択")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.secondary)

                Spacer()
            }
            .padding(.horizontal, 20)

            VStack(spacing: 12) {
                categoryButton(
                    title: "基礎理解",
                    subtitle: "コンピュータの基礎・プログラミング",
                    icon: "book.fill",
                    quizLevel: .infoBasic,
                    gradient: LinearGradient(
                        colors: [Color(hex: "11998e"), Color(hex: "38ef7d")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    delay: 0.15
                ) { isPresentingQuizIntermediate = true }
                .background(GeometryReader { g in
                    Color.clear.preference(key: ViewPositionKey.self, value: [g.frame(in: .global)])
                })

                categoryButton(
                    title: "ストラテジ",
                    subtitle: "企業活動・経営戦略",
                    icon: "chart.line.uptrend.xyaxis",
                    quizLevel: .infoStrategy,
                    gradient: LinearGradient(
                        colors: [Color(hex: "4facfe"), Color(hex: "00f2fe")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    delay: 0.2
                ) { isPresentingQuizNetwork = true }

                categoryButton(
                    title: "テクノロジ",
                    subtitle: "アルゴリズム・データベース・ネットワーク",
                    icon: "cpu.fill",
                    quizLevel: .infoTechnology,
                    gradient: LinearGradient(
                        colors: [Color(hex: "667eea"), Color(hex: "764ba2")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    delay: 0.25
                ) { isPresentingQuizGod = true }

                categoryButton(
                    title: "マネジメント",
                    subtitle: "プロジェクト管理・サービス管理",
                    icon: "person.3.fill",
                    quizLevel: .infoManagement,
                    gradient: LinearGradient(
                        colors: [Color(hex: "fa709a"), Color(hex: "fee140")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    delay: 0.3
                ) { isPresentingQuizAdvanced = true }
            }
            .padding(.horizontal, 16)
        }
    }


    private func categoryButton(
        title: String,
        subtitle: String,
        icon: String,
        quizLevel: QuizLevel,
        gradient: LinearGradient,
        delay: Double,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: {
            generateHapticFeedback()
            audioManager.playKetteiSound()
            action()
        }) {
            LearningModeGlassCard(
                title: title,
                subtitle: subtitle,
                count: accuracyStore.count(for: quizLevel, userID: authManager.currentUserId),
                status: accuracyStatus,
                showsPreviousAccuracy: showsPreviousAccuracy,
                icon: icon,
                isCompact: true,
                gradient: gradient
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("learning.info.\(quizLevel.description)")
        .opacity(animateCards ? 1 : 0)
        .offset(y: animateCards ? 0 : 20)
        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(delay), value: animateCards)
    }

    func isIPad() -> Bool {
        return UIDevice.current.userInterfaceIdiom == .pad
    }

    func isSmallDevice() -> Bool {
        return UIScreen.main.bounds.width < 390
    }
}

#Preview {
    InfoManagerListView(isPresenting: .constant(false))
        .environmentObject(AppState())
        .environmentObject(ConnectivityMonitor.shared)
}
