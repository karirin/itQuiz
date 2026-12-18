import Foundation

@main
enum StudyScheduleTests {
    static func main() throws {
        let cal = LearningDates.calendar(timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        func date(_ day: Int) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 14))!
        }
        let today = date(13)
        for (minutes, target, review) in [(10, 6, 2), (20, 15, 5), (30, 23, 8)] {
            let plan = StudySchedule(examDate: date(25), minutes: minutes, calendar: cal)
            precondition(plan.remaining(on: today, calendar: cal) == 12)
            precondition(plan.remaining(on: date(25), calendar: cal) == 0)
            precondition(plan.remaining(on: date(26), calendar: cal) == -1)
            let data = try JSONEncoder().encode(plan)
            precondition(StudySchedule.read(data) == plan)
            precondition(plan.targets(on: today, reviewCount: 0) == (target, 0))
            precondition(plan.targets(on: today, reviewCount: 100) == (target - review, review))
            precondition(plan.targets(on: date(23), reviewCount: 100) == (target - target / 2, target / 2))
            precondition(plan.targets(on: today, reviewCount: 1) == (target - 1, 1))
        }
        precondition(StudySchedule.read(Data()) == nil)
        precondition(StudySchedule.key(owner: "a", course: "it") != StudySchedule.key(owner: "a", course: "info"))
        precondition(StudySchedule.key(owner: "a", course: "it") != StudySchedule.key(owner: "b", course: "it"))
        let name = "StudyScheduleTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        for id in ["one", "one", "two"] {
            StudyDayProgress.record(user: "a", level: "itBasic", id: id, answers: 4, day: "2026-12-13", defaults: defaults)
        }
        let data = defaults.data(forKey: StudyDayProgress.key("a"))!
        precondition(StudyDayProgress.read(data, day: "2026-12-13").counts["itBasic"] == 8)
        precondition(StudyDayProgress.read(data, day: "2026-12-14").counts.isEmpty)
        precondition(defaults.data(forKey: StudyDayProgress.key("b")) == nil)
        var history = LearningHistory()
        history.daily["2026-12-06"] = ["itBasic": LearningCount(answers: 20, correct: 10)]
        history.daily["2026-12-07"] = ["itBasic": LearningCount(answers: 14, correct: 13),
                                       "itStrategy": LearningCount(answers: 6, correct: 2),
                                       "infoBasic": LearningCount(answers: 2, correct: 1)]
        history.daily["2026-12-13"] = ["incorrectITAnswer": LearningCount(answers: 5, correct: 4)]
        func week(_ previous: Bool = false) -> StudyWeek {
            StudyWeek(history: history, exam: .it, now: today, previous: previous, calendar: cal)
        }
        let report = week()
        precondition(report.practice == LearningCount(answers: 20, correct: 15))
        precondition(report.reviews.correct == 4 && report.change == 25)
        precondition(report.days.map(\.count) == [20, 0, 0, 0, 0, 0, 5])
        precondition(report.weakest(in: .it) == .strategy)
        precondition(week(true).practice.correct == 10 && week(true).change == nil)
        history.answers["itBasic"] = ["2026-12-07": 15]
        precondition(week().hasPartialHistory && week().change == nil)
        history = LearningHistory()
        precondition(week().practice.rate == nil && week().weakest(in: .it) == nil)
        print("PASS: study dates, 3 workloads, review caps, account isolation, duplicate sessions, Monday boundaries and weighted rates")
    }
}
