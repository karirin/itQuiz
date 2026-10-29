import Foundation

private final class ProfileReader {
    typealias Completion = (String?, [[String: Any]]?, Int?, Int?, Int?, Int?) -> Void
    var profileReads = 0
    var otherReads = 0
    var currentUserId: String? = "new-user"
    var userFlag = 0
    var completion: Completion?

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

private final class QuizPlayerProbe {
    let authManager = ProfileReader()
    let connectivity = Connection()
    var isInitialDiagnostic = false
    var isLearningTour = false
    var isUntimedLearningSession: Bool { isInitialDiagnostic || isLearningTour }
    var isReviewQuiz = false
    var isQuizReady = false
    var monsterType = 0
    var userName = ""
    var avator: [[String: Any]] = []
    var userMoney = 0
    var userHp = 100
    var userMaxHp = 100
    var playerHP = 1000
    var userAttack = 30
    var tutorialNum = 0
    var userFlag = 0
    var startTime = Date.distantPast
    var timerStarts = 0

    func startTimer() { timerStarts += 1 }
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
        offline.connectivity.isConnected = false
        offline.prepare()
        check(offline.isQuizReady && offline.authManager.profileReads == 0,
              "通常演習のオフライン開始を維持する")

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

        print("Onboarding connectivity checks passed (\(checks) checks)")
    }
}
