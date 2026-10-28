import Foundation

// xcrun swiftc -swift-version 5 it/Tests/QuestionBookmarkSyncTests.swift it/Quiz/QuestionBookmarkSync.swift it/Quiz/QuizQuestion.swift -o /tmp/bookmark-tests && /tmp/bookmark-tests
@main
struct QuestionBookmarkSyncTests {
    static func main() {
        let question = QuizQuestion(question: "RAMの役割は？", choices: ["保存", "一時記憶"], correctAnswerIndex: 1, explanation: "")
        func bookmarked(at ms: Int64) -> QuestionBookmarkRecord {
            QuestionBookmarkRecord(question: question, bookmarkedAtMs: ms, updatedAtMs: ms)
        }
        func removed(at ms: Int64) -> QuestionBookmarkRecord {
            QuestionBookmarkRecord(question: nil, bookmarkedAtMs: 0, updatedAtMs: ms)
        }

        // 外したときは最初にブックマークした日時を残し、付け直すと新しい日時になる。
        var state = QuestionBookmarkLocalState()
        state.set(question, key: "a", nowMs: 100)
        state.set(question, key: "a", nowMs: 150)
        assert(state.records["a"]?.bookmarkedAtMs == 100)
        state.set(nil, key: "a", nowMs: 200)
        assert(state.bookmarks.isEmpty && state.records["a"]?.bookmarkedAtMs == 100 && state.pendingKeys == ["a"])
        state.set(question, key: "a", nowMs: 300)
        assert(state.records["a"]?.bookmarkedAtMs == 300)

        // 別の端末で後から外した記録は、端末の古いブックマークより優先する。
        var local = QuestionBookmarkLocalState(records: ["a": bookmarked(at: 100)], pendingKeys: [])
        var merged = QuestionBookmarkSync.merge(local: local, remote: ["a": removed(at: 200)])
        assert(merged.bookmarks.isEmpty && merged.pendingKeys.isEmpty)

        // 未送信の新しい変更はリモートで上書きせず、送り直す。
        local = QuestionBookmarkLocalState(records: ["a": removed(at: 300)], pendingKeys: ["a"])
        merged = QuestionBookmarkSync.merge(local: local, remote: ["a": bookmarked(at: 200)])
        assert(merged.records["a"] == removed(at: 300) && merged.pendingKeys == ["a"])

        // 送信済みと同じ記録は送信待ちから外し、リモートにない記録は送る。
        local = QuestionBookmarkLocalState(records: ["a": bookmarked(at: 100), "b": bookmarked(at: 50)], pendingKeys: ["a"])
        merged = QuestionBookmarkSync.merge(local: local, remote: ["a": bookmarked(at: 100), "c": bookmarked(at: 400)])
        assert(merged.pendingKeys == ["b"])
        assert(merged.bookmarks.map(\.key) == ["c", "a", "b"])

        // ログイン前の新しい記録だけアカウントへ移す。
        let guest = QuestionBookmarkLocalState(records: ["a": removed(at: 50), "d": bookmarked(at: 60)], pendingKeys: [])
        let account = QuestionBookmarkSync.absorbing(guest, into: QuestionBookmarkLocalState(records: ["a": bookmarked(at: 100)]))
        assert(account.records["a"] == bookmarked(at: 100) && account.records["d"] == bookmarked(at: 60))
        assert(account.pendingKeys == ["d"])

        // Firebaseとの変換で値が変わらず、壊れた記録は読み飛ばす。
        let remote: [String: Any] = [
            "a": QuestionBookmarkSync.remoteValue(bookmarked(at: 100))!,
            "b": QuestionBookmarkSync.remoteValue(removed(at: 200))!,
            "broken": ["updatedAtMs": "x"],
            "invalidAnswer": ["question": ["question": "Q", "choices": ["A"], "correctAnswerIndex": 3, "explanation": ""],
                              "bookmarkedAtMs": 1, "updatedAtMs": 1],
        ]
        let decoded = QuestionBookmarkSync.records(fromRemote: remote)
        assert(decoded == ["a": bookmarked(at: 100), "b": removed(at: 200)])

        print("QuestionBookmarkSyncTests passed")
    }
}
