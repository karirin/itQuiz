import Foundation
#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

enum OtomoWeekTaskKind: Equatable {
    case retry(QuizQuestion)
    case newThree
    case warmupOne
}

struct OtomoWeekOffer: Identifiable, Equatable {
    let day: Int
    let kind: OtomoWeekTaskKind
    var id: Int { day }
}

/// Assignment is made at initial completion, before it is known whether the learner will return.
final class OtomoWeekExperiment: @unchecked Sendable {
    enum Arm: String, Codable { case control, bubble }

    struct Event: Equatable {
        let name: String
        let day: Int
    }

    static let shared = OtomoWeekExperiment()
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    private struct Daily: Codable, Equatable {
        var answered = false
        var hadMistake = false
        var firstMistake: QuizQuestion?
        var revisitedApp = false
        var visitedHome = false
        var answeredAfterHome = false
        var startedTask = false
        var finishedTask = false
        var taskQuestions: [QuizQuestion] = []
        var taskAnswerCount = 0
        var taskCorrectCount = 0

        mutating func answer(_ question: QuizQuestion?, correct: Bool, day: Int) -> [String] {
            answered = true
            if !correct {
                hadMistake = true
                if firstMistake == nil, let question, question.hasValidAnswer { firstMistake = question }
            }
            guard day >= 1, visitedHome, !answeredAfterHome else { return [] }
            answeredAfterHome = true
            return [day == 1 ? "d1_answer" : "answer"]
        }
    }

    private struct Participant: Codable {
        let completedAt: Date
        let arm: Arm
        var days: [Int: Daily]

        func day(at date: Date) -> Int? {
            let calendar = OtomoWeekExperiment.calendar
            return calendar.dateComponents([.day], from: calendar.startOfDay(for: completedAt),
                                           to: calendar.startOfDay(for: date)).day
        }

        func event(_ action: String, on day: Int) -> Event {
            Event(name: "otw1_\(arm.rawValue)_\(action)", day: day)
        }

        func offer(on day: Int) -> OtomoWeekOffer? {
            guard arm == .bubble, (1...7).contains(day), days[day]?.finishedTask != true else { return nil }
            let yesterday = days[day - 1]
            let kind: OtomoWeekTaskKind
            if let question = yesterday?.firstMistake {
                kind = .retry(question)
            } else if yesterday?.answered == true && yesterday?.hadMistake == false {
                kind = .newThree
            } else {
                kind = .warmupOne
            }
            return OtomoWeekOffer(day: day, kind: kind)
        }
    }

    private let defaults: UserDefaults
    private let chooseArm: () -> Arm
    private let emit: (Event) -> Void
    private let lock = NSLock()
    private var cachedUser: String?
    private var cachedParticipant: Participant?

    init(defaults: UserDefaults = .standard,
         chooseArm: @escaping () -> Arm = { Bool.random() ? .control : .bubble },
         emit: @escaping (Event) -> Void = OtomoWeekExperiment.log) {
        self.defaults = defaults
        self.chooseArm = chooseArm
        self.emit = emit
    }

    static func log(_ event: Event) {
        #if canImport(FirebaseAnalytics)
        Analytics.logEvent(event.name, parameters: ["experiment_day": event.day])
        #endif
    }

    private func key(_ userID: String) -> String { "otomo.week.v1.\(userID)" }

    // All cache and storage access is serialized; a normal home redraw reads memory only.
    private func load(_ userID: String) -> Participant? {
        if cachedUser == userID { return cachedParticipant }
        cachedUser = userID
        cachedParticipant = defaults.data(forKey: key(userID)).flatMap { try? JSONDecoder().decode(Participant.self, from: $0) }
        return cachedParticipant
    }

    @discardableResult private func save(_ participant: Participant, for userID: String) -> Bool {
        guard let data = try? JSONEncoder().encode(participant) else { return false }
        defaults.set(data, forKey: key(userID))
        cachedUser = userID
        cachedParticipant = participant
        return true
    }

    func enroll(userID: String, completedAt: Date, initialMistake: QuizQuestion?, initialHadMistakes: Bool) {
        guard !userID.isEmpty else { return }
        let event: Event? = lock.withLock {
            guard load(userID) == nil else { return nil }
            var initial = Daily()
            initial.answered = true
            initial.hadMistake = initialHadMistakes || initialMistake != nil
            if let initialMistake, initialMistake.hasValidAnswer { initial.firstMistake = initialMistake }
            let participant = Participant(completedAt: completedAt, arm: chooseArm(), days: [0: initial])
            return save(participant, for: userID) ? participant.event("enroll", on: 0) : nil
        }
        if let event { emit(event) }
    }

    /// Transfer the guest's existing assignment and observations once when the app binds the guest plan.
    func migrateGuest(from guest: String, to userID: String) {
        guard !guest.isEmpty, !userID.isEmpty, guest != userID else { return }
        lock.withLock {
            guard let guestState = load(guest) else { return }
            if load(userID) == nil, !save(guestState, for: userID) { return }
            defaults.removeObject(forKey: key(guest))
        }
    }

    func offer(userID: String, now: Date = Date()) -> OtomoWeekOffer? {
        guard !userID.isEmpty else { return nil }
        return lock.withLock {
            guard let participant = load(userID), let day = participant.day(at: now) else { return nil }
            return participant.offer(on: day)
        }
    }

    private func update(_ userID: String, at now: Date,
                        change: (Participant, Int, inout Daily) -> [String]) {
        guard !userID.isEmpty else { return }
        let events: [Event] = lock.withLock {
            guard var participant = load(userID), let day = participant.day(at: now), (0...7).contains(day) else { return [] }
            let previous = participant.days[day] ?? Daily()
            var daily = previous
            let actions = change(participant, day, &daily)
            guard daily != previous else { return [] }
            participant.days[day] = daily
            guard save(participant, for: userID) else { return [] }
            return actions.map { participant.event($0, on: day) }
        }
        events.forEach(emit)
    }

    func recordActive(userID: String, now: Date = Date()) {
        update(userID, at: now) { _, day, daily in
            guard day == 7, !daily.revisitedApp else { return [] }
            daily.revisitedApp = true
            return ["d7_active"]
        }
    }

    func recordHome(userID: String, now: Date = Date()) {
        update(userID, at: now) { _, day, daily in
            guard day >= 1, !daily.visitedHome else { return [] }
            daily.visitedHome = true
            switch day {
            case 1: return ["d1_home"]
            case 7: return ["d7_home"]
            default: return ["home"]
            }
        }
    }

    /// Question may be nil for modes without a replayable multiple-choice item. A miss there never counts as a perfect day.
    func recordAnswer(userID: String, question: QuizQuestion?, correct: Bool, now: Date = Date()) {
        update(userID, at: now) { _, day, daily in
            daily.answer(question, correct: correct, day: day)
        }
    }

    /// Selection is persisted once per day. The factory receives previously issued bubble questions
    /// so that it can omit them while sampling its question bank.
    func remainingQuestions(userID: String, day: Int, now: Date = Date(),
                            make: ([QuizQuestion]) -> [QuizQuestion]) -> [QuizQuestion] {
        guard !userID.isEmpty else { return [] }
        return lock.withLock {
            guard var participant = load(userID), participant.day(at: now) == day,
                  let offer = participant.offer(on: day) else { return [] }
            var daily = participant.days[day] ?? Daily()
            if daily.taskQuestions.isEmpty {
                switch offer.kind {
                case .retry(let question):
                    daily.taskQuestions = [question]
                case .newThree, .warmupOne:
                    let previous = participant.days.values.flatMap(\.taskQuestions)
                    let count = offer.kind == .newThree ? 3 : 1
                    let selection = Array(make(previous).prefix(count))
                    guard selection.count == count, selection.allSatisfy(\.hasValidAnswer),
                          Set(selection.map(\.question)).count == count else { return [] }
                    daily.taskQuestions = selection
                }
                participant.days[day] = daily
                guard save(participant, for: userID) else { return [] }
            }
            return Array(daily.taskQuestions.dropFirst(daily.taskAnswerCount))
        }
    }

    func taskProgress(userID: String, day: Int) -> (answered: Int, correct: Int) {
        lock.withLock {
            guard let daily = load(userID)?.days[day] else { return (0, 0) }
            return (daily.taskAnswerCount, daily.taskCorrectCount)
        }
    }

    func recordStart(userID: String, day: Int, now: Date = Date()) {
        update(userID, at: now) { participant, today, daily in
            guard day == today, participant.offer(on: day) != nil, !daily.taskQuestions.isEmpty, !daily.startedTask else { return [] }
            daily.startedTask = true
            return ["start"]
        }
    }

    /// One write commits both the replay cursor and the metrics used equally in both arms.
    func recordTaskAnswer(userID: String, day: Int, question: QuizQuestion, correct: Bool, now: Date = Date()) {
        update(userID, at: now) { participant, today, daily in
            guard day == today, participant.arm == .bubble, daily.startedTask, !daily.finishedTask,
                  daily.taskQuestions.indices.contains(daily.taskAnswerCount),
                  daily.taskQuestions[daily.taskAnswerCount] == question else { return [] }
            var actions = daily.answer(question, correct: correct, day: day)
            daily.taskAnswerCount += 1
            if correct { daily.taskCorrectCount += 1 }
            if daily.taskAnswerCount == daily.taskQuestions.count {
                daily.finishedTask = true
                actions.append("finish")
            }
            return actions
        }
    }
}
