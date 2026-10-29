import Foundation

/// Immutable totals for one completed quiz. The original local date survives retries.
struct LearningStatsEvent: Codable, Equatable, Identifiable {
    let id: String
    let userID: String
    let quizType: String
    let day: String
    let completedAt: Date
    let answers: Int
    let correct: Int

    init?(id: String, userID: String, quizType: String, answers: Int, correct: Int,
          completedAt: Date = Date(), calendar: Calendar = LearningDates.calendar()) {
        let forbidden = CharacterSet(charactersIn: ".#$[]/")
        guard !id.isEmpty, id.utf8.count < 760, id.rangeOfCharacter(from: forbidden) == nil,
              !userID.isEmpty, !quizType.isEmpty, quizType.rangeOfCharacter(from: forbidden) == nil,
              answers > 0 else { return nil }
        self.id = id
        self.userID = userID
        self.quizType = quizType
        self.day = LearningDates.key(completedAt, calendar: calendar)
        self.completedAt = completedAt
        self.answers = answers
        self.correct = min(max(0, correct), answers)
    }
}

enum LearningStatsOutbox {
    private static let lock = NSLock()
    private static func key(_ userID: String) -> String { "learningStatsOutbox.v1.\(userID)" }

    private static func load(_ userID: String, defaults: UserDefaults) -> [LearningStatsEvent] {
        guard let data = defaults.data(forKey: key(userID)) else { return [] }
        return (try? JSONDecoder().decode([LearningStatsEvent].self, from: data)) ?? []
    }

    @discardableResult
    static func enqueue(_ event: LearningStatsEvent, defaults: UserDefaults = .standard) -> Bool {
        lock.lock()
        defer {
            lock.unlock()
            NotificationCenter.default.post(name: Notification.Name("itquiz.learningSyncPending"), object: nil)
        }
        var events = load(event.userID, defaults: defaults)
        // Repeated completion callbacks cannot replace a session already in flight.
        if let existing = events.first(where: { $0.id == event.id }) { return existing == event }
        events.append(event)
        guard let data = try? JSONEncoder().encode(events) else { return false }
        defaults.set(data, forKey: key(event.userID))
        return true
    }

    static func pending(userID: String, defaults: UserDefaults = .standard) -> [LearningStatsEvent] {
        lock.lock(); defer { lock.unlock() }
        return load(userID, defaults: defaults).sorted { $0.completedAt < $1.completedAt }
    }

    static func acknowledge(_ event: LearningStatsEvent, defaults: UserDefaults = .standard) {
        lock.lock(); defer { lock.unlock() }
        var events = load(event.userID, defaults: defaults)
        events.removeAll { $0 == event }
        guard let data = try? JSONEncoder().encode(events) else { return }
        defaults.set(data, forKey: key(event.userID))
    }
}

/// Each destination records its receipt in the SAME Firebase transaction as its
/// counters. If only one destination succeeds, retrying both never double-counts.
enum LearningStatsMutation {
    enum Destination { case rates, answers }
    static let receiptsKey = "_learningSessionReceipts"

    static func apply(_ event: LearningStatsEvent, to value: Any?, destination: Destination) -> [String: Any]? {
        guard var root = dictionary(value), var receipts = dictionary(root[receiptsKey]) else { return nil }
        // Legacy monthly rankings inspect date-shaped keys in every category.
        // Receipt keys must never resemble a learning date, even for a custom ID.
        let receiptID = "session_\(event.id)"
        if receipts[receiptID] != nil { return root }

        switch destination {
        case .rates:
            guard let total = increment(root[event.quizType], event: event),
                  var days = dictionary(root[LearningAnalyticsServicePath.daily]),
                  var day = dictionary(days[event.day]),
                  let dated = increment(day[event.quizType], event: event) else { return nil }
            root[event.quizType] = total
            day[event.quizType] = dated
            days[event.day] = day
            root[LearningAnalyticsServicePath.daily] = days
        case .answers:
            guard var level = dictionary(root[event.quizType]), let count = integer(level[event.day]) else { return nil }
            level[event.day] = count + event.answers
            root[event.quizType] = level
        }
        // Int keeps the legacy answers/{uid}/{level}/{day}: Int shape readable.
        receipts[receiptID] = 1
        root[receiptsKey] = receipts
        return root
    }

    private static func dictionary(_ value: Any?) -> [String: Any]? {
        if value == nil || value is NSNull { return [:] }
        return value as? [String: Any]
    }

    private static func integer(_ value: Any?) -> Int? {
        if value == nil || value is NSNull { return 0 }
        return value as? Int
    }

    private static func increment(_ value: Any?, event: LearningStatsEvent) -> [String: Any]? {
        guard var counts = dictionary(value), let answers = integer(counts["answer"]),
              let correct = integer(counts["correct"]) else { return nil }
        counts["answer"] = answers + event.answers
        counts["correct"] = correct + event.correct
        return counts
    }
}

/// Shared with the Firebase adapter without importing Firebase in model tests.
enum LearningAnalyticsServicePath {
    static let daily = "_analysisDays"
}

/// Transport-independent drain used by the app and deterministic retry tests.
@MainActor
struct LearningSyncBatch {
    enum Outcome { case complete, retry, interrupted }
    var defaults: UserDefaults = .standard
    var isActive: () -> Bool
    var isSubscribed: () -> Bool
    var uploadReview: (LocalScheduledReview, String) async -> Bool
    var uploadDay: (String, Double, String) async -> Bool
    var uploadStats: (LearningStatsEvent, LearningStatsMutation.Destination) async -> Bool

    func drain(userID: String, reviewsReady: Bool = true) async -> Outcome {
        var failed = !reviewsReady
        if reviewsReady {
            while let record = LocalReviewScheduleStore.pendingRecords(userID: userID, subscribed: isSubscribed(),
                                                                       defaults: defaults).first {
                guard isActive() else { return .interrupted }
                let success = await uploadReview(record, userID)
                guard isActive() else { return .interrupted }
                guard success else { failed = true; break }
                LocalReviewScheduleStore.acknowledge(record, remoteID: record.remoteID ?? "local_\(record.id)",
                                                     userID: userID, defaults: defaults)
            }
            let canSyncDays = isSubscribed() || LocalReviewScheduleStore.records(userID: userID, defaults: defaults)
                .contains { $0.remoteID != nil }
            if !failed && canSyncDays {
                for (day, completedAt) in LocalReviewScheduleStore.pendingDays(userID: userID, defaults: defaults)
                    .sorted(by: { $0.key < $1.key }) {
                    guard isActive() else { return .interrupted }
                    let success = await uploadDay(day, completedAt, userID)
                    guard isActive() else { return .interrupted }
                    guard success else { failed = true; break }
                    LocalReviewScheduleStore.acknowledgeDay(day, completedAt: completedAt, userID: userID, defaults: defaults)
                }
            }
        }
        while let event = LearningStatsOutbox.pending(userID: userID, defaults: defaults).first {
            for destination in [LearningStatsMutation.Destination.rates, .answers] {
                guard isActive() else { return .interrupted }
                let success = await uploadStats(event, destination)
                guard isActive() else { return .interrupted }
                guard success else { return .retry }
            }
            LearningStatsOutbox.acknowledge(event, defaults: defaults)
        }
        return failed ? .retry : .complete
    }
}
