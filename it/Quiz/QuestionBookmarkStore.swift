import Foundation
import CryptoKit
import FirebaseDatabase

/// 一覧に並べるブックマーク。
struct BookmarkedQuestion: Equatable, Identifiable {
    let id: String
    let question: QuizQuestion
    let bookmarkedAt: Date
}

/// ブックマークを端末に保存し、ログイン中は `users/{uid}/questionBookmarksV1` と同期する。
/// 先に端末へ書くので、オフラインでも操作でき、送れなかった変更は次の同期で送り直す。
final class QuestionBookmarkStore: ObservableObject {
    static let shared = QuestionBookmarkStore()

    @Published private(set) var bookmarks: [BookmarkedQuestion] = []
    private var state = QuestionBookmarkLocalState() {
        didSet {
            bookmarks = state.bookmarks.map {
                BookmarkedQuestion(id: $0.key, question: $0.question,
                                   bookmarkedAt: Date(timeIntervalSince1970: TimeInterval($0.bookmarkedAtMs) / 1000))
            }
        }
    }
    private var loadedUserId: String?
    /// ユーザーが切り替わったら、前のユーザーの通信結果を捨てる。
    private var syncGeneration = UUID()
    private var isPulling = false
    private let defaults: UserDefaults
    private let syncEnabled: Bool
    private let currentUserId: () -> String?

    private static let guestUserId = "guest"

    init(defaults: UserDefaults = .standard, syncEnabled: Bool = true,
         currentUserId: @escaping () -> String? = { AuthManager.shared.currentUserId }) {
        self.defaults = defaults
        self.syncEnabled = syncEnabled
        self.currentUserId = currentUserId
    }

    /// Firebaseのキーに使える固定長の文字列。改訂前後の同じ問題は同じキーになる。
    static func key(for question: QuizQuestion) -> String {
        let questionKey = DailyReviewStore.questionKey(question: question.question, choices: question.choices,
                                                       correctAnswerIndex: question.correctAnswerIndex)
        return SHA256.hash(data: Data(questionKey.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// 画面の描画中に呼ばれるので読み直さない。表示前に `reloadIfUserChanged()` を呼んでおく。
    func isBookmarked(_ question: QuizQuestion) -> Bool {
        state.records[Self.key(for: question)]?.isBookmarked == true
    }

    /// 上限に達した無料ユーザーの追加だけを拒否する。既存分の削除・読み込みは制限しない。
    @discardableResult
    func toggle(_ question: QuizQuestion, subscribed: Bool, now: Date = Date()) -> Bool {
        reloadIfUserChanged()
        let key = Self.key(for: question)
        guard LearningLibraryAccessPolicy.canToggleBookmark(
            count: bookmarks.count, isBookmarked: state.records[key]?.isBookmarked == true,
            subscribed: subscribed
        ) else { return false }
        update(key: key, question: state.records[key]?.isBookmarked == true ? nil : question, now: now)
        return true
    }

    func remove(_ bookmark: BookmarkedQuestion, now: Date = Date()) {
        reloadIfUserChanged()
        update(key: bookmark.id, question: nil, now: now)
    }

    /// 解説画面の表示前に呼ぶ。ログインユーザーが変わっていれば読み直して同期する。
    func reloadIfUserChanged() {
        let userId = activeUserId
        guard userId != loadedUserId else { return }
        loadedUserId = userId
        syncGeneration = UUID()
        isPulling = false
        var loaded = Self.load(userId: userId, defaults: defaults)
        if userId != Self.guestUserId {
            let guest = Self.load(userId: Self.guestUserId, defaults: defaults)
            if !guest.records.isEmpty {
                loaded = QuestionBookmarkSync.absorbing(guest, into: loaded)
                Self.save(QuestionBookmarkLocalState(), userId: Self.guestUserId, defaults: defaults)
            }
        }
        state = loaded
        save()
        pullFromCloud()
    }

    /// 一覧を開いたときに呼ぶ。別の端末での変更を取り込み、未送信の変更を送る。
    func refreshFromCloud() {
        reloadIfUserChanged()
        pullFromCloud()
    }

    private func update(key: String, question: QuizQuestion?, now: Date) {
        state.set(question, key: key, nowMs: QuestionBookmarkRecord.milliseconds(now))
        save()
        push(key)
    }

    // MARK: - Firebase

    private var reference: DatabaseReference? {
        guard syncEnabled, let userId = loadedUserId, userId != Self.guestUserId,
              ReviewStorageKey.isValid(userId) else { return nil }
        return Database.database().reference().child("users").child(userId).child("questionBookmarksV1")
    }

    /// オフラインの間は接続するまで結果が返らない。その間の重複した読み込みはしない。
    private func pullFromCloud() {
        guard let reference, !isPulling else { return }
        isPulling = true
        let generation = syncGeneration
        reference.observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self, generation == self.syncGeneration else { return }
            self.isPulling = false
            self.state = QuestionBookmarkSync.merge(local: self.state,
                                                    remote: QuestionBookmarkSync.records(fromRemote: snapshot.value))
            self.save()
            self.state.pendingKeys.forEach(self.push)
        }, withCancel: { [weak self] _ in
            guard let self, generation == self.syncGeneration else { return }
            self.isPulling = false
        })
    }

    private func push(_ key: String) {
        guard let reference, let record = state.records[key],
              let value = QuestionBookmarkSync.remoteValue(record) else { return }
        let generation = syncGeneration
        reference.child(key).setValue(value) { [weak self] error, _ in
            // 書き込み中にもう一度切り替えた場合は、新しい方の書き込み結果を待つ。
            guard let self, error == nil, generation == self.syncGeneration,
                  self.state.records[key] == record else { return }
            self.state.pendingKeys.remove(key)
            self.save()
        }
    }

    // MARK: - Persistence

    /// 未ログインの間は端末共通の枠に保存し、ログイン後にアカウントへ移す。
    private var activeUserId: String { currentUserId() ?? Self.guestUserId }

    private static func defaultsKey(userId: String) -> String {
        "questionBookmarks.v2.\(userId)"
    }

    private static func load(userId: String, defaults: UserDefaults) -> QuestionBookmarkLocalState {
        guard let data = defaults.data(forKey: defaultsKey(userId: userId)),
              let state = try? JSONDecoder().decode(QuestionBookmarkLocalState.self, from: data) else {
            return QuestionBookmarkLocalState()
        }
        return state
    }

    private static func save(_ state: QuestionBookmarkLocalState, userId: String, defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: defaultsKey(userId: userId))
    }

    private func save() {
        guard let userId = loadedUserId else { return }
        Self.save(state, userId: userId, defaults: defaults)
    }
}
