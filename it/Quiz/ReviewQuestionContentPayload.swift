import Foundation

/// Updates only content fields. Progress, dates, counts, and transport IDs are
/// intentionally absent so an editorial revision cannot become a learning event.
enum ReviewQuestionContentPayload {
    static func question(from value: [String: Any], id: String) -> QuizQuestion? {
        guard let prompt = value["quizQuestion"] as? String,
              let choices = value["choices"] as? [String],
              let answer = value["correctAnswerIndex"] as? Int,
              choices.indices.contains(answer), let explanation = value["explanation"] as? String else { return nil }
        return QuizQuestion(id: id, question: prompt, choices: choices, correctAnswerIndex: answer,
                            explanation: explanation, sourceQuizLevel: value["sourceQuizLevel"] as? String)
    }
    static func patch(from saved: QuizQuestion, to current: QuizQuestion) -> [String: Any] {
        guard saved != current else { return [:] }
        var patch: [String: Any] = [:]
        if saved.question != current.question { patch["quizQuestion"] = current.question }
        if saved.choices != current.choices { patch["choices"] = current.choices }
        if saved.correctAnswerIndex != current.correctAnswerIndex { patch["correctAnswerIndex"] = current.correctAnswerIndex }
        if saved.explanation != current.explanation { patch["explanation"] = current.explanation }
        if let source = current.sourceQuizLevel, saved.sourceQuizLevel != source { patch["sourceQuizLevel"] = source }
        return patch
    }
    static func revisingStoredContent(_ value: Any?, matching expected: QuizQuestion) -> [String: Any]? {
        guard var values = value as? [String: Any],
              let saved = question(from: values, id: expected.id ?? "") else { return nil }
        let scope = expected.sourceQuizLevel.flatMap(ReviewQuestionRevisionIndex.exam)
        let current = ReviewQuestionContent.updated(saved, exam: scope)
        let expected = ReviewQuestionContent.updated(expected)
        guard ReviewQuestionRevisionIndex.rawKey(current) == ReviewQuestionRevisionIndex.rawKey(expected) else { return nil }
        for (key, value) in patch(from: saved, to: current) { values[key] = value }
        return values
    }

    static func applying(_ patch: [String: Any], to value: Any?, expected: QuizQuestion) -> [String: Any]? {
        guard var values = value as? [String: Any],
              let actual = question(from: values, id: expected.id ?? ""), actual == expected else { return nil }
        for (key, value) in patch { values[key] = value }
        return values
    }
}
