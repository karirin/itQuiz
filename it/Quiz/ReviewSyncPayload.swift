import Foundation

enum ReviewSyncPayload {
    static let incorrectPath = "IncorrectAnswers"
    static let masteredPath = "MasteredAnswers"

    static func updates(for record: LocalScheduledReview, userID: String) -> [String: Any] {
        let question = ReviewQuestionContent.updated(record.question)
        let id = record.remoteID ?? "local_\(record.id)"
        func milliseconds(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1_000) }
        var values: [String: Any] = ["quizQuestion": question.question,
            "choices": question.choices, "correctAnswerIndex": question.correctAnswerIndex,
            "explanation": question.explanation, "reviewStage": record.progress.stage,
            "lastAnsweredAt": milliseconds(record.updatedAt ?? .distantPast)]
        if let source = question.sourceQuizLevel { values["sourceQuizLevel"] = source }
        if let date = record.progress.nextReviewAt { values["nextReviewAt"] = milliseconds(date) }
        if let date = record.progress.masteredAt { values["masteredAt"] = milliseconds(date) }
        // Moving in either direction removes the old collection entry atomically.
        if record.progress.masteredAt != nil {
            return ["\(incorrectPath)/\(userID)/\(id)": NSNull(),
                    "\(masteredPath)/\(userID)/\(id)": values]
        }
        return ["\(incorrectPath)/\(userID)/\(id)": values,
                "\(masteredPath)/\(userID)/\(id)": NSNull()]
    }
}
