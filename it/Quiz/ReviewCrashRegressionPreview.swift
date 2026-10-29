#if DEBUG
import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseDatabase
import FirebaseAnalytics

/// Simulator regression fixture. Only the explicit launch argument selects this
/// local demo project; normal Debug launches and all Release builds are unchanged.
struct ReviewCrashRegressionPreview: View {
    static let argument = "-ReviewCrashRegression"

    static func configureFirebase() {
        let options = FirebaseOptions(googleAppID: "1:123456789:ios:0123456789abcdef", gcmSenderID: "123456789")
        options.projectID = "demo-itquiz-review-fix"
        options.apiKey = "AIza" + String(repeating: "a", count: 35)
        options.databaseURL = "https://demo-itquiz-review-fix.firebaseio.com"
        FirebaseApp.configure(options: options)
        Analytics.setAnalyticsCollectionEnabled(false)
        Database.database().useEmulator(withHost: "127.0.0.1", port: 9952)
        Auth.auth().useEmulator(withHost: "127.0.0.1", port: 9953)
    }

    @State private var ready = false
    @State private var errorMessage: String?
    @State private var isPresenting = true
    @State private var navigateToResult = true
    @State private var questions: [QuizQuestion] = []
    @StateObject private var interstitial = Interstitial()
    private let scenario = UserDefaults.standard.string(forKey: "ReviewCrashScenario") ?? "bank"
    private var question: QuizQuestion { ITPassportQuestionBank.basic[0] }

    var body: some View {
        NavigationStack {
            if let errorMessage {
                Text(errorMessage).accessibilityIdentifier("reviewRegression.error")
            } else if !ready {
                ProgressView("ローカル検証データを準備中")
            } else if !isPresenting {
                Text("検証セッションを終了しました").accessibilityIdentifier("reviewRegression.closed")
            } else if scenario == "bank" {
                QuizResultView(
                    results: [QuizResult(question: question.question, userAnswer: question.choices[0],
                        correctAnswer: question.choices[question.correctAnswerIndex],
                        explanation: question.explanation, isCorrect: false)],
                    authManager: AuthManager.shared, isPresenting: $isPresenting,
                    navigateToQuizResultView: $navigateToResult, playerExperience: 0, playerMoney: 0,
                    elapsedTime: 0, quizBossLevel: .none, quizLevel: .itBasic, interstitial: interstitial,
                    retryQuestions: [question]
                )
            } else {
                QuizView(quizzes: questions,
                    quizLevel: scenario == "scheduled" ? .incorrectAnswer : scenario == "normal" ? .itBasic : .incorrectITAnswer,
                    authManager: AuthManager.shared, audioManager: AudioManager.shared,
                    isPresenting: $isPresenting, interstitial: interstitial)
            }
        }
        .task { await prepare() }
    }

    @MainActor private func prepare() async {
        guard !ready else { return }
        do {
            AppState.shared.setDebugSubscriptionOverride(scenario == "free" ? false : true)
            try Auth.auth().signOut()
            let result = try await Auth.auth().signInAnonymously()
            AuthManager.shared.user = result.user
            let userID = result.user.uid
            let root = Database.database().reference()
            try await root.child("users").child(userID).setValue([
                "userName": "復習検証", "level": 1, "experience": 0, "userMoney": 0,
                "userHp": 1000, "userAttack": 30, "tutorialNum": 0, "userFlag": 0,
                "avatars": ["fixture": ["usedFlag": 1, "attack": 0, "health": 0]]
            ])
            let payload: [String: Any] = ["quizQuestion": question.question, "choices": question.choices,
                "correctAnswerIndex": question.correctAnswerIndex, "explanation": question.explanation]
            try await root.child("IncorrectITAnswers").child(userID).setValue([
                "-fixture-original": payload, "-fixture-duplicate": payload,
                "-fixture-other": ["quizQuestion": "別の問題", "choices": ["A", "B"],
                                   "correctAnswerIndex": 1, "explanation": "保持する問題"]
            ])
            let answer = IncorrectAnswer(userId: userID, quizQuestion: question.question,
                choices: question.choices, correctAnswerIndex: question.correctAnswerIndex,
                explanation: question.explanation, sourceQuizLevel: "itBasic")
            _ = LocalIncorrectAnswerStore.save(answer, quizLevel: .itBasic)
            switch scenario {
            case "local", "free":
                questions = LocalIncorrectAnswerStore.questions(userId: userID, category: .itPassport)
            case "remote":
                var remote = question; remote.id = "-fixture-original"; questions = [remote]
            case "scheduled":
                var progress = LocalReviewProgress(nextReviewAt: .distantPast)
                progress.stage = 2
                var remote = question; remote.id = "-fixture-scheduled"
                try await root.child("IncorrectAnswers").child(userID).child("-fixture-scheduled").setValue(
                    payload.merging(["reviewStage": 2, "nextReviewAt": 0, "lastAnsweredAt": 1]) { _, new in new }
                )
                LocalReviewScheduleStore.importRemote(remote, progress: progress, userID: userID, updatedAt: Date())
                questions = LocalReviewScheduleStore.dueQuestions(userID: userID)
            case "invalid", "invalid-only":
                var invalid = question; invalid.correctAnswerIndex = invalid.choices.count
                questions = scenario == "invalid" ? [invalid, question] : [invalid]
            default: questions = [question]
            }
            print("REVIEW_REGRESSION_READY scenario=\(scenario) user=\(userID)")
            ready = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
#endif
