#if DEBUG
import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseDatabase
import FirebaseAnalytics
import FirebaseMessaging
import ObjectiveC

/// A capture-only transport guard. Local Emulator HTTP remains available, while
/// SDK background HTTP(S) requests fail before reaching any external service.
private final class ReviewCaptureLocalOnlyProtocol: URLProtocol {
    static var allowedHosts: Set<String> = ["localhost", "127.0.0.1", "::1", "[::1]"]

    static let install: Void = {
        // Installations creates its own ephemeral session. Global URLProtocol
        // registration alone does not affect that session's protocol list.
        for (originalName, captureName) in [
            ("ephemeralSessionConfiguration", "reviewCapture_ephemeralSessionConfiguration"),
            ("defaultSessionConfiguration", "reviewCapture_defaultSessionConfiguration")
        ] {
            guard let original = class_getClassMethod(URLSessionConfiguration.self, NSSelectorFromString(originalName)),
                  let replacement = class_getClassMethod(URLSessionConfiguration.self, NSSelectorFromString(captureName)) else {
                fatalError("Capture transport guard could not be installed")
            }
            method_exchangeImplementations(original, replacement)
        }
    }()

    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url, let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host else { return false }
        return !allowedHosts.contains(host.lowercased())
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if ProcessInfo.processInfo.arguments.contains("-R2QAStopArtwork"),
           request.url?.host == "itquest-r2-prototype.karirin419.workers.dev" {
            NSLog("R2_QA_SIMULATED_HTTP_429")
            let response = HTTPURLResponse(url: request.url!, statusCode: 429,
                                           httpVersion: "HTTP/1.1", headerFields: ["Retry-After": "60"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        NSLog("REVIEW_CAPTURE_BLOCKED_REMOTE_HTTP")
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }

    override func stopLoading() {}
}

private extension URLSessionConfiguration {
    @objc dynamic class func reviewCapture_ephemeralSessionConfiguration() -> URLSessionConfiguration {
        let configuration = reviewCapture_ephemeralSessionConfiguration()
        configuration.protocolClasses = [ReviewCaptureLocalOnlyProtocol.self] + (configuration.protocolClasses ?? [])
        return configuration
    }

    @objc dynamic class func reviewCapture_defaultSessionConfiguration() -> URLSessionConfiguration {
        let configuration = reviewCapture_defaultSessionConfiguration()
        configuration.protocolClasses = [ReviewCaptureLocalOnlyProtocol.self] + (configuration.protocolClasses ?? [])
        return configuration
    }
}

/// Simulator regression fixture. Only the explicit launch argument selects this
/// local demo project; normal Debug launches and all Release builds are unchanged.
struct ReviewCrashRegressionPreview: View {
    static let argument = "-ReviewCrashRegression"

    static func configureFirebase(allowedArtworkHost: String? = nil, isOffline: Bool = false) {
        if isOffline {
            ReviewCaptureLocalOnlyProtocol.allowedHosts = []
        } else if let allowedArtworkHost {
            ReviewCaptureLocalOnlyProtocol.allowedHosts.insert(allowedArtworkHost)
        }
        _ = ReviewCaptureLocalOnlyProtocol.install
        let options = FirebaseOptions(googleAppID: "1:123456789:ios:0123456789abcdef", gcmSenderID: "123456789")
        options.projectID = "demo-itquiz-review-fix"
        options.apiKey = "AIza" + String(repeating: "a", count: 35)
        options.databaseURL = "https://demo-itquiz-review-fix.firebaseio.com"
        FirebaseApp.configure(options: options)
        // The capture-only simulator has no cached APNs/FCM token. Suppress
        // automatic token generation as well as the explicit calls in AppDelegate.
        IsolatedReviewCapture.disableMessagingForCapture()
        Analytics.setAnalyticsCollectionEnabled(false)
        Database.database().useEmulator(withHost: "127.0.0.1", port: 9952)
        Auth.auth().useEmulator(withHost: "127.0.0.1", port: 9953)
        if isOffline { Database.database().goOffline() }
    }

    @State private var ready = false
    @State private var errorMessage: String?
    @State private var isPresenting = true
    @State private var navigateToResult = true
    @State private var questions: [QuizQuestion] = []
    @StateObject private var interstitial = Interstitial()
    private let scenario = UserDefaults.standard.string(forKey: "ReviewCrashScenario") ?? "bank"
    private var question: QuizQuestion {
        // Optional capture selection; existing regression scenarios still use 0.
        let index = UserDefaults.standard.integer(forKey: "ReviewCaptureQuestionIndex")
        let bank = ITPassportQuestionBank.basic
        return bank[bank.indices.contains(index) ? index : 0]
    }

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
            case "normal" where UserDefaults.standard.object(forKey: "ReviewCaptureQuestionIndex") != nil:
                // Keep a following question so the first answer uses the ordinary
                // per-question explanation, rather than ending the fixture session.
                let bank = ITPassportQuestionBank.basic
                let requested = UserDefaults.standard.integer(forKey: "ReviewCaptureQuestionIndex")
                let start = bank.indices.contains(requested) ? requested : 0
                questions = Array(bank.dropFirst(start).prefix(2))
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
