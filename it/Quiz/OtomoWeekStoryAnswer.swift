import Foundation

extension AdventureQuestion {
    func recordFirstWeekAnswer(userID: String, correct: Bool, course: AdventureCourse) {
        let item = QuizQuestion(id: id, question: question, choices: choices, correctAnswerIndex: correctAnswerIndex,
                                explanation: explanation, sourceQuizLevel: AdventureQuizBank.level(for: course).description)
        OtomoWeekExperiment.shared.recordAnswer(userID: userID, question: item, correct: correct)
    }
}
