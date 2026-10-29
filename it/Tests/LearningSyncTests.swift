import Foundation

@main
struct LearningSyncTests {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ value: @autoclosure () -> Bool, _ message: String) {
            checks += 1
            precondition(value(), message)
        }
        let suite = "learning-sync-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let reopened = UserDefaults(suiteName: suite)!
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let question = QuizQuestion(id: "remoteQ", question: "Saved question", choices: ["A", "B"],
                                    correctAnswerIndex: 0, explanation: "Saved explanation")

        // Old versions had no delivery metadata. Migrate once, with a stable retry identity.
        let oldRecord = LocalScheduledReview(id: "old", question: question,
            progress: LocalReviewProgress(nextReviewAt: now), legacyImport: false, remoteID: "remoteQ", updatedAt: now)
        defaults.set(try JSONEncoder().encode([oldRecord]), forKey: "localReviewSchedule.v1.old")
        let migrated = LocalReviewScheduleStore.pendingRecords(userID: "old", subscribed: false, defaults: defaults)
        check(migrated.count == 1, "Pre-outbox local updates are recovered")
        check(LocalReviewScheduleStore.records(userID: "old", defaults: reopened)[0].syncRevision == migrated[0].syncRevision,
              "Migration does not generate a new revision on relaunch")

        LocalReviewScheduleStore.saveMistake(question, userID: "alice", now: now, defaults: defaults)
        check(LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: false, defaults: defaults).isEmpty,
              "New free mistakes keep their local-only cloud policy")
        LocalReviewScheduleStore.saveMistake(question, userID: "expired", now: now, subscribed: true, defaults: defaults)
        check(LocalReviewScheduleStore.pendingRecords(userID: "expired", subscribed: false, defaults: reopened).count == 1,
              "A paid offline mistake remains deliverable if access expires before reconnect")
        check(LocalReviewScheduleStore.pendingRecords(userID: "bob", subscribed: false, defaults: defaults).isEmpty,
              "A paid account's queued access cannot authorize another account")
        let first = LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: true, defaults: reopened)[0]
        check(first.syncRevision != nil, "Offline mistake survives reopening storage")
        LocalReviewScheduleStore.recordAnswer(question, correct: true, userID: "alice", now: now + 86_400, defaults: defaults)
        LocalReviewScheduleStore.acknowledge(first, remoteID: "local_\(first.id)", userID: "alice", defaults: defaults)
        let second = LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: false, defaults: defaults)[0]
        check(second.progress.stage == 1 && second.syncRevision != first.syncRevision,
              "A delayed acknowledgement cannot drop an answer made in flight")
        check(second.remoteID == "local_\(first.id)", "Remote ID stays stable across retries and subscription expiry")
        LocalReviewScheduleStore.acknowledge(second, remoteID: second.remoteID!, userID: "alice", defaults: defaults)
        check(LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: true, defaults: reopened).isEmpty,
              "Only the acknowledged revision is removed")
        LocalReviewScheduleStore.recordAnswer(question, correct: true, userID: "alice", now: now + 4 * 86_400, defaults: defaults)
        LocalReviewScheduleStore.recordAnswer(question, correct: true, userID: "alice", now: now + 11 * 86_400, defaults: defaults)
        check(LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: false, defaults: reopened)[0].progress.masteredAt != nil,
              "Offline mastery stays queued even after removal from the due list")
        let mastered = LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: false, defaults: reopened)[0]
        let masteryUpdates = ReviewSyncPayload.updates(for: mastered, userID: "alice")
        check(masteryUpdates["IncorrectAnswers/alice/\(mastered.remoteID!)"] is NSNull,
              "Mastery delivery atomically removes the old due entry")
        let masteryValues = masteryUpdates["MasteredAnswers/alice/\(mastered.remoteID!)"] as! [String: Any]
        check(masteryValues["reviewStage"] as? Int == 3 && masteryValues["nextReviewAt"] == nil,
              "Mastery delivery retains stage three without a pending due date")
        check(NSDictionary(dictionary: masteryUpdates).isEqual(to: ReviewSyncPayload.updates(for: mastered, userID: "alice")),
              "Review replay has a stable idempotent payload")
        check(!LocalReviewScheduleStore.pendingDays(userID: "alice", defaults: reopened).isEmpty,
              "Completion days retain their original date across relaunch")
        check(LocalReviewScheduleStore.pendingRecords(userID: "bob", subscribed: true, defaults: defaults).isEmpty,
              "Another account cannot consume Alice's pending reviews")

        var newer = LocalReviewProgress(nextReviewAt: now + 20 * 86_400)
        newer.stage = 1
        LocalReviewScheduleStore.importRemote(question, progress: newer, userID: "alice", updatedAt: now + 12 * 86_400, defaults: defaults)
        check(LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: true, defaults: defaults).isEmpty,
              "A newer remote result supersedes an older queued snapshot")
        check(LocalReviewScheduleStore.records(userID: "alice", defaults: defaults)[0].progress == newer,
              "Remote merge preserves the newer schedule")

        let event = LearningStatsEvent(id: "session-a", userID: "alice", quizType: "itBasic", answers: 5,
                                        correct: 3, completedAt: now)!
        check(LearningStatsOutbox.enqueue(event, defaults: defaults), "Completed offline session is durably queued")
        check(LearningStatsOutbox.enqueue(event, defaults: defaults), "Repeated completion callback is harmless")
        check(LearningStatsOutbox.pending(userID: "alice", defaults: reopened) == [event], "Stats survive relaunch without duplicates")
        check(LearningStatsOutbox.pending(userID: "bob", defaults: defaults).isEmpty, "Stats are account scoped")
        let changed = LearningStatsEvent(id: event.id, userID: "alice", quizType: "itBasic", answers: 10,
                                          correct: 10, completedAt: now)!
        check(!LearningStatsOutbox.enqueue(changed, defaults: defaults), "An in-flight session cannot be overwritten")
        check(LearningStatsEvent(id: "bad/id", userID: "alice", quizType: "itBasic", answers: 1, correct: 1) == nil,
              "Invalid Firebase receipt keys are rejected")
        check(LearningStatsEvent(id: "empty", userID: "alice", quizType: "itBasic", answers: 0, correct: 0) == nil,
              "Empty sessions are not queued")

        var rates: [String: Any] = ["unrelated": ["answer": 9, "correct": 8]]
        var answers: [String: Any] = [:]
        var failAnswers = true
        var reviewSends = 0
        var daySends: [String] = []
        var active = true
        var receivedReviewIDs: [String] = []
        var mutateWhileSending = false
        let batch = LearningSyncBatch(defaults: defaults, isActive: { active }, isSubscribed: { true },
            uploadReview: { record, userID in
                check(userID == "alice", "Transport uses the captured owner UID")
                reviewSends += 1
                receivedReviewIDs.append(record.remoteID ?? "local_\(record.id)")
                if mutateWhileSending {
                    mutateWhileSending = false
                    LocalReviewScheduleStore.saveMistake(question, userID: userID, now: now + 30 * 86_400, defaults: defaults)
                }
                return true
            },
            uploadDay: { day, _, userID in
                check(userID == "alice", "Review day uploads stay in the captured account")
                daySends.append(day)
                return true
            },
            uploadStats: { sent, destination in
                if destination == .rates {
                    rates = LearningStatsMutation.apply(sent, to: rates, destination: destination)!
                    return true
                }
                if failAnswers { return false }
                answers = LearningStatsMutation.apply(sent, to: answers, destination: destination)!
                return true
            })
        let failure = await batch.drain(userID: "alice")
        check(failure == .retry && LearningStatsOutbox.pending(userID: "alice", defaults: reopened).count == 1,
              "Partial remote success leaves the event queued")
        let total = rates["itBasic"] as! [String: Int]
        check(total["answer"] == 5 && total["correct"] == 3, "First transaction applies both counters")
        check((rates["unrelated"] as! [String: Int])["answer"] == 9, "Other fields survive the transaction")
        failAnswers = false
        let success = await batch.drain(userID: "alice")
        check(success == .complete, "Reconnect retries the incomplete destination")
        check((rates["itBasic"] as! [String: Int])["answer"] == 5, "Successful destination is never added twice")
        check((answers["itBasic"] as! [String: Int])[event.day] == 5, "Delayed sync uses the original learning date")
        let dated = rates[LearningAnalyticsServicePath.daily] as! [String: [String: [String: Int]]]
        check(dated[event.day]?["itBasic"]?["correct"] == 3, "Dated accuracy uses the same saved date")
        check(LearningStatsOutbox.pending(userID: "alice", defaults: reopened).isEmpty, "Acknowledged stats leave the queue")
        check(answers as? [String: [String: Int]] != nil, "Receipt metadata preserves the legacy answers decoding shape")
        check(!daySends.isEmpty && !daySends.contains(LearningDates.key(Date())), "Retry does not invent completion on today's date")

        // Server committed but the app died before receiving acknowledgement.
        check(LearningStatsOutbox.enqueue(event, defaults: defaults), "Simulate relaunch before local acknowledgement")
        _ = await batch.drain(userID: "alice")
        check((rates["itBasic"] as! [String: Int])["answer"] == 5
              && (answers["itBasic"] as! [String: Int])[event.day] == 5,
              "Both destinations deduplicate a lost-response replay")
        check(LearningStatsMutation.apply(event, to: "malformed", destination: .rates) == nil,
              "Malformed server data is not replaced with zero totals")
        let additional = LearningStatsEvent(id: event.day, userID: "alice", quizType: "itBasic", answers: 2,
                                             correct: 1, completedAt: now)!
        let moreRates = LearningStatsMutation.apply(additional, to: rates, destination: .rates)!
        let moreAnswers = LearningStatsMutation.apply(additional, to: answers, destination: .answers)!
        check((moreRates["itBasic"] as! [String: Int])["answer"] == 7,
              "A different session on the same day adds to existing totals")
        let month = String(event.day.prefix(7))
        let ranked = (moreAnswers as! [String: [String: Int]]).values.flatMap { $0 }
            .filter { $0.key.hasPrefix(month) }.reduce(0) { $0 + $1.value }
        check(ranked == 7, "Delivery receipts cannot be mistaken for dated ranking answers")

        LocalReviewScheduleStore.saveMistake(question, userID: "alice", now: now + 25 * 86_400, defaults: defaults)
        let reopenedMistake = LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: true, defaults: defaults)[0]
        check(ReviewSyncPayload.updates(for: reopenedMistake, userID: "alice")["MasteredAnswers/alice/\(reopenedMistake.remoteID!)"] is NSNull,
              "A new mistake removes the previous mastery entry")
        mutateWhileSending = true
        _ = await batch.drain(userID: "alice")
        check(reviewSends == 2, "A new revision created in flight is sent in a subsequent pass")
        check(Set(receivedReviewIDs).count == 1, "Both review revisions use the same remote node")
        check(LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: true, defaults: defaults).isEmpty,
              "Newest review revision is eventually acknowledged")

        // Switching accounts while the server is responding must neither acknowledge
        // unconfirmed data nor continue with a second destination under a new identity.
        check(LearningStatsOutbox.enqueue(event, defaults: defaults), "Queue an interrupted session")
        var writes = 0
        let switching = LearningSyncBatch(defaults: defaults, isActive: { active }, isSubscribed: { true },
            uploadReview: { _, _ in active = false; return true }, uploadDay: { _, _, _ in true },
            uploadStats: { sent, destination in
                writes += 1
                rates = LearningStatsMutation.apply(sent, to: rates, destination: destination)!
                active = false
                return true
            })
        let interrupted = await switching.drain(userID: "alice")
        check(interrupted == .interrupted && writes == 1, "Account switch stops before the next destination")
        check(LearningStatsOutbox.pending(userID: "alice", defaults: reopened).count == 1,
              "Old-account response cannot clear a still-pending event")
        active = true
        _ = await batch.drain(userID: "alice")
        check(LearningStatsOutbox.pending(userID: "alice", defaults: defaults).isEmpty,
              "Signing back into the original account resumes safe delivery")

        // Review failures do not prevent unrelated saved statistics being delivered.
        LocalReviewScheduleStore.saveMistake(question, userID: "alice", now: now + 40 * 86_400, defaults: defaults)
        _ = LearningStatsOutbox.enqueue(event, defaults: defaults)
        var sends = 0
        let failingReview = LearningSyncBatch(defaults: defaults, isActive: { true }, isSubscribed: { true },
            uploadReview: { _, _ in false }, uploadDay: { _, _, _ in false },
            uploadStats: { _, _ in sends += 1; return true })
        let reviewFailure = await failingReview.drain(userID: "alice")
        check(reviewFailure == .retry && sends == 2, "Review retry leaves stats delivery independent")
        check(LocalReviewScheduleStore.pendingRecords(userID: "alice", subscribed: true, defaults: reopened).count == 1,
              "A failed review write remains durable")
        print("Learning sync regression checks passed (\(checks) checks)")
    }
}
