#!/usr/bin/env python3
"""Compile the production Firebase adapter/readers against an in-memory transport.
No live accounts or databases are read or changed.
"""
from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
support=r'''
import Foundation
enum DataEventType { case value }
final class MutableData { var value: Any?; init(_ value: Any?) { self.value = value } }
struct TransactionResult {
    let committed: Bool
    static func abort() -> Self { Self(committed: false) }
    static func success(withValue: MutableData) -> Self { Self(committed: true) }
}
final class Database {
    static let instance = Database()
    var records: [String: Any] = [:]
    var transactions = 0
    var fullSnapshotWrites = 0
    var initiallyUncached = Set<String>()
    var uncachedRetries = 0
    var writesAllowed = true
    static func database() -> Database { instance }
    func reference() -> DatabaseReference { DatabaseReference(path: "") }
}
final class DatabaseReference {
    let path: String
    init(path: String) { self.path = path }
    func child(_ key: String) -> DatabaseReference { DatabaseReference(path: path.isEmpty ? key : path + "/" + key) }
    func observeSingleEvent(of: DataEventType, with block: (DataSnapshot) -> Void, withCancel: (Error) -> Void = { _ in }) {
        let prefix = path + "/"
        let children = Database.instance.records.keys.filter { $0.hasPrefix(prefix) && !$0.dropFirst(prefix.count).contains("/") }
            .sorted().map { DataSnapshot(reference: DatabaseReference(path: $0), value: Database.instance.records[$0]) }
        block(DataSnapshot(reference: self, value: nil, children: children))
    }
    func updateChildValues(_ values: [String: Any], withCompletionBlock completion: (Error?, DatabaseReference) -> Void) {
        Database.instance.fullSnapshotWrites += 1
        for (key, value) in values { Database.instance.records[key] = value is NSNull ? nil : value }
        completion(nil, self)
    }
    func runTransactionBlock(_ block: (MutableData) -> TransactionResult,
                             andCompletionBlock completion: ((Error?, Bool, DataSnapshot?) -> Void)?, withLocalEvents: Bool) {
        Database.instance.transactions += 1
        guard Database.instance.writesAllowed else {
            completion?(NSError(domain: "denied", code: 1), false, nil); return
        }
        if Database.instance.initiallyUncached.remove(path) != nil {
            let first = block(MutableData(nil))
            guard first.committed else { completion?(nil, false, nil); return }
            Database.instance.uncachedRetries += 1
        }
        let data = MutableData(Database.instance.records[path])
        let result = block(data)
        if result.committed { Database.instance.records[path] = data.value }
        completion?(nil, result.committed, DataSnapshot(reference: self, value: data.value))
    }
    func runTransactionBlock(_ block: (MutableData) -> TransactionResult) {
        Database.instance.transactions += 1
        guard Database.instance.writesAllowed else { return }
        let data = MutableData(Database.instance.records[path])
        if block(data).committed { Database.instance.records[path] = data.value }
    }
}
final class DataSnapshot {
    let ref: DatabaseReference
    let value: Any?
    let children: [Any]
    var key: String { ref.path.components(separatedBy: "/").last! }
    init(reference: DatabaseReference, value: Any?, children: [Any] = []) {
        ref = reference; self.value = value; self.children = children
    }
}
'''
service=(ROOT/'Quiz/ReviewQuestionContentService.swift').read_text().replace('import FirebaseDatabase','')
for name in ['IT','Info','Applied','ES','ITStrategy']:
 source=(ROOT/f'Quiz/QuizList/Quiz{name}IncorrectAnswerListView.swift').read_text()
 start=source.index(f'func fetch{name}IncorrectAnswers(');end=source.index('\n}\n',start)+2
 support+=source[start:end]+'\n'
# Compile the real outbox upload method as well as the legacy read adapters.
model=(ROOT/'Quiz/ReviewAccessPolicy.swift').read_text()
a=model.index('struct LocalScheduledReview:');b=model.index('/// Stores schedules',a)
support+=model[a:b]
pa=model.index('struct LocalReviewProgress:');pb=model.index('struct LocalScheduledReview:',pa)
support+=model[pa:pb]
service_source=(ROOT/'Quiz/ReviewScheduleService.swift').read_text()
a=service_source.index('    static func uploadLocalReview(');opening=service_source.index('{',a);depth=1;b=opening+1
while depth:
 depth+=(service_source[b]=='{')-(service_source[b]=='}');b+=1
support+='enum ReviewScheduleService { static let incorrectAnswersPath = "IncorrectAnswers"; static let masteredAnswersPath = "MasteredAnswers"\n'+service_source[a:b]+'\n}\n'
support+=r'''
@main struct Checks {
    static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ label: String) { checks += 1; precondition(condition(), label) }
        let old = QuizQuestion(id: "remote", question: "old prompt", choices: ["old A", "old B", "old C", "old D"],
                               correctAnswerIndex: 0, explanation: "old explanation")
        let scopes = [("it", "itBasic", "IncorrectITAnswers"), ("info", "infoBasic", "IncorrectInfoAnswers"),
                      ("applied", "appliedBasic", "IncorrectAppliedAnswers")]
        var entries: [ReviewQuestionRevisionIndex.Entry] = []
        var aliases: [ReviewQuestionRevisionIndex.Alias] = []
        for (exam, level, _) in scopes {
            let q = QuizQuestion(id: exam + ".bank", question: exam + " current", choices: ["A", "B", "C", "D"],
                                 correctAnswerIndex: 1, explanation: exam + " explanation")
            let e = ReviewQuestionRevisionIndex.Entry(sourceLevel: level, question: q); entries.append(e)
            aliases.append(.init(identity: ReviewQuestionRevisionIndex.digest(ReviewQuestionRevisionIndex.rawKey(old)),
                                 snapshot: ReviewQuestionRevisionIndex.snapshotDigest(old), target: e.key))
        }
        let index = ReviewQuestionRevisionIndex(entries: entries, aliases: aliases)
        ReviewQuestionContent.install { index }
        check(ReviewQuestionContent.updated(old) == old, "Ambiguous unscoped content is retained")
        let value: [String: Any] = ["quizQuestion": old.question, "choices": old.choices, "correctAnswerIndex": 0,
                                  "explanation": old.explanation, "reviewStage": 2, "nextReviewAt": 888, "lastAnsweredAt": 777]
        for (_, _, path) in scopes {
            Database.instance.records[path + "/user/remote"] = value
            Database.instance.initiallyUncached.insert(path + "/user/remote")
        }
        let readers: [(String, (String, @escaping ([QuizQuestion]) -> Void) -> Void)] = [
            ("it", fetchITIncorrectAnswers), ("info", fetchInfoIncorrectAnswers), ("applied", fetchAppliedIncorrectAnswers)]
        for (exam, fetch) in readers {
            fetch("user") { questions in
                check(questions.count == 1 && questions[0].id == "remote", "Legacy reader keeps remote storage ID")
                check(questions[0].question == exam + " current" && questions[0].correctAnswerIndex == 1,
                      "Legacy reader resolves within its own exam")
            }
        }
        for (_, level, path) in scopes {
            let stored = Database.instance.records[path + "/user/remote"] as! [String: Any]
            check(stored["sourceQuizLevel"] as? String == level && stored["reviewStage"] as? Int == 2
                  && stored["nextReviewAt"] as? Int == 888 && stored["lastAnsweredAt"] as? Int == 777,
                  "Content transaction preserves scheduling and adds known source")
        }
        check(Database.instance.uncachedRetries == 3, "Uncached first transaction retries with server data in all three exams")
        let writes = Database.instance.transactions
        fetchITIncorrectAnswers(userId: "user") { _ in }
        check(Database.instance.transactions == writes, "Canonical remote data is not repeatedly written")
        let deleted = DatabaseReference(path: "deleted")
        check(ReviewQuestionContentService.question(from: value, id: "remote", exam: "it", reference: deleted)?.question == "it current",
              "Read-through works before a cloud patch completes")
        check(Database.instance.records["deleted"] == nil, "Deleted entry is not recreated")
        var concurrent = value; concurrent["explanation"] = "concurrently edited"
        Database.instance.records["concurrent"] = concurrent
        _ = ReviewQuestionContentService.question(from: value, id: "remote", exam: "it", reference: DatabaseReference(path: "concurrent"))
        check((Database.instance.records["concurrent"] as! [String: Any])["explanation"] as? String == "concurrently edited",
              "Concurrent edition is not overwritten")
        Database.instance.records["denied"] = value; Database.instance.writesAllowed = false
        let denied = DatabaseReference(path: "denied")
        check(ReviewQuestionContentService.question(from: value, id: "remote", exam: "info", reference: denied)?.correctAnswerIndex == 1,
              "Failed cloud write cannot restore stale content to the UI")
        check((Database.instance.records["denied"] as! [String: Any])["quizQuestion"] as? String == old.question,
              "Denied cloud write makes no destructive change")
        Database.instance.writesAllowed = true
        _ = ReviewQuestionContentService.question(from: value, id: "remote", exam: "info", reference: denied)
        check((Database.instance.records["denied"] as! [String: Any])["quizQuestion"] as? String == "info current",
              "A later read retries failed content migration")
        let live = ReviewQuestionContent.updated(old, exam: "it")
        var progress = LocalReviewProgress(nextReviewAt: Date()); progress.stage = 2
        let record = LocalScheduledReview(id: "local", question: live, progress: progress, legacyImport: false,
            remoteID: "remote", updatedAt: Date(timeIntervalSince1970: 10), syncRevision: "content-revision", contentSyncOnly: true)
        Database.instance.records["IncorrectAnswers/user/remote"] = nil
        var latestMastery = value
        latestMastery["reviewStage"] = 3; latestMastery["masteredAt"] = 999; latestMastery["createdAt"] = 42
        Database.instance.records["MasteredAnswers/user/remote"] = latestMastery
        Database.instance.initiallyUncached.insert("MasteredAnswers/user/remote")
        var uploaded = false
        ReviewScheduleService.uploadLocalReview(record, userId: "user") { uploaded = $0 }
        let mastered = Database.instance.records["MasteredAnswers/user/remote"] as! [String: Any]
        check(uploaded && mastered["quizQuestion"] as? String == "it current", "Content outbox patches the current mastery collection")
        check(mastered["reviewStage"] as? Int == 3 && mastered["masteredAt"] as? Int == 999
              && mastered["createdAt"] as? Int == 42, "Content outbox preserves concurrent mastery and creation date")
        check(Database.instance.records["IncorrectAnswers/user/remote"] == nil, "Content outbox does not move mastery back to pending")
        check(Database.instance.uncachedRetries == 4, "Content outbox also handles an initially uncached server record")
        check(Database.instance.fullSnapshotWrites == 0, "Content migration never uploads a full stale progress snapshot")
        Database.instance.writesAllowed = false
        ReviewScheduleService.uploadLocalReview(record, userId: "user") { uploaded = $0 }
        check(!uploaded, "Failed content transaction remains queued for retry")
        Database.instance.writesAllowed = true
        ReviewScheduleService.uploadLocalReview(record, userId: "user") { uploaded = $0 }
        check(uploaded, "Retried content transaction is acknowledged")
        let beforeTransactions = Database.instance.transactions
        for id in ["it.bank", "invalid/path", ""] {
            var invalid = record; invalid.remoteID = id
            ReviewScheduleService.uploadLocalReview(invalid, userId: "user") { uploaded = $0 }
            check(!uploaded && Database.instance.transactions == beforeTransactions,
                  "Invalid cached remote IDs are rejected before reaching the SDK")
        }
        var invalidAnswer = record; invalidAnswer.question.correctAnswerIndex = 99
        ReviewScheduleService.uploadLocalReview(invalidAnswer, userId: "user") { uploaded = $0 }
        check(!uploaded && Database.instance.transactions == beforeTransactions,
              "Malformed cached questions cannot reach cloud sync")
        ReviewScheduleService.uploadLocalReview(record, userId: "invalid.user") { uploaded = $0 }
        check(!uploaded && Database.instance.transactions == beforeTransactions,
              "Invalid user storage keys cannot reach cloud sync")

        let legacyReaders: [(String, (String, @escaping ([QuizQuestion]) -> Void) -> Void)] = [
            ("IncorrectITAnswers", fetchITIncorrectAnswers), ("IncorrectInfoAnswers", fetchInfoIncorrectAnswers),
            ("IncorrectAppliedAnswers", fetchAppliedIncorrectAnswers), ("IncorrectESAnswers", fetchESIncorrectAnswers),
            ("IncorrectITStrategyAnswers", fetchITStrategyIncorrectAnswers)
        ]
        for (path, fetch) in legacyReaders {
            for answer in [-1, 4] {
                var invalid = value; invalid["correctAnswerIndex"] = answer
                Database.instance.records[path + "/malformed/invalid"] = invalid
                fetch("malformed") { questions in
                    check(questions.isEmpty, "Every legacy reader filters invalid saved correct-answer indices")
                }
            }
        }
        print("Question revision Firebase adapter checks passed (\(checks) checks)")
    }
}
'''
with tempfile.TemporaryDirectory(prefix='question-revision-adapters-') as temp:
 path=Path(temp);(path/'Transport.swift').write_text(support);(path/'Service.swift').write_text(service)
 subprocess.run(['xcrun','swiftc',str(ROOT/'Quiz/QuizQuestion.swift'),str(ROOT/'Quiz/ReviewQuestionContent.swift'),
                 str(ROOT/'Quiz/ReviewQuestionContentPayload.swift'),str(ROOT/'Quiz/ReviewSyncPayload.swift'),str(path/'Service.swift'),str(path/'Transport.swift'),
                 '-o',str(path/'tests')],check=True)
 subprocess.run([str(path/'tests')],check=True)
