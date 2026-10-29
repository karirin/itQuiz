import Foundation

enum ReviewPromptSource: String {
    case normalClear = "normal_clear"
    case storyVictory = "story_victory"
}

/// 学習成果の直後に依頼するための端末内の判定。旧バージョンの依頼履歴も引き継ぐ。
final class AppReviewPolicy {
    private enum Key {
        static let firstUse = "review.firstEligibleUseDate"
        static let completedCount = "review.completedQuizCount"
        static let learningDays = "review.learningDays"
        static let lastVersion = "review.lastRequestedVersion"
        static let requestDates = "review.requestDates"
    }

    private let defaults: UserDefaults
    private let calendar: Calendar
    let currentVersion: String
    private let day: TimeInterval = 24 * 60 * 60

    init(defaults: UserDefaults = .standard,
         currentVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
         calendar: Calendar = .current) {
        self.defaults = defaults
        self.currentVersion = currentVersion
        self.calendar = calendar
    }

    var completedQuizCount: Int { defaults.integer(forKey: Key.completedCount) }

    func recordAppUse(now: Date = Date()) {
        guard defaults.object(forKey: Key.firstUse) == nil else { return }
        defaults.set(now, forKey: Key.firstUse)
    }

    func recordQuizCompletion(source: ReviewPromptSource, correctCount: Int,
                              questionCount: Int, didCompleteGoal: Bool,
                              now: Date = Date()) -> Bool {
        guard questionCount > 0, (0...questionCount).contains(correctCount) else { return false }
        recordAppUse(now: now)
        defaults.set(completedQuizCount + 1, forKey: Key.completedCount)

        var days = defaults.array(forKey: Key.learningDays) as? [Date] ?? []
        if !days.contains(where: { calendar.isDate($0, inSameDayAs: now) }) {
            days.append(calendar.startOfDay(for: now))
            defaults.set(Array(days.suffix(7)), forKey: Key.learningDays)
        }

        // 今日の3問も対象。初回診断は呼び出し元で除外する。
        guard didCompleteGoal, questionCount >= 3 else { return false }
        if source == .normalClear && Double(correctCount) / Double(questionCount) < 0.8 {
            return false
        }
        return isEligible(now: now)
    }

    func isEligible(now: Date = Date()) -> Bool {
        guard let firstUse = defaults.object(forKey: Key.firstUse) as? Date,
              now.timeIntervalSince(firstUse) >= 3 * day,
              completedQuizCount >= 3,
              (defaults.array(forKey: Key.learningDays) as? [Date] ?? []).count >= 2,
              defaults.string(forKey: Key.lastVersion) != currentVersion else { return false }

        let dates = recentRequestDates(at: now)
        guard dates.count < 3 else { return false }
        return dates.max().map { now.timeIntervalSince($0) >= 120 * day } ?? true
    }

    @discardableResult
    func markReviewRequested(now: Date = Date()) -> Bool {
        guard isEligible(now: now) else { return false }
        defaults.set(recentRequestDates(at: now) + [now], forKey: Key.requestDates)
        defaults.set(currentVersion, forKey: Key.lastVersion)
        return true
    }

    func daysSinceFirstUse(at now: Date) -> Int {
        guard let firstUse = defaults.object(forKey: Key.firstUse) as? Date else { return 0 }
        return max(0, calendar.dateComponents([.day], from: firstUse, to: now).day ?? 0)
    }

    private func recentRequestDates(at now: Date) -> [Date] {
        let dates = defaults.array(forKey: Key.requestDates) as? [Date] ?? []
        return dates.filter { now.timeIntervalSince($0) < 365 * day }
    }
}
