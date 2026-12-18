import Foundation

/// Both ordinary quizzes and saved reviews read these same live bank literals.
enum QuestionBankReviewCatalog {
    static func makeIndex() -> ReviewQuestionRevisionIndex {
        var entries: [ReviewQuestionRevisionIndex.Entry] = []
        func add(_ questions: [QuizQuestion], _ source: String) {
            entries += questions.map { .init(sourceLevel: source, question: $0) }
        }
        add(ITPassportQuestionBank.basic, "itBasic")
        add(ITPassportQuestionBank.technology, "itTechnology")
        add(ITPassportQuestionBank.strategy, "itStrategy")
        add(ITPassportQuestionBank.management, "itManagement")
        add(FundamentalQuestionBank.basic, "infoBasic")
        add(FundamentalQuestionBank.technology, "infoTechnology")
        add(FundamentalQuestionBank.strategy, "infoStrategy")
        add(FundamentalQuestionBank.management, "infoManagement")
        add(AppliedQuestionBank.basic, "appliedBasic")
        add(AppliedQuestionBank.technology, "appliedTechnology")
        add(AppliedQuestionBank.strategy, "appliedStrategy")
        add(AppliedQuestionBank.management, "appliedManagement")
        for exam in AdditionalExam.allCases {
            for category in exam.categories { add(category.questions, category.level.description) }
        }
        return ReviewQuestionRevisionIndex(entries: entries, aliases: QuestionBankHistoricalRevisions.aliases)
    }
}
