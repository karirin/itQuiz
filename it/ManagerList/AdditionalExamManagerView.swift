import SwiftUI

struct AdditionalExamManagerView: View {
    let exam: AdditionalExam
    let onOpenWeakness: () -> Void
    @ObservedObject private var authManager = AuthManager.shared
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @StateObject private var accuracyStore = LearningModeAccuracyStore()
    @State private var reviewQuestions: [QuizQuestion] = []
    private var reviewCount: Int { reviewQuestions.count }
    @State private var session: AdditionalExamSession?
    @State private var reviewMessage: String?

    private var refreshKey: String {
        "\(authManager.currentUserId ?? "")-\(connectivity.isConnected)-\(appState.isSubscribed)-\(session == nil)"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                LearningModeReviewActions(
                    reviewSubtitle: reviewCount > 0 ? "\(reviewCount)問" : "復習問題なし",
                    reviewEnabled: reviewCount > 0,
                    reviewIdentifier: "learning.\(exam.rawValue).review",
                    onReview: startReview,
                    onWeakness: onOpenWeakness
                )
                VStack(alignment: .leading, spacing: 12) {
                    Label("問題カテゴリを選択", systemImage: "folder.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                    ForEach(Array(exam.categories.enumerated()), id: \.element.id) { index, category in
                        Button {
                            generateHapticFeedback()
                            AudioManager.shared.playKetteiSound()
                            session = AdditionalExamSession(level: category.level, questions: category.questions.shuffled())
                        } label: {
                            LearningModeGlassCard(
                                title: category.title, subtitle: category.subtitle,
                                count: accuracyStore.count(for: category.level, userID: authManager.currentUserId),
                                status: accuracyStore.status(userID: authManager.currentUserId, isConnected: connectivity.isConnected),
                                showsPreviousAccuracy: accuracyStore.showsPreviousAccuracy(userID: authManager.currentUserId, isConnected: connectivity.isConnected),
                                icon: category.symbol, isCompact: true,
                                gradient: categoryGradient(index)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("learning.\(category.id)")
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 120)
        }
        .task(id: refreshKey) {
            guard session == nil else { return }
            refreshReviews()
            await accuracyStore.refresh(userID: authManager.currentUserId, isConnected: connectivity.isConnected,
                                        isShowingQuiz: false)
            guard !Task.isCancelled else { return }
            if connectivity.isConnected, appState.isSubscribed, let userID = authManager.currentUserId {
                await withCheckedContinuation { continuation in
                    ReviewScheduleService.fetchSummary(userId: userID) { _ in continuation.resume() }
                }
                guard !Task.isCancelled, authManager.currentUserId == userID else { return }
                refreshReviews()
            }
        }
        .fullScreenCover(item: $session, onDismiss: refreshReviews) { session in
            AdditionalExamPracticeView(session: session)
        }
        .alert("復習問題", isPresented: Binding(get: { reviewMessage != nil }, set: { if !$0 { reviewMessage = nil } })) {
            Button("閉じる", role: .cancel) { reviewMessage = nil }
        } message: {
            Text(reviewMessage ?? "")
        }
    }

    private func categoryGradient(_ index: Int) -> LinearGradient {
        switch index {
        case 0: return QuizColors.itPassport
        case 1: return QuizColors.basicInfo
        case 2: return LinearGradient(colors: [Color(hex: "667eea"), Color(hex: "764ba2")], startPoint: .topLeading, endPoint: .bottomTrailing)
        default: return QuizColors.appliedInfo
        }
    }

    private func refreshReviews() {
        guard let userID = authManager.currentUserId else { reviewQuestions = []; return }
        reviewQuestions = AdditionalExamReviewStore.questions(exam: exam, userID: userID)
    }

    private func startReview() {
        guard let userID = authManager.currentUserId else { return }
        refreshReviews()
        let questions = reviewQuestions
        let available = ReviewAccessPolicy.available(questions.shuffled(), userID: userID, subscribed: appState.isSubscribed)
        guard !available.isEmpty else {
            reviewMessage = questions.isEmpty ? "復習する問題はまだありません" : "今日の無料復習は終了しました。明日はまた5問復習できます。"
            return
        }
        generateHapticFeedback()
        AudioManager.shared.playKetteiSound()
        session = AdditionalExamSession(level: exam.reviewLevel, questions: Array(available.prefix(5)))
    }
}

private struct AdditionalExamSession: Identifiable {
    let id = UUID()
    let level: QuizLevel
    let questions: [QuizQuestion]
}

private struct AdditionalExamPracticeView: View {
    let session: AdditionalExamSession
    @State private var isPresenting = true
    @StateObject private var interstitial = Interstitial()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        QuizView(quizzes: session.questions, quizLevel: session.level,
                 authManager: AuthManager.shared, audioManager: AudioManager.shared,
                 isPresenting: $isPresenting, interstitial: interstitial)
            .onChange(of: isPresenting) { if !$0 { dismiss() } }
    }
}
