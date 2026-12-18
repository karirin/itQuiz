import Foundation

/// All question-review entry points share this daily allowance. Course sessions have their own entitlement.
enum ReviewAccessPolicy {
    static let dailyFreeLimit = DailyReviewStore.dailyQuestionLimit
    private static let lock = NSLock()

    private struct Usage: Codable {
        var day: String
        var answeredKeys: Set<String>
        // Canonicalizing two editions must not refund an answer already used.
        var consumedCount: Int? = nil
        var usedCount: Int { max(consumedCount ?? 0, answeredKeys.count) }
    }

    static func key(_ question: QuizQuestion) -> String {
        DailyReviewStore.questionKey(question: question.question, choices: question.choices,
                                    correctAnswerIndex: question.correctAnswerIndex)
    }

    private static func load(userID: String, now: Date, defaults: UserDefaults) -> Usage {
        let day = DailyReviewStore.dayKey(for: now)
        let data = defaults.data(forKey: "reviewAllowance.v1.\(userID)")
        let decoded = data.flatMap { try? JSONDecoder().decode(Usage.self, from: $0) }
        var usage = decoded?.day == day ? decoded! : Usage(day: day, answeredKeys: [])
        let previousCount = usage.usedCount
        usage.answeredKeys = Set(usage.answeredKeys.map(ReviewQuestionContent.canonicalKey))
        usage.consumedCount = previousCount
        // Carry over answers from the former home-only daily plan when upgrading the app.
        if let old = DailyReviewStore.todayState(DailyReviewStore.load(userId: userID, defaults: defaults), now: now) {
            usage.answeredKeys.formUnion(old.answeredKeys)
            usage.consumedCount = max(usage.usedCount, old.answeredKeys.count)
        }
        return usage
    }

    static func remaining(userID: String, now: Date = Date(), defaults: UserDefaults = .standard) -> Int {
        lock.lock(); defer { lock.unlock() }
        return max(0, dailyFreeLimit - load(userID: userID, now: now, defaults: defaults).usedCount)
    }

    static func available(_ questions: [QuizQuestion], userID: String, subscribed: Bool,
                          now: Date = Date(), defaults: UserDefaults = .standard) -> [QuizQuestion] {
        lock.lock(); defer { lock.unlock() }
        guard !subscribed else { return questions.filter(\.hasValidAnswer) }
        let usage = load(userID: userID, now: now, defaults: defaults)
        let limit = dailyFreeLimit - usage.usedCount
        guard limit > 0 else { return [] }
        var seen = usage.answeredKeys
        var available: [QuizQuestion] = []
        for question in questions where question.hasValidAnswer && seen.insert(key(question)).inserted {
            available.append(question)
            if available.count == limit { break }
        }
        return available
    }

    /// Called before any answer side effects, including skipped/timed-out reviews.
    static func record(_ question: QuizQuestion, userID: String, subscribed: Bool,
                       now: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        guard question.hasValidAnswer else { return false }
        lock.lock(); defer { lock.unlock() }
        var usage = load(userID: userID, now: now, defaults: defaults)
        let questionKey = key(question)
        guard subscribed || (!usage.answeredKeys.contains(questionKey) && usage.usedCount < dailyFreeLimit)
        else { return false }
        let consumed = usage.usedCount
        if usage.answeredKeys.insert(questionKey).inserted { usage.consumedCount = consumed + 1 }
        guard let data = try? JSONEncoder().encode(usage) else { return false }
        defaults.set(data, forKey: "reviewAllowance.v1.\(userID)")
        return true
    }
}

/// The same remaining questions support both the paywall message and the resumed review.
struct ReviewContinuationPlan: Equatable {
    let userID: String
    let completedCount: Int
    let questions: [QuizQuestion]

    init?(questions: [QuizQuestion], userID: String, now: Date = Date(), defaults: UserDefaults = .standard) {
        let completedCount = ReviewAccessPolicy.dailyFreeLimit
            - ReviewAccessPolicy.remaining(userID: userID, now: now, defaults: defaults)
        var seen = Set<String>()
        guard completedCount > 0 else { return nil }
        let eligible = LocalReviewScheduleStore.excludingMastered(questions, userID: userID, defaults: defaults)
        let remaining = eligible.compactMap { question -> (key: String, question: QuizQuestion)? in
            let key = ReviewAccessPolicy.key(question)
            return seen.insert(key).inserted ? (key, question) : nil
        }.sorted { $0.key < $1.key }.map(\.question)
        guard !remaining.isEmpty else { return nil }
        self.userID = userID
        self.completedCount = completedCount
        self.questions = remaining
    }

    var remainingCount: Int { questions.count }
    var nextQuestion: QuizQuestion { questions[0] }

    func prioritizingNextQuestion(in questions: [QuizQuestion]) -> [QuizQuestion] {
        var ordered = questions
        let key = ReviewAccessPolicy.key(nextQuestion)
        if let index = ordered.firstIndex(where: { ReviewAccessPolicy.key($0) == key }) {
            ordered.insert(ordered.remove(at: index), at: 0)
        }
        return ordered
    }
}

struct LocalReviewProgress: Codable, Equatable {
    var stage = 0
    var nextReviewAt: Date?
    var masteredAt: Date?

    init(nextReviewAt: Date) { self.nextReviewAt = nextReviewAt }

    mutating func answer(correct: Bool, now: Date) -> Bool {
        if !correct {
            stage = 0
            nextReviewAt = now.addingTimeInterval(86400)
            masteredAt = nil
            return false
        }
        guard masteredAt == nil, let due = nextReviewAt, due <= now else { return false }
        stage += 1
        if stage >= 3 {
            masteredAt = now
            nextReviewAt = nil
            return true
        }
        nextReviewAt = now.addingTimeInterval(TimeInterval(stage == 1 ? 3 : 7) * 86400)
        return false
    }
}

struct LocalScheduledReview: Codable, Identifiable {
    var id: String
    var question: QuizQuestion
    var progress: LocalReviewProgress
    var legacyImport: Bool
    var remoteID: String? = nil
    var updatedAt: Date? = nil
    /// Acknowledgements clear only the revision that was actually sent.
    var syncRevision: String? = nil
    var syncedAt: Date? = nil
    var cloudSyncRequested: Bool? = nil
    /// An editorial patch must never replay a stale learning-progress snapshot.
    var contentSyncOnly: Bool? = nil

    var quizQuestion: QuizQuestion {
        var value = question
        value.id = "scheduled_local_\(id)"
        return value
    }
}

/// Stores schedules for free and premium accounts alike, including while offline.
enum LocalReviewScheduleStore {
    private static let lock = NSLock()

    private static func read(_ userID: String, defaults: UserDefaults) -> [LocalScheduledReview] {
        guard let data = defaults.data(forKey: "localReviewSchedule.v1.\(userID)") else { return [] }
        var records = (try? JSONDecoder().decode([LocalScheduledReview].self, from: data)) ?? []
        // Pre-outbox local answers may never have reached Firebase. Replaying a
        // full snapshot under the same remote ID is safe, including mastery.
        var migrated = false
        for index in records.indices where records[index].updatedAt != nil
            && records[index].syncRevision == nil && records[index].syncedAt == nil {
            records[index].syncRevision = UUID().uuidString
            migrated = true
        }
        var contentChanged = false
        for index in records.indices {
            let updated = ReviewQuestionContent.updated(records[index].question)
            if updated != records[index].question {
                records[index].question = updated
                if records[index].syncRevision == nil, records[index].remoteID != nil {
                    records[index].contentSyncOnly = true
                    records[index].syncRevision = UUID().uuidString
                } else if records[index].syncRevision != nil {
                    // The old acknowledgement must not clear content added while
                    // an actual answer was already waiting to be sent.
                    records[index].syncRevision = UUID().uuidString
                }
                contentChanged = true
            }
        }
        // Editions of one question may already exist as separate legacy records.
        // Keep the most recent learning result; editing content is not an answer.
        var unique: [LocalScheduledReview] = []
        var positions: [String: Int] = [:]
        for record in records {
            let key = ReviewAccessPolicy.key(record.question)
            if let position = positions[key] {
                let previous = unique[position]
                let newer = (previous.legacyImport && !record.legacyImport)
                    || (previous.legacyImport == record.legacyImport
                        && (record.updatedAt ?? .distantPast) > (previous.updatedAt ?? .distantPast))
                var keep = newer ? record : previous
                let other = newer ? previous : record
                keep.remoteID = keep.remoteID ?? other.remoteID
                keep.cloudSyncRequested = keep.cloudSyncRequested == true || other.cloudSyncRequested == true
                if keep.remoteID != nil, keep.syncRevision == nil {
                    keep.contentSyncOnly = true
                    keep.syncRevision = UUID().uuidString
                }
                unique[position] = keep
                contentChanged = true
            } else {
                positions[key] = unique.count
                unique.append(record)
            }
        }
        records = unique
        if migrated || contentChanged { write(records, userID: userID, defaults: defaults) }
        return records
    }

    private static func write(_ records: [LocalScheduledReview], userID: String, defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: "localReviewSchedule.v1.\(userID)")
        }
    }

    static func records(userID: String, defaults: UserDefaults = .standard) -> [LocalScheduledReview] {
        lock.lock(); defer { lock.unlock() }
        return read(userID, defaults: defaults).filter { $0.question.hasValidAnswer }
    }

    static func saveMistake(_ question: QuizQuestion, userID: String, now: Date = Date(), subscribed: Bool = false,
                            defaults: UserDefaults = .standard) {
        lock.lock(); defer { lock.unlock(); notifyPendingSync() }
        var records = read(userID, defaults: defaults)
        let question = ReviewQuestionContent.updated(question)
        guard question.hasValidAnswer else { return }
        let key = ReviewAccessPolicy.key(question)
        let index = records.firstIndex { ReviewAccessPolicy.key($0.question) == key }
        let record = LocalScheduledReview(id: index.map { records[$0].id } ?? UUID().uuidString,
            question: question, progress: LocalReviewProgress(nextReviewAt: now.addingTimeInterval(86400)),
            legacyImport: false, remoteID: index.flatMap { records[$0].remoteID }, updatedAt: now,
            syncRevision: UUID().uuidString, syncedAt: index.flatMap { records[$0].syncedAt },
            cloudSyncRequested: subscribed || index.map { records[$0].cloudSyncRequested == true } == true)
        if let index { records[index] = record } else { records.append(record) }
        write(records, userID: userID, defaults: defaults)
    }

    static func importLegacy(_ questions: [QuizQuestion], userID: String, now: Date = Date(),
                             defaults: UserDefaults = .standard) {
        lock.lock(); defer { lock.unlock() }
        var records = read(userID, defaults: defaults)
        var keys = Set(records.map { ReviewAccessPolicy.key($0.question) })
        let previousCount = records.count
        for question in questions.map({ ReviewQuestionContent.updated($0) })
            where question.hasValidAnswer && keys.insert(ReviewAccessPolicy.key(question)).inserted {
            records.append(LocalScheduledReview(id: UUID().uuidString, question: question,
                progress: LocalReviewProgress(nextReviewAt: now), legacyImport: true))
        }
        if records.count != previousCount { write(records, userID: userID, defaults: defaults) }
    }

    static func importRemote(_ question: QuizQuestion, progress: LocalReviewProgress, userID: String,
                             updatedAt: Date = .distantPast, defaults: UserDefaults = .standard) {
        importRemoteBatch([(question, progress, updatedAt)], userID: userID, defaults: defaults)
    }

    static func importRemoteBatch(_ imports: [(QuizQuestion, LocalReviewProgress, Date)], userID: String,
                                  defaults: UserDefaults = .standard) {
        lock.lock(); defer { lock.unlock() }
        var records = read(userID, defaults: defaults)
        var indexes = Dictionary(records.enumerated().map { (ReviewAccessPolicy.key($0.element.question), $0.offset) },
                                 uniquingKeysWith: { first, _ in first })
        var changed = false
        for (saved, progress, updatedAt) in imports {
            let question = ReviewQuestionContent.updated(saved)
            guard question.hasValidAnswer else { continue }
            let key = ReviewAccessPolicy.key(question)
            if let index = indexes[key] {
                if records[index].remoteID == nil { records[index].remoteID = question.id; changed = true }
                if records[index].legacyImport || updatedAt > (records[index].updatedAt ?? .distantPast) {
                    records[index].progress = progress
                    records[index].legacyImport = false
                    records[index].updatedAt = updatedAt
                    records[index].remoteID = question.id
                    records[index].syncRevision = nil
                    records[index].contentSyncOnly = nil
                    records[index].syncedAt = updatedAt
                    changed = true
                }
            } else {
                indexes[key] = records.count
                records.append(LocalScheduledReview(id: UUID().uuidString, question: question,
                    progress: progress, legacyImport: false, remoteID: question.id, updatedAt: updatedAt,
                    syncedAt: updatedAt))
                changed = true
            }
        }
        if changed { write(records, userID: userID, defaults: defaults) }
    }

    static func dueQuestions(userID: String, now: Date = Date(), defaults: UserDefaults = .standard) -> [QuizQuestion] {
        dueQuestions(in: records(userID: userID, defaults: defaults), now: now)
    }

    static func dueQuestions(in records: [LocalScheduledReview], now: Date) -> [QuizQuestion] {
        records.filter {
            $0.progress.masteredAt == nil && ($0.progress.nextReviewAt ?? .distantFuture) <= now
        }.sorted {
            let left = $0.progress.nextReviewAt ?? .distantFuture
            let right = $1.progress.nextReviewAt ?? .distantFuture
            return left == right ? $0.id < $1.id : left < right
        }.map(\.quizQuestion)
    }

    static func excludingMastered(_ questions: [QuizQuestion], userID: String,
                                  defaults: UserDefaults = .standard) -> [QuizQuestion] {
        let masteredKeys = Set(records(userID: userID, defaults: defaults)
            .filter { $0.progress.masteredAt != nil }.map { ReviewAccessPolicy.key($0.question) })
        return questions.map { ReviewQuestionContent.updated($0) }.filter {
            $0.hasValidAnswer && !masteredKeys.contains(ReviewAccessPolicy.key($0))
        }
    }

    @discardableResult
    static func recordAnswer(_ question: QuizQuestion, correct: Bool, userID: String, now: Date = Date(),
                             subscribed: Bool = false, defaults: UserDefaults = .standard) -> Bool {
        guard question.hasValidAnswer else { return false }
        lock.lock(); defer { lock.unlock(); notifyPendingSync() }
        var records = read(userID, defaults: defaults)
        guard let index = records.firstIndex(where: { ReviewAccessPolicy.key($0.question) == ReviewAccessPolicy.key(question) })
        else { return false }
        records[index].legacyImport = false
        records[index].updatedAt = now
        records[index].contentSyncOnly = nil
        records[index].syncRevision = UUID().uuidString
        records[index].cloudSyncRequested = subscribed || records[index].cloudSyncRequested == true
        let mastered = records[index].progress.answer(correct: correct, now: now)
        write(records, userID: userID, defaults: defaults)
        let hasDue = records.contains {
            $0.question.hasValidAnswer && $0.progress.masteredAt == nil && ($0.progress.nextReviewAt ?? .distantFuture) <= now
        }
        if !hasDue || ReviewAccessPolicy.remaining(userID: userID, now: now, defaults: defaults) == 0 {
            let key = "localReviewDays.v1.\(userID)"
            var days = Set(defaults.stringArray(forKey: key) ?? [])
            let day = DailyReviewStore.dayKey(for: now)
            if days.insert(day).inserted {
                var pending = pendingDaysUnlocked(userID: userID, defaults: defaults)
                pending[day] = now.timeIntervalSince1970
                defaults.set(pending, forKey: pendingDaysKey(userID))
            }
            defaults.set(days.sorted(), forKey: key)
        }
        return mastered
    }

    static func attachRemoteID(_ remoteID: String, recordID: String, userID: String) {
        lock.lock(); defer { lock.unlock() }
        var records = read(userID, defaults: .standard)
        guard let index = records.firstIndex(where: { $0.id == recordID }) else { return }
        records[index].remoteID = remoteID
        write(records, userID: userID, defaults: .standard)
    }

    static func pendingRecords(userID: String, subscribed: Bool,
                               defaults: UserDefaults = .standard) -> [LocalScheduledReview] {
        records(userID: userID, defaults: defaults).filter {
            $0.syncRevision != nil && (subscribed || $0.remoteID != nil || $0.cloudSyncRequested == true)
        }.sorted { ($0.updatedAt ?? .distantPast) < ($1.updatedAt ?? .distantPast) }
    }

    static func acknowledge(_ sent: LocalScheduledReview, remoteID: String, userID: String,
                            defaults: UserDefaults = .standard) {
        lock.lock(); defer { lock.unlock() }
        var records = read(userID, defaults: defaults)
        guard let index = records.firstIndex(where: { $0.id == sent.id }) else { return }
        if records[index].remoteID == nil || records[index].syncRevision == sent.syncRevision {
            records[index].remoteID = remoteID
        }
        if records[index].syncRevision == sent.syncRevision {
            records[index].syncRevision = nil
            records[index].contentSyncOnly = nil
            if sent.contentSyncOnly != true { records[index].syncedAt = sent.updatedAt }
        }
        write(records, userID: userID, defaults: defaults)
    }

    private static func notifyPendingSync() {
        NotificationCenter.default.post(name: Notification.Name("itquiz.learningSyncPending"), object: nil)
    }

    private static func pendingDaysKey(_ userID: String) -> String { "localReviewPendingDays.v1.\(userID)" }

    private static func pendingDaysUnlocked(userID: String, defaults: UserDefaults) -> [String: Double] {
        defaults.dictionary(forKey: pendingDaysKey(userID)) as? [String: Double] ?? [:]
    }

    static func pendingDays(userID: String, defaults: UserDefaults = .standard) -> [String: Double] {
        lock.lock(); defer { lock.unlock() }
        return pendingDaysUnlocked(userID: userID, defaults: defaults)
    }

    static func acknowledgeDay(_ day: String, completedAt: Double, userID: String,
                               defaults: UserDefaults = .standard) {
        lock.lock(); defer { lock.unlock() }
        var pending = pendingDaysUnlocked(userID: userID, defaults: defaults)
        guard pending[day] == completedAt else { return }
        pending.removeValue(forKey: day)
        defaults.set(pending, forKey: pendingDaysKey(userID))
    }

    static func reviewStreak(userID: String, now: Date = Date(), defaults: UserDefaults = .standard) -> Int {
        let days = Set(defaults.stringArray(forKey: "localReviewDays.v1.\(userID)") ?? [])
        var date = now
        let calendar = Calendar.current
        if !days.contains(DailyReviewStore.dayKey(for: date)) {
            date = calendar.date(byAdding: .day, value: -1, to: date) ?? date
        }
        var count = 0
        while days.contains(DailyReviewStore.dayKey(for: date)), count < days.count {
            count += 1
            date = calendar.date(byAdding: .day, value: -1, to: date) ?? date
        }
        return count
    }

    static func importReviewDays(_ days: Set<String>, userID: String, defaults: UserDefaults = .standard) {
        let key = "localReviewDays.v1.\(userID)"
        let existing = Set(defaults.stringArray(forKey: key) ?? [])
        defaults.set(existing.union(days).sorted(), forKey: key)
    }

    static func completedToday(userID: String, now: Date = Date()) -> Bool {
        (UserDefaults.standard.stringArray(forKey: "localReviewDays.v1.\(userID)") ?? [])
            .contains(DailyReviewStore.dayKey(for: now))
    }
}
