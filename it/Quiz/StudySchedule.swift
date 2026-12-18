import Foundation

/// A calendar date rather than a timestamp keeps the chosen exam day stable when travelling.
struct StudySchedule: Codable, Equatable {
    var examDay: DateComponents
    var minutes: Int
    static let choices = [10, 20, 30]

    init(examDate: Date, minutes: Int, calendar: Calendar = LearningDates.calendar()) {
        examDay = calendar.dateComponents([.year, .month, .day], from: examDate)
        self.minutes = minutes
    }

    static func key(owner: String, course: String) -> String { "studyPlan.v1.\(course).\(owner)" }

    static func read(_ data: Data) -> Self? {
        guard let plan = try? JSONDecoder().decode(Self.self, from: data),
              choices.contains(plan.minutes), LearningDates.calendar().date(from: plan.examDay) != nil else { return nil }
        return plan
    }

    func remaining(on now: Date, calendar: Calendar = LearningDates.calendar()) -> Int {
        guard let target = calendar.date(from: examDay) else { return -1 }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: target).day ?? -1
    }

    func countdown(on now: Date) -> String {
        let days = remaining(on: now)
        if days < 0 { return "次の試験日を設定" }
        return days == 0 ? "今日は試験日" : "試験まであと\(days)日"
    }

    var practiceTarget: Int { minutes == 10 ? 4 : minutes == 20 ? 10 : 15 }
    var reviewTarget: Int { minutes == 10 ? 2 : minutes == 20 ? 5 : 8 }

    // Near the exam, reserve more time for repeating missed questions.
    func targets(on now: Date, reviewCount: Int) -> (practice: Int, review: Int) {
        let total = practiceTarget + reviewTarget
        let review = min(max(0, reviewCount), remaining(on: now) <= 7 ? total / 2 : reviewTarget)
        return (total - review, review)
    }
}

/// Keep only today's session IDs and totals on this device. Delivery retries must not add progress.
struct StudyDayProgress: Codable {
    let day: String
    private(set) var counts: [String: Int] = [:]
    private var sessions: Set<String> = []
    private static let lock = NSLock()

    init(day: String) { self.day = day }

    static func key(_ owner: String) -> String { "studyPlan.progress.v1.\(owner)" }

    static func read(_ data: Data, day: String) -> Self {
        guard let value = try? JSONDecoder().decode(Self.self, from: data), value.day == day else {
            return Self(day: day)
        }
        return value
    }

    static func record(user: String, level: String, id: String, answers: Int, day: String,
                       defaults: UserDefaults = .standard) {
        guard !user.isEmpty, !id.isEmpty, answers > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        let storage = key(user)
        var today = read(defaults.data(forKey: storage) ?? Data(), day: day)
        guard today.sessions.insert(id).inserted else { return }
        today.counts[level, default: 0] += answers
        if let data = try? JSONEncoder().encode(today) { defaults.set(data, forKey: storage) }
    }
}

struct StudyWeek {
    let days: [LearningDay]
    let counts: [String: LearningCount]
    let practice: LearningCount
    let reviews: LearningCount
    let change: Int?
    let hasPartialHistory: Bool

    init(history: LearningHistory, exam: AccuracyExam, now: Date, previous: Bool,
         calendar: Calendar = LearningDates.calendar()) {
        let start = LearningDates.weekStart(now, calendar: calendar)
        func week(_ offset: Int) -> [Date] {
            (0..<7).compactMap { calendar.date(byAdding: .day, value: offset * 7 + $0, to: start) }
        }
        func stats(_ dates: [Date]) -> ([String: LearningCount], LearningCount, Bool, [LearningDay]) {
            let values = history.counts(keys: exam.activityKeys, days: dates, calendar: calendar)
            let overall = exam.areaKeys.reduce(LearningCount()) { $0 + (values[$1] ?? LearningCount()) }
            var partial = false
            let activity = dates.map { date -> LearningDay in
                let day = LearningDates.key(date, calendar: calendar)
                let total = exam.activityKeys.reduce(0) { sum, level in
                    let logged = history.daily[day]?[level]?.answers ?? 0
                    let original = history.answers[level]?[day] ?? 0
                    if level != exam.reviewKey && original > logged { partial = true }
                    return sum + max(logged, original)
                }
                return LearningDay(date: date, count: total)
            }
            return (values, overall, partial, activity)
        }
        let offset = previous ? -1 : 0
        let current = stats(week(offset))
        let before = stats(week(offset - 1))
        counts = current.0
        days = current.3
        practice = current.1
        reviews = counts[exam.reviewKey] ?? LearningCount()
        hasPartialHistory = current.2
        if !current.2, !before.2, current.1.answers >= 10, before.1.answers >= 10,
           let new = current.1.rate, let old = before.1.rate {
            change = Int(((new - old) * 100).rounded())
        } else { change = nil }
    }

    func weakest(in exam: AccuracyExam) -> AccuracyArea? {
        AccuracyArea.allCases.filter { counts[exam.key(for: $0)]?.rate != nil }
            .min { (counts[exam.key(for: $0)]?.rate ?? 1) < (counts[exam.key(for: $1)]?.rate ?? 1) }
    }
}
