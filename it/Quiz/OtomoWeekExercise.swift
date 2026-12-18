import SwiftUI

/// The home experiment owns the daily question list and progress. This view only
/// displays the remaining questions and commits each answer before showing feedback.
struct OtomoWeekExercise: View {
    let userID: String
    let questions: [QuizQuestion]
    let isRetry: Bool
    var initialAnsweredCount = 0
    var initialCorrectCount = 0
    var otomoName = "defaultIcon"
    let onAnswer: (QuizQuestion, Bool) -> Void
    let onComplete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var authManager = AuthManager.shared
    @State private var startedAt = Date()
    @State private var index = 0
    @State private var correctCount = 0
    @State private var answeredCorrectly: Bool?
    @State private var loggedStart = false

    static func freshQuestions(count: Int, excluding: Set<String> = []) -> [QuizQuestion] {
        guard count > 0 else { return [] }
        var seen = excluding
        let available = ITPassportQuestionBank.basic.shuffled().filter { question in
            question.hasValidAnswer && seen.insert(question.dailyReviewKey).inserted
        }
        return Array(available.prefix(count))
    }

    private var total: Int { initialAnsweredCount + questions.count }
    private var isLast: Bool { index + 1 == questions.count }
    private var isOwner: Bool {
        (authManager.currentUserId ?? InitialLearningPlanStore.localGuestID) == userID
    }
    private var sessionDay: String {
        LearningDates.key(startedAt, calendar: LearningDates.calendar(timeZone: TimeZone(identifier: "Asia/Tokyo")!))
    }

    var body: some View {
        Group {
            if isOwner, questions.indices.contains(index), questions[index].hasValidAnswer {
                let question = questions[index]
                if let answeredCorrectly {
                    feedback(for: question, correct: answeredCorrectly)
                } else {
                    ZStack {
                        ReviewGardenBackground()
                        ReviewExerciseContent(
                            question: question, questionIndex: initialAnsweredCount + index,
                            questionCount: total, selectedAnswerIndex: nil, hasAnswered: false,
                            answersDisabled: false, showsTimer: false, remainingSeconds: .constant(0),
                            leadingButtonSymbol: "house.fill", leadingButtonLabel: "ホームに戻る",
                            leadingButtonIdentifier: "otomoWeek.exit", onSettings: { dismiss() },
                            onAnswer: { answer($0, question: question) },
                            onUnknown: { answer(nil, question: question) }
                        )
                        .id(index)
                    }
                }
            } else {
                Button("ホームに戻る") { dismiss() }
            }
        }
        .preferredColorScheme(.light)
        .questScreen(.practice)
        .onAppear {
            guard isOwner, !loggedStart, let question = questions.first, question.hasValidAnswer else { return }
            loggedStart = true
            if initialAnsweredCount == 0 {
                InterstitialOpportunityCoordinator.shared.logLearningSetStart(surface: "otomo_week", quizLevel: level(for: question))
            }
        }
        .onChange(of: authManager.currentUserId) { _ in
            if !isOwner { dismiss() }
        }
    }

    private func feedback(for question: QuizQuestion, correct: Bool) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        Image(otomo: otomoName.isEmpty ? "defaultIcon" : otomoName)
                            .resizable().scaledToFit().frame(width: 52, height: 52)
                            .accessibilityHidden(true)
                        Text(correct ? (isRetry ? "昨日の1問、今日は解けたね！" : "正解！") : "ここで覚えよう")
                            .font(.title2.bold())
                            .foregroundStyle(Color(hex: "287C64"))
                    }
                    .accessibilityIdentifier("otomoWeek.feedback")
                    Text("正解は「\(question.choices[question.correctAnswerIndex])」")
                        .font(.title3.bold())
                    Text(question.explanation)
                        .font(.body).lineSpacing(5)
                }
                .frame(maxWidth: 540, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(24)
            }
            Button(isLast ? "ホームに戻る" : "次の問題へ") {
                if isLast {
                    dismiss()
                } else {
                    index += 1
                    answeredCorrectly = nil
                }
            }
            .buttonStyle(FirstLearningButtonStyle())
            .frame(maxWidth: 540)
            .padding()
            .accessibilityIdentifier("otomoWeek.continue")
        }
        .background(Color(.systemBackground))
    }

    private func level(for question: QuizQuestion) -> QuizLevel {
        DungeonExpansionQuestions.level(for: question.sourceQuizLevel, fallback: .itBasic)
    }

    private func answer(_ choice: Int?, question: QuizQuestion) {
        guard answeredCorrectly == nil, isOwner else { return }
        let calendar = LearningDates.calendar(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        guard calendar.isDate(startedAt, inSameDayAs: Date()) else { dismiss(); return }
        let correct = choice == question.correctAnswerIndex
        answeredCorrectly = correct
        if correct { correctCount += 1 }
        generateHapticFeedback()
        onAnswer(question, correct)
        let quizLevel = level(for: question)
        if authManager.currentUserId == userID {
            recordLearning(question, choice: choice, correct: correct, level: quizLevel)
        }
        guard isLast else { return }
        let completedCorrect = initialCorrectCount + correctCount
        if authManager.currentUserId == userID {
            RateManager.shared.recordQuizSession(userId: userID, quizType: quizLevel,
                sessionId: "otomo-week-\(sessionDay)", correctAnswers: completedCorrect, totalAnswers: total)
        }
        GrowthAnalytics.logLearningSetComplete(quizLevel: quizLevel, answeredCount: total,
            correctCount: completedCorrect, isInitialDiagnostic: false)
        onComplete()
    }

    private func recordLearning(_ question: QuizQuestion, choice: Int?, correct: Bool, level: QuizLevel) {
        if connectivity.isConnected {
            authManager.recordLearningAnswer(isCorrect: correct, quizLevel: level, isReview: isRetry)
        }
        if !correct {
            if level.localReviewCategory == .itPassport {
                WeaknessCourseStore.shared.recordMistake(question: question, selectedIndex: choice, userID: userID)
            }
            let mistake = IncorrectAnswer(userId: userID, quizQuestion: question.question, choices: question.choices,
                correctAnswerIndex: question.correctAnswerIndex, explanation: question.explanation,
                sourceQuizLevel: level.description)
            let saved = LocalIncorrectAnswerStore.save(mistake, quizLevel: level)
            ReviewAnalytics.logMistakeSave(result: saved, quizLevel: level)
        } else if isRetry {
            if LocalReviewScheduleStore.recordAnswer(question, correct: true, userID: userID, subscribed: appState.isSubscribed) {
                MissionManager.shared.updateMissionProgress(type: .review, increment: 1) { _ in }
                GuildManager.shared.recordReviewCompleted()
            }
            LocalIncorrectAnswerStore.remove(userId: userID, category: level.localReviewCategory, matching: question)
        }
        if connectivity.isConnected, appState.isSubscribed, isRetry || !correct {
            ReviewScheduleService.syncLocalReview(question, userId: userID, subscribed: true)
        }
    }
}
