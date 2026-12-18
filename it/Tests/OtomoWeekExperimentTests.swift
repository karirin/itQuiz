import Foundation

@main
struct OtomoWeekExperimentTests {
    static func main() {
        let suite = "OtomoWeekExperimentTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let formatter = ISO8601DateFormatter()
        let start = formatter.date(from: "2026-12-01T14:59:59Z")!  // 23:59:59 JST
        let next = start.addingTimeInterval(1)
        func day(_ number: Int) -> Date { next.addingTimeInterval(Double(number - 1) * 86_400) }
        let questions = (1...6).map {
            QuizQuestion(id: "q\($0)", question: "設問\($0)", choices: ["甲", "乙", "丙", "丁"],
                         correctAnswerIndex: 1, explanation: "解説\($0)", sourceQuizLevel: "IT")
        }
        var events = [OtomoWeekExperiment.Event]()
        let bubble = OtomoWeekExperiment(defaults: defaults, chooseArm: { .bubble }, emit: { events.append($0) })
        let user = "sample-a"
        let guest = "guest"
        bubble.enroll(userID: guest, completedAt: start, initialMistake: questions[0], initialHadMistakes: true)
        bubble.enroll(userID: guest, completedAt: next, initialMistake: nil, initialHadMistakes: false)
        bubble.recordHome(userID: guest, now: start)
        assert(events.map(\.name) == ["otw1_bubble_enroll"])
        assert(bubble.offer(userID: guest, now: start) == nil)
        assert(bubble.offer(userID: guest, now: next)?.kind == .retry(questions[0]))
        bubble.migrateGuest(from: guest, to: user)
        assert(bubble.offer(userID: guest, now: next) == nil)
        assert(bubble.offer(userID: user, now: next)?.day == 1)

        bubble.recordAnswer(userID: user, question: questions[1], correct: true, now: next)
        assert(events.count == 1) // An answer via another entry point before home is not part of the home funnel.
        bubble.recordHome(userID: user, now: next)
        bubble.recordHome(userID: user, now: next)
        assert(bubble.remainingQuestions(userID: user, day: 1, now: next) { _ in fatalError("use stored mistake") } == [questions[0]])
        bubble.recordStart(userID: user, day: 1, now: next)
        bubble.recordStart(userID: user, day: 1, now: next)
        bubble.recordTaskAnswer(userID: user, day: 1, question: questions[0], correct: true, now: next)
        bubble.recordTaskAnswer(userID: user, day: 1, question: questions[0], correct: true, now: next)
        assert(events.map(\.name) == ["otw1_bubble_enroll", "otw1_bubble_d1_home", "otw1_bubble_start",
                                     "otw1_bubble_d1_answer", "otw1_bubble_finish"])
        assert(bubble.offer(userID: user, now: next) == nil)

        let reopened = OtomoWeekExperiment(defaults: defaults, chooseArm: { fatalError("must persist allocation") },
                                           emit: { events.append($0) })
        assert(reopened.offer(userID: user, now: day(2))?.kind == .newThree)
        reopened.recordHome(userID: user, now: day(2))
        let fresh = Array(questions[1...3])
        assert(reopened.remainingQuestions(userID: user, day: 2, now: day(2)) { previous in
            assert(previous == [questions[0]])
            return fresh
        } == fresh)
        reopened.recordStart(userID: user, day: 2, now: day(2))
        reopened.recordTaskAnswer(userID: user, day: 2, question: fresh[2], correct: true, now: day(2))
        assert(reopened.taskProgress(userID: user, day: 2) == (0, 0)) // Out-of-order answer.
        reopened.recordTaskAnswer(userID: user, day: 2, question: fresh[0], correct: true, now: day(2))
        let resumed = OtomoWeekExperiment(defaults: defaults, emit: { events.append($0) })
        assert(resumed.remainingQuestions(userID: user, day: 2, now: day(2)) { _ in fatalError("don't reshuffle") } == Array(fresh.dropFirst()))
        assert(resumed.taskProgress(userID: user, day: 2) == (1, 1))
        resumed.recordTaskAnswer(userID: user, day: 2, question: fresh[1], correct: false, now: day(2))
        resumed.recordTaskAnswer(userID: user, day: 2, question: fresh[2], correct: true, now: day(2))
        assert(resumed.taskProgress(userID: user, day: 2) == (3, 2))
        assert(resumed.offer(userID: user, now: day(3))?.kind == .retry(fresh[1]))
        assert(resumed.offer(userID: user, now: day(4))?.kind == .warmupOne) // No answers on day 3.
        resumed.recordAnswer(userID: user, question: nil, correct: false, now: day(4))
        assert(resumed.offer(userID: user, now: day(5))?.kind == .warmupOne) // No invented wrong item or perfect score.
        resumed.recordAnswer(userID: user, question: questions[5], correct: false, now: day(4))
        assert(resumed.offer(userID: user, now: day(5))?.kind == .retry(questions[5]))
        assert(resumed.offer(userID: user, now: day(7)) != nil)
        resumed.recordActive(userID: user, now: day(6))
        resumed.recordActive(userID: user, now: day(7))
        resumed.recordActive(userID: user, now: day(7))
        assert(events.filter { $0.name == "otw1_bubble_d7_active" }.count == 1)
        resumed.recordHome(userID: user, now: day(7))
        assert(resumed.offer(userID: user, now: day(8)) == nil)
        resumed.recordHome(userID: user, now: day(8))
        assert(events.last == .init(name: "otw1_bubble_d7_home", day: 7))

        let control = OtomoWeekExperiment(defaults: defaults, chooseArm: { .control }, emit: { events.append($0) })
        let other = "sample-b"
        control.enroll(userID: other, completedAt: start, initialMistake: nil, initialHadMistakes: false)
        assert(control.offer(userID: other, now: next) == nil)
        assert(control.remainingQuestions(userID: other, day: 1, now: next) { _ in fatalError("no intervention") }.isEmpty)
        control.recordHome(userID: other, now: next)
        control.recordAnswer(userID: other, question: questions[2], correct: false, now: next)
        control.recordAnswer(userID: other, question: questions[3], correct: true, now: next)
        control.recordHome(userID: other, now: day(7))
        assert(Array(events.suffix(4)).map(\.name) == ["otw1_control_enroll", "otw1_control_d1_home",
                                                     "otw1_control_d1_answer", "otw1_control_d7_home"])
        bubble.enroll(userID: guest, completedAt: start, initialMistake: nil, initialHadMistakes: false)
        bubble.migrateGuest(from: guest, to: other)
        assert(bubble.offer(userID: other, now: next) == nil)
        assert(bubble.offer(userID: guest, now: next) == nil)
        print("Otomo week experiment checks passed")
    }
}
