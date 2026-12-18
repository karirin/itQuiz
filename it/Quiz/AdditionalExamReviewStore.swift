import Foundation

/// Qualification lists include local mistakes and due reviews restored from the cloud.
enum AdditionalExamReviewStore {
    static func questions(exam: AdditionalExam, userID: String, now: Date = Date(),
                          defaults: UserDefaults = .standard) -> [QuizQuestion] {
        let local = LocalIncorrectAnswerStore.questions(userId: userID, category: exam.reviewLevel.localReviewCategory)
        let levels = Set(exam.categories.map(\.id))
        let scheduled = LocalReviewScheduleStore.dueQuestions(userID: userID, now: now, defaults: defaults)
            .filter { levels.contains($0.sourceQuizLevel ?? "") }
        return LocalIncorrectAnswerStore.merged(local: local, remote: scheduled)
    }
}
