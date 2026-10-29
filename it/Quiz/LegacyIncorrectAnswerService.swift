import Foundation
import FirebaseDatabase

/// Question IDs can come from a bank, a local cache, or Firebase. Resolve the
/// actual legacy storage references by content instead of treating IDs as paths.
enum LegacyIncorrectAnswerService {
    private static let paths: Set<String> = [
        "IncorrectITAnswers", "IncorrectInfoAnswers", "IncorrectAppliedAnswers",
        "IncorrectESAnswers", "IncorrectITStrategyAnswers"
    ]

    static func removeCorrectAnswer(
        matching question: QuizQuestion,
        at path: String,
        userID: String,
        exam: String?,
        isCurrentUser: @escaping () -> Bool,
        completion: ((Bool) -> Void)? = nil
    ) {
        guard paths.contains(path), ReviewStorageKey.isValid(userID),
              question.hasValidAnswer, isCurrentUser() else {
            completion?(false)
            return
        }
        let target = ReviewQuestionContent.updated(question, exam: exam)
        let targetKey = ReviewQuestionRevisionIndex.rawKey(target)
        let reference = Database.database().reference().child(path).child(userID)
        reference.observeSingleEvent(of: .value) { snapshot in
            guard isCurrentUser() else { completion?(false); return }
            let matches = snapshot.children.compactMap { child -> (DataSnapshot, [String: Any])? in
                guard let child = child as? DataSnapshot,
                      let values = child.value as? [String: Any],
                      let saved = ReviewQuestionContentPayload.question(from: values, id: child.key),
                      ReviewQuestionRevisionIndex.rawKey(ReviewQuestionContent.updated(saved, exam: exam)) == targetKey
                else { return nil }
                return (child, values)
            }

            // Remove duplicates too, but preserve records changed after the read.
            func remove(at index: Int, succeeded: Bool) {
                guard isCurrentUser() else { completion?(false); return }
                guard index < matches.count else { completion?(succeeded); return }
                let (child, expected) = matches[index]
                child.ref.runTransactionBlock({ data in
                    guard isCurrentUser() else { return .abort() }
                    // An uncached first invocation must let Firebase retry with
                    // server data. An already deleted record stays deleted.
                    if data.value == nil || data.value is NSNull { return .success(withValue: data) }
                    guard let current = data.value as? [String: Any],
                          NSDictionary(dictionary: current).isEqual(to: expected) else { return .abort() }
                    data.value = nil
                    return .success(withValue: data)
                }, andCompletionBlock: { error, committed, _ in
                    remove(at: index + 1, succeeded: succeeded && error == nil && committed)
                }, withLocalEvents: false)
            }
            remove(at: 0, succeeded: true)
        } withCancel: { _ in completion?(false) }
    }
}
