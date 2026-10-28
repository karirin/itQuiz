import Foundation

/// 端末とFirebaseで共有するブックマーク1件。外した問題も、別端末の古い記録で復活しないよう日時だけ残す。
struct QuestionBookmarkRecord: Codable, Equatable {
    /// nil は「外した」記録。
    var question: QuizQuestion?
    var bookmarkedAtMs: Int64
    var updatedAtMs: Int64

    var isBookmarked: Bool { question != nil }

    static func milliseconds(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
}

/// ユーザーごとの端末保存。`pendingKeys` はまだFirebaseに書き込めていない変更。
struct QuestionBookmarkLocalState: Codable, Equatable {
    var records: [String: QuestionBookmarkRecord] = [:]
    var pendingKeys: Set<String> = []

    /// 表示用。外した記録を除き、新しくブックマークした順。
    var bookmarks: [(key: String, question: QuizQuestion, bookmarkedAtMs: Int64)] {
        records.compactMap { key, record in record.question.map { (key, $0, record.bookmarkedAtMs) } }
            .sorted { $0.bookmarkedAtMs != $1.bookmarkedAtMs ? $0.bookmarkedAtMs > $1.bookmarkedAtMs : $0.key < $1.key }
    }

    mutating func set(_ question: QuizQuestion?, key: String, nowMs: Int64) {
        let bookmarkedAtMs = question != nil && records[key]?.isBookmarked != true ? nowMs : records[key]?.bookmarkedAtMs ?? nowMs
        records[key] = QuestionBookmarkRecord(question: question, bookmarkedAtMs: bookmarkedAtMs, updatedAtMs: nowMs)
        pendingKeys.insert(key)
    }
}

enum QuestionBookmarkSync {
    /// 問題ごとに更新日時が新しい方を採る。端末の方が新しい、またはリモートにない記録は送信待ちにする。
    static func merge(local: QuestionBookmarkLocalState, remote: [String: QuestionBookmarkRecord]) -> QuestionBookmarkLocalState {
        var merged = local
        for (key, remoteRecord) in remote {
            guard let localRecord = local.records[key], localRecord.updatedAtMs > remoteRecord.updatedAtMs else {
                merged.records[key] = remoteRecord
                merged.pendingKeys.remove(key)
                continue
            }
            merged.pendingKeys.insert(key)
        }
        for key in local.records.keys where remote[key] == nil {
            merged.pendingKeys.insert(key)
        }
        return merged
    }

    /// ログイン前に端末へ保存した分をアカウントへ移す。
    static func absorbing(_ guest: QuestionBookmarkLocalState, into account: QuestionBookmarkLocalState) -> QuestionBookmarkLocalState {
        var merged = account
        for (key, record) in guest.records where record.updatedAtMs > account.records[key]?.updatedAtMs ?? .min {
            merged.records[key] = record
            merged.pendingKeys.insert(key)
        }
        return merged
    }

    // MARK: - Firebase values

    static func remoteValue(_ record: QuestionBookmarkRecord) -> Any? {
        guard let data = try? JSONEncoder().encode(record) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    /// 壊れた記録は読み飛ばす。
    static func records(fromRemote value: Any?) -> [String: QuestionBookmarkRecord] {
        guard let children = value as? [String: Any] else { return [:] }
        return children.reduce(into: [:]) { result, child in
            guard JSONSerialization.isValidJSONObject(child.value),
                  let data = try? JSONSerialization.data(withJSONObject: child.value),
                  let record = try? JSONDecoder().decode(QuestionBookmarkRecord.self, from: data),
                  record.question?.hasValidAnswer != false else { return }
            result[child.key] = record
        }
    }
}
