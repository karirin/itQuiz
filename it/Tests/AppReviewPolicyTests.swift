import Foundation

@main
struct AppReviewPolicyTests {
    static let day: TimeInterval = 24 * 60 * 60

    static func main() {
        let suite = "AppReviewPolicyTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 9 * 60 * 60)!
        let start = ISO8601DateFormatter().date(from: "2026-10-01T12:00:00+09:00")!
        let policy = AppReviewPolicy(defaults: defaults, currentVersion: "1.0", calendar: calendar)

        func complete(_ now: Date, correct: Int = 4, total: Int = 5,
                      goal: Bool = true, source: ReviewPromptSource = .normalClear) -> Bool {
            policy.recordQuizCompletion(source: source, correctCount: correct,
                                        questionCount: total, didCompleteGoal: goal, now: now)
        }

        // 起動から計測し、再起動で利用開始日を上書きしない。
        policy.recordAppUse(now: start)
        policy.recordAppUse(now: start.addingTimeInterval(day))
        assert(!complete(start))
        assert(!complete(start.addingTimeInterval(day)))
        assert(!complete(start.addingTimeInterval(3 * day - 1)))
        let eligibleDate = start.addingTimeInterval(3 * day)
        assert(complete(eligibleDate))
        assert(policy.daysSinceFirstUse(at: eligibleDate) == 3)

        // 失敗・低得点・短すぎる結果では依頼しない。今日の3問全問正解は対象。
        assert(!complete(eligibleDate, correct: 3))
        assert(!complete(eligibleDate, goal: false))
        assert(!complete(eligibleDate, correct: 2, total: 2))
        assert(complete(eligibleDate, correct: 3, total: 3))
        assert(!complete(eligibleDate, correct: 2, total: 3))
        assert(complete(eligibleDate, correct: 2, total: 5, source: .storyVictory))
        assert(!complete(eligibleDate, goal: false, source: .storyVictory))
        let count = policy.completedQuizCount
        assert(!complete(eligibleDate, correct: 0, total: 0))
        assert(!complete(eligibleDate, correct: 6))
        assert(policy.completedQuizCount == count)

        // 依頼直前の再判定で、複数画面からの二重依頼と再起動後の再依頼を防ぐ。
        assert(policy.markReviewRequested(now: eligibleDate))
        assert(!policy.markReviewRequested(now: eligibleDate))
        let relaunched = AppReviewPolicy(defaults: defaults, currentVersion: "1.0", calendar: calendar)
        assert(!relaunched.isEligible(now: eligibleDate.addingTimeInterval(7 * day - 1)))
        assert(relaunched.isEligible(now: eligibleDate.addingTimeInterval(7 * day)))

        // バージョンを更新しても7日を空ける。表示回数の制限はStoreKitに任せる。
        let v2 = AppReviewPolicy(defaults: defaults, currentVersion: "2.0", calendar: calendar)
        assert(!v2.isEligible(now: eligibleDate.addingTimeInterval(7 * day - 1)))
        let second = eligibleDate.addingTimeInterval(7 * day)
        assert(v2.markReviewRequested(now: second))
        let v3 = AppReviewPolicy(defaults: defaults, currentVersion: "3.0", calendar: calendar)
        assert(v3.markReviewRequested(now: second.addingTimeInterval(7 * day)))
        let v4 = AppReviewPolicy(defaults: defaults, currentVersion: "4.0", calendar: calendar)
        assert(!v4.isEligible(now: eligibleDate.addingTimeInterval(21 * day - 1)))
        assert(v4.markReviewRequested(now: eligibleDate.addingTimeInterval(21 * day)))
        assert(!v4.markReviewRequested(now: eligibleDate.addingTimeInterval(21 * day)))
        assert(v4.isEligible(now: eligibleDate.addingTimeInterval(365 * day)))

        // 旧実装のキーをそのまま引き継ぐ。初日だけ大量に解いても依頼しない。
        defaults.removePersistentDomain(forName: suite)
        defaults.set(start, forKey: "review.firstEligibleUseDate")
        defaults.set(10, forKey: "review.completedQuizCount")
        assert(!complete(eligibleDate))
        assert(!complete(eligibleDate))
        assert(complete(eligibleDate.addingTimeInterval(day)))
        defaults.set([eligibleDate], forKey: "review.requestDates")
        defaults.set("previous", forKey: "review.lastRequestedVersion")
        assert(!policy.isEligible(now: eligibleDate.addingTimeInterval(day)))
        assert(policy.isEligible(now: eligibleDate.addingTimeInterval(7 * day)))
        print("AppReviewPolicyTests passed")
    }
}
