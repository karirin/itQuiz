import Foundation

private final class ProfileReader {
    struct Avatar {
        let name: String
        let usedFlag: Int
        var effectiveAttack = 0
        var effectiveHealth = 0
        var attack: Int { effectiveAttack }
        var health: Int { effectiveHealth }
        var otomoProgress: OtomoProgress { OtomoProgress(experience: 0) }
    }
    typealias Completion = (String?, [[String: Any]]?, Int?, Int?, Int?, Int?) -> Void
    var profileReads = 0
    var otherReads = 0
    var currentUserId: String? = "new-user"
    var userFlag = 0
    var level = 1
    var completion: Completion?
    var cachedOwnedAvatars: [Avatar]?

    func fetchUserInfo(completion: @escaping Completion) {
        profileReads += 1
        self.completion = completion
    }
    func fetchUserRewardFlag() { otherReads += 1 }
    func fetchUserFlag() { otherReads += 1 }
    func updateTutorialNum(userId: String, tutorialNum: Int, completion: (Bool) -> Void) {
        completion(true)
    }
}

private final class Connection {
    var isConnected = true
}

private final class MutableProfile {
    var value: Any?
    init(_ value: Any?) { self.value = value }
}

private struct TransactionResult {
    let data: MutableProfile?
    static func abort() -> Self { Self(data: nil) }
    static func success(withValue data: MutableProfile) -> Self { Self(data: data) }
}

private struct ProfileSnapshot {
    let value: Any?
    func childSnapshot(forPath key: String) -> Self {
        Self(value: (value as? [String: Any])?[key])
    }
}

private final class Database {
    static let fixture = Database()
    static func database() -> Database { fixture }
    var saved: [String: Any]?
    var retry: (() -> Void)?
    func reference() -> Database { self }
    func child(_ key: String) -> Database { self }

    func runTransactionBlock(_ change: @escaping (MutableProfile) -> TransactionResult,
                             andCompletionBlock finish: @escaping (Error?, Bool, ProfileSnapshot?) -> Void,
                             withLocalEvents: Bool) {
        precondition(!withLocalEvents)
        precondition(change(MutableProfile(nil)).data?.value == nil)
        retry = {
            let result = change(MutableProfile(self.saved))
            if let update = result.data?.value as? [String: Any] { self.saved = update }
            finish(nil, result.data != nil, ProfileSnapshot(value: self.saved))
        }
    }
}

private final class NameRegistrationProbe {
    var currentUserId: String? = "player"
    // PRODUCTION_NAME_REGISTRATION
}

private final class InitialLearningTour {
    static let shared = InitialLearningTour()
    var skipped = false
    func skipAutomaticPresentation() { skipped = true }
}

private struct PracticeQuestion { let question: String }
private struct PracticeResult { let isCorrect: Bool; let question: String }
private final class OtomoWeekExperiment {
    static let shared = OtomoWeekExperiment()
    func enroll(userID: String, completedAt: Date, initialMistake: PracticeQuestion?, initialHadMistakes: Bool) {}
}
private enum InitialPracticeContent {
    static let questions = [PracticeQuestion(question: "one"), PracticeQuestion(question: "two"), PracticeQuestion(question: "three")]
    static func saveMissingReviewQuestions(topics: [String], userID: String) {}
}

private enum GrowthAnalytics {
    static func logLearningSetComplete(quizLevel: Int, answeredCount: Int, correctCount: Int,
                                      isInitialDiagnostic: Bool, learningContext: Int?) {}
}

private final class InitialResultProbe {
    var hasLoggedGrowthCompletion = false
    var isInitialDiagnostic = true
    let authManager = ProfileReader()
    var initialIncorrectTopics = ["DNS"]
    var results = [PracticeResult(isCorrect: true, question: "one"), PracticeResult(isCorrect: false, question: "two"), PracticeResult(isCorrect: true, question: "three")]
    var correctAnswersCount: Int { results.filter { $0.isCorrect }.count }
    var quizLevel = 0
    var learningContext: Int? = nil
    func complete() { logGrowthCompletionIfNeeded() }
    // PRODUCTION_INITIAL_RESULT_COMPLETION
}

private final class QuizPlayerProbe {
    let authManager = ProfileReader()
    let connectivity = Connection()
    var isInitialDiagnostic = false
    var isLearningTour = false
    var isUntimedLearningSession: Bool { isInitialDiagnostic || isLearningTour }
    var isReviewQuiz = false
    var appliesOtomoSkills: Bool { !isUntimedLearningSession && !isReviewQuiz }
    var isQuizReady = false
    var monsterType = 0
    var monsterDifficulty: MonsterDifficulty?
    var monsterLevel: Int?
    func configureMonster(for type: Int) {}
    var userName = ""
    var avator: [[String: Any]] = []
    var otomoNameAtStart: String?
    var userMoney = 0
    var userHp = 100
    var userMaxHp = 100
    var playerHP = 1000
    var userAttack = 30
    var tutorialNum = 0
    var userFlag = 0
    var startTime = Date.distantPast
    var timerStarts = 0
    var quizSessionID = UUID()
    var isPresenting = true
    var showAlert = false

    func startTimer() { if !isUntimedLearningSession { timerStarts += 1 } }
    func resetOtomoBattle() {}
    func prepare() { prepareQuizPlayer() }

    // PRODUCTION_QUIZ_PREPARATION
}

@main
struct OnboardingConnectivityTests {
    static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            checks += 1
            precondition(condition(), message)
        }

        // 実際の結果画面の完了処理を通しても、名前登録の予約を失わない。
        let pendingNameKey = "onboarding.needsNameRegistration"
        let previousPendingName = UserDefaults.standard.object(forKey: pendingNameKey)
        let initialResult = InitialResultProbe()
        let resultUserID = "onboarding-result-test-" + UUID().uuidString
        initialResult.authManager.currentUserId = resultUserID
        defer {
            if let previousPendingName {
                UserDefaults.standard.set(previousPendingName, forKey: pendingNameKey)
            } else {
                UserDefaults.standard.removeObject(forKey: pendingNameKey)
            }
            UserDefaults.standard.removeObject(forKey: "initialLearning.plan.v1." + resultUserID)
        }
        UserDefaults.standard.set(true, forKey: pendingNameKey)
        var flow = InitialLearningFlow(hasSeenWelcome: false)
        flow.startPractice()
        initialResult.complete()
        initialResult.complete() // 結果画面の再表示でも予約を解除しない。
        check(UserDefaults.standard.bool(forKey: pendingNameKey), "3問の結果表示で名前登録を取り消さない")
        flow.finishPractice(completed: true, canOfferReminder: false,
                            canOfferNameRegistration: UserDefaults.standard.bool(forKey: pendingNameKey))
        check(flow.phase == .nameRegistration, "3問終了後は名前登録へ進む")
        check(InitialLearningTour.shared.skipped, "ホーム操作案内の自動表示は引き続き抑止する")
        flow.finishNameRegistration()
        check(flow.phase == .home, "名前登録を後回しにしてもホームへ進める")
        UserDefaults.standard.set(false, forKey: pendingNameKey)
        initialResult.hasLoggedGrowthCompletion = false
        initialResult.complete()
        check(!UserDefaults.standard.bool(forKey: pendingNameKey), "名前登録済みの利用者に登録を強制しない")

        // プロフィール応答を一切返さなくても、最初の3問は回答可能になる。
        let practice = QuizPlayerProbe()
        practice.isInitialDiagnostic = true
        practice.prepare()
        check(practice.isQuizReady, "初回の3問はプロフィール応答を待たない")
        check(practice.authManager.profileReads == 0 && practice.authManager.otherReads == 0,
              "初回の3問からプロフィール等の通信を開始しない")
        check(practice.playerHP == 100 && practice.userMaxHp == 100 && practice.tutorialNum == 0,
              "初回体験は端末内の既定値を使用する")
        check(practice.timerStarts == 0, "初回の3問には時間制限を開始しない")

        let tour = QuizPlayerProbe()
        tour.isLearningTour = true
        tour.prepare()
        check(tour.isQuizReady && tour.authManager.profileReads == 0,
              "3問後の操作案内も通信待ちで止めない")

        let offline = QuizPlayerProbe()
        offline.authManager.cachedOwnedAvatars = [.init(name: "ネッキー", usedFlag: 1, effectiveAttack: 10, effectiveHealth: 20)]
        offline.connectivity.isConnected = false
        offline.prepare()
        check(offline.isQuizReady && offline.authManager.profileReads == 0,
              "通常演習のオフライン開始を維持する")
        check(offline.otomoNameAtStart == "ネッキー", "オフライン開始時は保存済みの同行オトモを記録する")
        check(offline.playerHP == 120 && offline.userAttack == 30, "オフラインでも同行オトモの能力を反映する")

        // 通常のオンライン演習は、従来どおりプロフィールの能力値を利用する。
        let normal = QuizPlayerProbe()
        normal.prepare()
        check(!normal.isQuizReady && normal.authManager.profileReads == 1,
              "通常演習はプロフィールの読み込みを行う")
        normal.authManager.completion?("IT太郎", [["attack": 30, "health": 20]], 400, 100, 20, 0)
        check(normal.isQuizReady && normal.userName == "IT太郎" && normal.userMoney == 400,
              "通常演習のプロフィールを反映する")
        check(normal.playerHP == 120 && normal.userMaxHp == 120 && normal.userAttack == 50,
              "通常演習のおともによる能力値加算を維持する")
        check(normal.timerStarts == 1, "通常演習の時間制限を開始する")

        var save = NameRegistrationSaveState()
        check(save.begin(name: " \n ") == nil, "空の名前を保存しない")
        let first = save.begin(name: " IT太郎 ")!
        check(save.isSaving && save.submittedName == "IT太郎", "送信した名前を保持する")
        check(save.begin(name: "別の名前") == nil, "保存待ち中の重複送信を防ぐ")
        save.timeOut(requestID: first)
        check(!save.isSaving && save.status == .awaitingConfirmation,
              "応答が来なければ登録中表示を終了し、確認待ちに切り替える")
        check(save.begin(name: "別の名前") == nil,
              "確認待ちの書き込みを失敗扱いして別の名前を重複送信しない")
        check(save.finish(requestID: first, success: true) && save.status == .succeeded,
              "画面が開いていればタイムアウト後の保存成功を受け取る")
        check(!save.finish(requestID: first, success: false) && save.status == .succeeded,
              "重複した応答で成功を失敗に戻さない")

        save.invalidate()
        let dismissed = save.begin(name: "あとで登録")!
        save.invalidate() // 通信中でも「あとで登録する」で閉じる。
        check(!save.isAwaitingCompletion && save.status == .idle, "閉じる際に待機状態を解除する")
        check(!save.finish(requestID: dismissed, success: true),
              "閉じた画面への遅い成功応答を無視する")
        save.timeOut(requestID: dismissed)
        check(save.status == .idle, "閉じた画面の古いタイムアウトを無視する")

        let failed = save.begin(name: "再試行前")!
        check(save.finish(requestID: failed, success: false) && save.status == .failed,
              "明示的な保存失敗を受け付け、再試行可能にする")
        let retry = save.begin(name: "再試行後")!
        check(retry != failed && save.isSaving, "再試行を新しいリクエストとして開始する")
        save.timeOut(requestID: failed)
        check(save.isSaving, "前のリクエストの期限で再試行を中断しない")
        check(!save.finish(requestID: failed, success: true) && save.isSaving,
              "前のリクエストの応答で再試行を上書きしない")
        check(save.finish(requestID: retry, success: true) && save.submittedName == "再試行後",
              "現在のリクエストと送信した名前だけを反映する")

        let registration = NameRegistrationProbe()
        let database = Database.fixture
        func register(_ name: String, profile: [String: Any]?, beforeRetry: () -> Void = {}) -> Bool? {
            database.saved = profile
            var result: Bool?
            registration.registerUserName(name) { result = $0 }
            beforeRetry()
            database.retry?()
            database.retry = nil
            let deadline = Date(timeIntervalSinceNow: 1)
            while result == nil && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            }
            return result
        }
        check(register("新しい名前", profile: ["userName": "登録済み", "level": 20]) == false,
              "キャッシュが空でも保存済みの名前を上書きしない")
        check(database.saved?["userName"] as? String == "登録済み", "登録済みの名前を保持する")
        check(register("新しい名前", profile: ["userName": ""]) {
            database.saved?["userName"] = "別端末で登録済み"
        } == false, "再接続前に別端末から登録された名前を上書きしない")
        check(database.saved?["userName"] as? String == "別端末で登録済み", "別端末の名前を保持する")
        check(register(" IT太郎 ", profile: ["userName": "", "level": 2]) == true,
              "名前が未登録のプロフィールには保存できる")
        check(database.saved?["userName"] as? String == "IT太郎" && database.saved?["level"] as? Int == 2,
              "新しい名前だけを保存する")
        check(register("旧データ", profile: ["level": 3]) == true, "名前のない既存データにも登録できる")
        check(register("部分アカウント", profile: nil) == false && database.saved == nil,
              "プロフィールが存在しなければ名前だけのアカウントを作成しない")

        print("Onboarding connectivity checks passed (\(checks) checks)")
    }
}
