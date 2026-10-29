import Foundation

/// Compiled with the real answer handlers and service by test-review-answer-crash.py.
enum LegacyIncorrectAnswerServiceTests {
    static func run() -> Int {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            checks += 1
            precondition(condition(), message)
        }
        var question = QuizQuestion(id: "it.bank", question: "same prompt", choices: ["A", "B", "C", "D"],
                                    correctAnswerIndex: 1, explanation: "answer")
        let path = "IncorrectITAnswers/probe-user/"
        var currentUser = true
        var completed: Bool?
        var completions = 0
        func remove(at collection: String = "IncorrectITAnswers", userID: String = "probe-user") {
            completed = nil; completions = 0
            LegacyIncorrectAnswerService.removeCorrectAnswer(matching: question, at: collection,
                userID: userID, exam: "it", isCurrentUser: { currentUser }) {
                    completed = $0; completions += 1
                }
        }
        func seed() { Spy.reset(); Checks.seed(question); currentUser = true }

        seed()
        Database.instance.records["IncorrectInfoAnswers/probe-user/-same"] = Checks.payload(question)
        Database.instance.records["IncorrectITAnswers/other-user/-same"] = Checks.payload(question)
        var differentAnswer = question; differentAnswer.correctAnswerIndex = 0
        Database.instance.records[path + "-different-answer"] = Checks.payload(differentAnswer)
        remove()
        check(completed == true && completions == 1, "Resolve and complete once")
        check(Database.instance.records[path + "-actual"] == nil && Database.instance.records[path + "-duplicate"] == nil,
              "Remove all exact duplicates under their actual storage IDs")
        check(Database.instance.records[path + "-other"] != nil && Database.instance.records[path + "-different-answer"] != nil,
              "Keep the same prompt with different choices or a different answer")
        check(Database.instance.records["IncorrectInfoAnswers/probe-user/-same"] != nil,
              "Keep another qualification")
        check(Database.instance.records["IncorrectITAnswers/other-user/-same"] != nil,
              "Keep another account")

        for id: String? in [nil, "local_123", "scheduled_local_123", "it.bank", "bank/path", ".$#[]"] {
            question.id = id; seed(); remove()
            check(completed == true && Spy.rejected.isEmpty && Database.instance.records[path + "-actual"] == nil,
                  "Bank and local IDs, including no ID, never become Firebase paths")
        }

        for collection in ["IncorrectITAnswers", "IncorrectInfoAnswers", "IncorrectAppliedAnswers", "IncorrectESAnswers", "IncorrectITStrategyAnswers"] {
            Checks.seed(question, path: collection); Spy.reset(); remove(at: collection)
            check(completed == true && Database.instance.records[collection + "/probe-user/-actual"] == nil,
                  "Each legacy qualification uses its own existing records")
        }
        seed(); remove(at: "users")
        check(completed == false && Spy.operations.isEmpty, "Reject non-review collections")
        for key in ["", "bad.user", "user/path", "user#", "user$", "user[", "user]", "user\n", "user\u{7F}", String(repeating: "a", count: 769)] {
            seed(); remove(userID: key)
            check(completed == false && Spy.operations.isEmpty && Spy.rejected.isEmpty, "Reject invalid storage keys before Firebase")
        }
        check(ReviewStorageKey.isValid("-firebase_123") && ReviewStorageKey.isValid(String(repeating: "a", count: 768)),
              "Keep valid storage keys")

        seed(); Database.instance.failRead = true; remove()
        check(completed == false && Database.instance.records[path + "-actual"] != nil, "Read errors preserve data")
        seed(); Database.instance.failWrite = true; remove()
        check(completed == false && completions == 1 && Database.instance.records[path + "-actual"] != nil,
              "Write errors preserve data and complete once")
        Database.instance.failWrite = false; remove()
        check(completed == true && Database.instance.records[path + "-actual"] == nil, "A later retry can remove the record")
        seed(); Database.instance.uncached = [path + "-actual", path + "-duplicate"]; remove()
        check(completed == true && Database.instance.uncached.isEmpty && Database.instance.records[path + "-actual"] == nil,
              "Uncached transaction callbacks retry with server values")

        seed()
        Database.instance.beforeTransaction = { reference in
            guard reference.hasSuffix("-actual") else { return }
            var updated = Checks.payload(question); updated["lastAnsweredAt"] = 999
            Database.instance.records[reference] = updated
        }
        remove()
        check(completed == false && (Database.instance.records[path + "-actual"] as? [String: Any])?["lastAnsweredAt"] as? Int == 999,
              "Preserve a new mistake or progress written after the collection read")
        check(Database.instance.records[path + "-duplicate"] == nil, "A concurrent record does not prevent independent duplicate cleanup")

        seed(); Database.instance.beforeTransaction = { Database.instance.records[$0] = nil }; remove()
        check(completed == true && Database.instance.records[path + "-actual"] == nil,
              "Concurrent deletion cannot recreate a record")
        seed(); Database.instance.beforeRead = { currentUser = false }; remove()
        check(completed == false && !Spy.operations.contains(where: { $0.hasPrefix("write:") }),
              "Account switching during the read prevents all deletion")
        seed(); Database.instance.beforeTransaction = { _ in currentUser = false }; remove()
        check(completed == false && Database.instance.records[path + "-actual"] != nil,
              "Account switching during a transaction prevents deletion")
        seed(); currentUser = false; remove()
        check(completed == false && Spy.operations.isEmpty, "A stale session cannot start the read")

        seed()
        var old = question; old.question = "old edition"; old.id = "-actual"
        let live = QuizQuestion(id: "it.bank", question: question.question, choices: question.choices,
                                correctAnswerIndex: question.correctAnswerIndex, explanation: "new explanation")
        let entry = ReviewQuestionRevisionIndex.Entry(sourceLevel: "itBasic", question: live)
        let alias = ReviewQuestionRevisionIndex.Alias(identity: ReviewQuestionRevisionIndex.digest(ReviewQuestionRevisionIndex.rawKey(old)),
            snapshot: ReviewQuestionRevisionIndex.snapshotDigest(old), target: entry.key)
        let index = ReviewQuestionRevisionIndex(entries: [entry], aliases: [alias])
        ReviewQuestionContent.install { index }
        Database.instance.records[path + "-actual"] = Checks.payload(old)
        remove()
        check(completed == true && Database.instance.records[path + "-actual"] == nil,
              "Resolve an older edition using the existing scoped revision index")
        ReviewQuestionContent.install { ReviewQuestionRevisionIndex(entries: []) }

        for answer in [-1, 4] {
            question.correctAnswerIndex = answer; seed(); remove()
            check(completed == false && Spy.operations.isEmpty, "Malformed answers never start deletion")
            let probe = Probe(question, .incorrectITAnswer, online: true)
            probe.answerSelectionAction(index: 0)
            check(probe.quizResults.isEmpty && Spy.operations.isEmpty, "Malformed answers have no answer side effects")
        }
        return checks
    }
}
