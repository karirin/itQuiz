import Foundation

@main
struct ReviewQuestionRevisionTests {
    struct Edition: Decodable {
        let question: String
        let choices: [String]
        let correctAnswerIndex: Int
        let explanation: String
        func quiz(id: String? = nil, source: String? = nil) -> QuizQuestion {
            QuizQuestion(id: id, question: question, choices: choices, correctAnswerIndex: correctAnswerIndex,
                         explanation: explanation, sourceQuizLevel: source)
        }
    }
    struct History: Decodable {
        let sourceLevel: String
        let targetID: String
        let before: Edition
        let after: Edition
    }
    struct LegacyCache: Encodable {
        let id: String
        let quizQuestion: String
        let choices: [String]
        let correctAnswerIndex: Int
        let explanation: String
        let category = "itPassport"
        var sourceQuizLevel: String? = nil
        let incorrectCount = 7
        let lastIncorrectAt: Date
    }

    @MainActor static func main() throws {
        var count = 0
        func check(_ value: @autoclosure () -> Bool, _ label: String) {
            count += 1
            precondition(value(), label)
        }
        func sameContent(_ lhs: QuizQuestion, _ rhs: QuizQuestion) -> Bool {
            lhs.question == rhs.question && lhs.choices == rhs.choices
                && lhs.correctAnswerIndex == rhs.correctAnswerIndex && lhs.explanation == rhs.explanation
        }
        let history = try JSONDecoder().decode([History].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let index = QuestionBankReviewCatalog.makeIndex()
        ReviewQuestionContent.install { index }
        check(ITPassportQuestionBank.all.count + FundamentalQuestionBank.all.count + AppliedQuestionBank.all.count == 1561,
              "The quiz and review catalogs contain the same 1,561 questions")
        for (i, item) in history.enumerated() {
            let saved = item.before.quiz(id: "firebase-\(i)", source: item.sourceLevel)
            let revised = ReviewQuestionContent.updated(saved)
            check(sameContent(revised, item.after.quiz()), "Known historical edition \(item.sourceLevel) / \(item.targetID)")
            check(revised.id == saved.id && revised.sourceQuizLevel == saved.sourceQuizLevel, "Transport ID and scope survive revision")
            check(ReviewQuestionContent.updated(revised) == revised, "Revision is idempotent")
            let legacyWithoutScope = item.before.quiz(id: "legacy-collection-\(i)")
            let collectionRevision = ReviewQuestionContent.updated(legacyWithoutScope,
                exam: ReviewQuestionRevisionIndex.exam(for: item.sourceLevel))
            check(sameContent(collectionRevision, item.after.quiz()), "Legacy collection without source level \(item.targetID)")
            let unscopedRevision = ReviewQuestionContent.updated(legacyWithoutScope)
            check(ReviewQuestionRevisionIndex.rawKey(unscopedRevision) == ReviewQuestionRevisionIndex.rawKey(item.after.quiz()),
                  "Old scheduled snapshot without exam metadata \(item.targetID)")
        }
        let item = history.first { $0.sourceLevel == "itBasic" && $0.before.choices != $0.after.choices }!
        let old = item.before.quiz(id: "remote-original", source: item.sourceLevel)
        let current = ReviewQuestionContent.updated(old)
        let bare = item.before.quiz(id: "legacy-cloud-id")
        check(sameContent(ReviewQuestionContent.updated(bare, exam: "it"), current), "Legacy exam collection supplies missing scope")
        check(ReviewQuestionContent.updated(old, exam: "info") == old, "Exam mismatch cannot replace another exam")
        var unsupported = old; unsupported.sourceQuizLevel = "computerSystem"
        check(ReviewQuestionContent.updated(unsupported) == unsupported, "Other qualifications are left intact")
        var custom = old; custom.choices = ["custom A", "custom B", "custom C", "custom D"]
        check(ReviewQuestionContent.updated(custom) == custom, "Same prompt with unrecognized options is not matched")
        var remoteCopy = current
        remoteCopy.id = "another-remote-record"
        let merged = LocalIncorrectAnswerStore.merged(local: [old, custom, custom], remote: [current, remoteCopy])
        check(merged == [current, remoteCopy, custom], "Merge preserves remote records, compares revised content and appends each new local question once")
        var withBankID = old; withBankID.id = item.targetID; withBankID.explanation = "Untracked older explanation"
        check(sameContent(ReviewQuestionContent.updated(withBankID), current), "Durable bank ID also resolves later edits")

        let suite = "question-revision-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
        let previous = now.addingTimeInterval(-86400)
        let due = now.addingTimeInterval(3 * 86400)
        var progress = LocalReviewProgress(nextReviewAt: due); progress.stage = 2
        let record = LocalScheduledReview(id: "local-original", question: old, progress: progress, legacyImport: false,
            remoteID: "remote-original", updatedAt: previous, syncRevision: nil, syncedAt: previous, cloudSyncRequested: true)
        func seed(_ records: [LocalScheduledReview], user: String) throws {
            defaults.set(try JSONEncoder().encode(records), forKey: "localReviewSchedule.v1.\(user)")
        }
        try seed([record], user: "saved")
        let migrated = LocalReviewScheduleStore.records(userID: "saved", defaults: defaults)[0]
        check(sameContent(migrated.question, current), "Offline saved schedule uses live content")
        check(migrated.id == record.id && migrated.remoteID == record.remoteID, "Both storage IDs survive")
        check(migrated.progress == progress && migrated.updatedAt == previous && migrated.syncedAt == previous,
              "Editorial revision preserves stage, due date and learning timestamps")
        check(migrated.syncRevision != nil && migrated.contentSyncOnly == true, "Changed remote content is queued as a content-only transaction")
        check(LocalReviewScheduleStore.records(userID: "saved", defaults: defaults)[0].syncRevision == migrated.syncRevision,
              "Reopening does not continually enqueue the revision")
        let reopened = UserDefaults(suiteName: suite)!
        check(sameContent(LocalReviewScheduleStore.records(userID: "saved", defaults: reopened)[0].question, current),
              "New content is persisted, not just displayed")
        check(LocalReviewScheduleStore.records(userID: "other-account", defaults: defaults).isEmpty, "Account isolation")
        LocalReviewScheduleStore.importRemote(old, progress: LocalReviewProgress(nextReviewAt: now), userID: "saved",
                                             updatedAt: previous.addingTimeInterval(-1), defaults: defaults)
        check(LocalReviewScheduleStore.records(userID: "saved", defaults: defaults)[0].progress == progress,
              "An old cloud copy cannot roll back migrated local progress")
        var mastered = record; mastered.id = "mastered-id"; mastered.progress.stage = 3
        mastered.progress.masteredAt = previous; mastered.progress.nextReviewAt = nil
        try seed([mastered], user: "mastered")
        let mastery = LocalReviewScheduleStore.records(userID: "mastered", defaults: defaults)[0]
        check(mastery.progress == mastered.progress && sameContent(mastery.question, current), "Mastery is retained while content changes")
        check(LocalReviewScheduleStore.dueQuestions(userID: "mastered", now: now, defaults: defaults).isEmpty,
              "Content correction never reopens mastery")
        var newer = record; newer.id = "newer-local"; newer.question = current
        newer.updatedAt = now; newer.progress.stage = 1
        try seed([record, newer], user: "duplicates")
        let deduped = LocalReviewScheduleStore.records(userID: "duplicates", defaults: defaults)
        check(deduped.count == 1 && deduped[0].id == newer.id && deduped[0].progress == newer.progress,
              "Old and new editions coalesce using the latest learning result")
        var sent = record; sent.syncRevision = "in-flight-old-revision"
        try seed([sent], user: "in-flight")
        let pending = LocalReviewScheduleStore.records(userID: "in-flight", defaults: defaults)[0]
        LocalReviewScheduleStore.acknowledge(sent, remoteID: "remote-original", userID: "in-flight", defaults: defaults)
        check(LocalReviewScheduleStore.records(userID: "in-flight", defaults: defaults)[0].syncRevision == pending.syncRevision,
              "An old in-flight acknowledgement cannot clear the content revision")

        let rawOld = ReviewQuestionRevisionIndex.rawKey(old)
        let rawCurrent = ReviewQuestionRevisionIndex.rawKey(current)
        let allowance: [String: Any] = ["day": DailyReviewStore.dayKey(for: now), "answeredKeys": [rawOld, rawCurrent]]
        defaults.set(try JSONSerialization.data(withJSONObject: allowance), forKey: "reviewAllowance.v1.quota")
        check(ReviewAccessPolicy.remaining(userID: "quota", now: now, defaults: defaults) == 3,
              "Coalescing two editions does not refund either consumed answer")
        check(ReviewAccessPolicy.available([current], userID: "quota", subscribed: false, now: now, defaults: defaults).isEmpty,
              "Previously answered edition cannot reappear today")
        let daily = DailyReviewState(dayKey: DailyReviewStore.dayKey(for: now), questionKeys: [rawOld], answeredKeys: [rawOld])
        DailyReviewStore.save(daily, userId: "daily", defaults: defaults)
        let resumed = DailyReviewStore.load(userId: "daily", defaults: defaults)!
        check(resumed.questionKeys == [rawCurrent] && resumed.answeredKeys == [rawCurrent], "Daily plan and cursor are carried forward")
        check(ReviewAccessPolicy.remaining(userID: "daily", now: now, defaults: defaults) == 4, "Existing daily answer still consumes allowance")
        defaults.set(try JSONEncoder().encode(daily), forKey: "dailyQuickQuizState.v1.quick")
        let quick = DailyQuickQuizStore.load(userId: "quick", defaults: defaults)!
        check(quick.questionKeys == [rawCurrent] && quick.answeredKeys == [rawCurrent], "Shared key changes also preserve today's quick-quiz plan")

        let patch = ReviewQuestionContentPayload.patch(from: old, to: current)
        check(!patch.isEmpty && patch["reviewStage"] == nil && patch["lastAnsweredAt"] == nil, "Patch contains content fields only")
        var cloud: [String: Any] = ["quizQuestion": old.question, "choices": old.choices, "correctAnswerIndex": old.correctAnswerIndex,
            "explanation": old.explanation, "sourceQuizLevel": old.sourceQuizLevel!, "reviewStage": 2,
            "nextReviewAt": 222, "lastAnsweredAt": 111, "incorrectCount": 7, "createdAt": 55]
        let applied = ReviewQuestionContentPayload.applying(patch, to: cloud, expected: old)!
        check(sameContent(ReviewQuestionContentPayload.question(from: applied, id: old.id!)!, current), "Cloud patch contains live content")
        check(applied["reviewStage"] as? Int == 2 && applied["nextReviewAt"] as? Int == 222
              && applied["incorrectCount"] as? Int == 7 && applied["createdAt"] as? Int == 55, "Cloud metadata is preserved")
        let contentOnly = ReviewQuestionContentPayload.revisingStoredContent(cloud, matching: current)!
        check(contentOnly["incorrectCount"] as? Int == 7 && contentOnly["createdAt"] as? Int == 55,
              "Outbox content migration preserves extra cloud metadata")
        check(ReviewQuestionContentPayload.revisingStoredContent(nil, matching: current) == nil,
              "Outbox content migration never creates a deleted record")
        cloud["reviewStage"] = 3; cloud["masteredAt"] = 333
        let advanced = ReviewQuestionContentPayload.applying(patch, to: cloud, expected: old)!
        check(advanced["reviewStage"] as? Int == 3 && advanced["masteredAt"] as? Int == 333, "Concurrent answer progress wins")
        check(ReviewQuestionContentPayload.applying(patch, to: nil, expected: old) == nil, "Concurrent deletion is not recreated")
        cloud["explanation"] = "A newer content edition"
        check(ReviewQuestionContentPayload.applying(patch, to: cloud, expected: old) == nil, "Stale patch cannot replace concurrently edited content")

        let owner = "revision-cache-" + UUID().uuidString
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = base.appendingPathComponent("ITQuizReviewCache", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(owner + ".json")
        defer {
            try? FileManager.default.removeItem(at: file)
            UserDefaults.standard.removeObject(forKey: "localReviewSchedule.v1." + owner)
        }
        let cache = LegacyCache(id: "cache-original", quizQuestion: old.question, choices: old.choices,
            correctAnswerIndex: old.correctAnswerIndex, explanation: old.explanation, lastIncorrectAt: previous)
        try JSONEncoder().encode([cache]).write(to: file)
        let cacheQuestions = LocalIncorrectAnswerStore.questions(userId: owner, category: .itPassport)
        check(cacheQuestions.count == 1 && sameContent(cacheQuestions[0], current) && cacheQuestions[0].id == "local_cache-original",
              "Legacy local file updates content without changing storage ID")
        let cacheJSON = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        check(cacheJSON[0]["incorrectCount"] as? Int == 7, "Legacy mistake count survives file migration")
        check(cacheJSON[0]["quizQuestion"] as? String == current.question, "Legacy cache is rewritten on disk")
        LocalIncorrectAnswerStore.migrateSchedules(userId: owner)
        check(LocalReviewScheduleStore.records(userID: owner).count == 1, "Legacy migration does not duplicate the schedule")
        LocalIncorrectAnswerStore.remove(userId: owner, category: .itPassport, matching: old)
        check(LocalIncorrectAnswerStore.questions(userId: owner, category: .itPassport).isEmpty, "Old session can still remove its revised mistake")

        let malformedCache = LegacyCache(id: "malformed-cache", quizQuestion: "unrecognized legacy question",
            choices: ["A", "B"], correctAnswerIndex: 2, explanation: "legacy data", lastIncorrectAt: previous)
        let validCache = LegacyCache(id: "valid-cache", quizQuestion: current.question, choices: current.choices,
            correctAnswerIndex: current.correctAnswerIndex, explanation: current.explanation, lastIncorrectAt: previous)
        try JSONEncoder().encode([malformedCache, validCache]).write(to: file)
        let validOnly = LocalIncorrectAnswerStore.questions(userId: owner, category: .itPassport)
        check(validOnly.count == 1 && validOnly[0].hasValidAnswer,
              "Malformed legacy cache entries cannot enter an exercise")
        check(LocalIncorrectAnswerStore.count(userId: owner, category: .itPassport) == 1,
              "Malformed cache entries do not inflate the visible mistake count")
        LocalIncorrectAnswerStore.migrateSchedules(userId: owner)
        check(LocalReviewScheduleStore.records(userID: owner).allSatisfy { $0.question.hasValidAnswer },
              "Legacy cache migration cannot create malformed scheduled reviews")
        LocalIncorrectAnswerStore.remove(userId: owner, category: .itPassport, matching: current)
        let retainedCache = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        check(retainedCache.count == 1 && retainedCache[0]["id"] as? String == "malformed-cache",
              "Correct answers remove their own record without destroying unrelated legacy data")

        let cq = CourseQuestion(id: item.targetID, prompt: old.question, choices: old.choices,
                                correctIndex: old.correctAnswerIndex, explanation: old.explanation)
        var account = CourseAccountState()
        account.cloud.progress["sample"] = CourseProgress(stage: .waiting, sourceQuestion: cq, lastSelectedIndex: old.correctAnswerIndex,
            mistakeCount: 9, confirmedCount: 1, nextReviewAt: due, updatedAt: previous)
        account.cloud.freeClaim = CourseFreeClaim(topicID: "sample", claimedAt: previous)
        var session = CourseSession(topicID: "sample", kind: .practice, confirmedCountAtStart: 1,
                                    progressUpdatedAtStart: previous, questions: [cq], startedAt: previous)
        session.answer(old.correctAnswerIndex)
        account.activeSession = session
        account.completedSessionIDs = ["completed-before-update"]
        CourseLocalPersistence.save(account, userID: "course", defaults: defaults)
        let revisedAccount = CourseLocalPersistence.load(userID: "course", defaults: defaults)
        check(revisedAccount.cloud.progress["sample"]?.sourceQuestion?.explanation == current.explanation, "Saved course source uses current feedback")
        check(revisedAccount.cloud.progress["sample"]?.updatedAt == previous
              && revisedAccount.cloud.progress["sample"]?.mistakeCount == 9
              && revisedAccount.cloud.progress["sample"]?.nextReviewAt == due, "Course learning progress is preserved")
        check(revisedAccount.activeSession?.id == session.id && revisedAccount.activeSession?.questionIndex == session.questionIndex
              && revisedAccount.activeSession?.correctCount == session.correctCount, "Active course resumes with the same cursor and historical result")
        check(revisedAccount.cloud.freeClaim == account.cloud.freeClaim && revisedAccount.completedSessionIDs == account.completedSessionIDs,
              "Content migration never grants a new free trial or reward")
        var acknowledged = account.cloud
        acknowledged.progress["not-written"] = account.cloud.progress["sample"]
        var successfullyWritten = CourseCloudState()
        successfullyWritten.progress["sample"] = revisedAccount.cloud.progress["sample"]
        let ack = acknowledged.merging(successfullyWritten)
        check(ack.progress["sample"] == successfullyWritten.progress["sample"], "Content-only acknowledgement is accepted at the same learning timestamp")
        check(ack.progress["not-written"] == acknowledged.progress["not-written"], "Unwritten course nodes are not acknowledged by another node's success")
        check(CourseSyncDelta(local: revisedAccount.cloud, acknowledged: ack).progress.isEmpty, "Successful content migration does not sync in a loop")
        var failedLocal = revisedAccount.cloud
        failedLocal.progress["not-written"] = revisedAccount.cloud.progress["sample"]
        check(CourseSyncDelta(local: failedLocal, acknowledged: ack).progress["not-written"] != nil, "Failed course-content write remains pending")
        print("Question revision regression passed (\(count) checks; \(history.count) historical editions)")
    }
}
