import Foundation

enum VideoStudyQuestionsTests {
    static func verify() {
        let banks: [(QuizLevel, [QuizQuestion], Int)] = [
            (.itBasic, ITPassportQuestionBank.basic, 12),
            (.itTechnology, ITPassportQuestionBank.technology, 14),
            (.itStrategy, ITPassportQuestionBank.strategy, 13),
            (.itManagement, ITPassportQuestionBank.management, 11),
            (.infoBasic, FundamentalQuestionBank.basic, 17),
            (.infoTechnology, FundamentalQuestionBank.technology, 22),
            (.infoStrategy, FundamentalQuestionBank.strategy, 5),
            (.infoManagement, FundamentalQuestionBank.management, 6)
        ]
        var additions = [String: QuizQuestion]()
        var topics = Set<String>()
        var prompts = Set<String>()
        let original = ITPassportQuestionBank.all + FundamentalQuestionBank.all
        let originalPrompts = Set(original.map(\.question))
        let originalIDs = Set(original.compactMap(\.id))
        for (level, bank, count) in banks {
            let mixed = VideoStudyQuestions.study(bank, level: level)
            precondition(mixed.count == bank.count + count)
            precondition(Set(mixed.compactMap(\.id)).isSuperset(of: bank.compactMap(\.id)))
            let extra = mixed.filter { !originalIDs.contains($0.id!) }
            precondition(extra.count == count)
            for question in extra {
                let id = question.id!
                let prefix = level.description.hasPrefix("it") ? "it.video." : "fe.video.fe_"
                precondition(id.hasPrefix(prefix) && id.contains(".practice."))
                precondition(question.sourceQuizLevel == level.description)
                precondition(!originalPrompts.contains(question.question) && prompts.insert(question.question).inserted)
                let topic = String(id.split(separator: ".")[2])
                precondition(topics.insert(topic).inserted)
                var source = question
                source.sourceQuizLevel = nil
                precondition(LearningVideoPracticeQuestions.families(for: topic).joined().contains(source))
                additions[id] = question
            }
            // An existing prompt or ID wins even if the other field differs.
            var samePrompt = extra[0], sameID = extra[1]
            samePrompt.id = nil
            sameID.question = "Edited question"
            let collision = VideoStudyQuestions.study([samePrompt, sameID], level: level)
            precondition(collision.count == count && collision.contains(samePrompt) && collision.contains(sameID))
        }
        precondition(additions.count == 100 && VideoStudyQuestions.study([], level: .appliedBasic).isEmpty)

        let dungeons: [(LearningVideoExam, [QuizQuestion], Int)] = [
            (.itPassport, ITDungeonBank().extendedQuizList, 44),
            (.basicInfo, InfoDungeonBank().quizBeginnerList, 35)
        ]
        var shared = [QuizQuestion]()
        for (exam, bank, count) in dungeons {
            let first = VideoStudyQuestions.dungeon(bank, exam: exam)
            let extra = first.filter { $0.id?.contains(".practice.") == true }
            precondition(first.count == bank.count + count && extra.count == count)
            precondition(first != VideoStudyQuestions.dungeon(bank, exam: exam))
            precondition(Set(extra.map(\.question)).isDisjoint(with: bank.map(\.question)))
            for q in extra {
                precondition(q == additions[q.id!] && q.recommendedTimeLimit == 30)
                precondition(q.sourceQuizLevel!.hasPrefix(exam == .itPassport ? "it" : "info"))
            }
            shared += extra
        }
        precondition(!shared.contains { $0.id!.contains(".sheet.") || $0.id!.contains(".fe_graph.") })
        verifyReviews(study: Array(additions.values), dungeon: shared)
        print("PASS: 100 unique study questions across 8 categories, 44 IT and 35 FE dungeon questions, review deduplication and sources")
    }

    private static func verifyReviews(study: [QuizQuestion], dungeon: [QuizQuestion]) {
        let suite = "video-study-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date()
        // Mistakes are saved by content. A second encounter must share the same schedule.
        for var question in study + dungeon {
            question.id = nil
            LocalReviewScheduleStore.saveMistake(question, userID: "tester", now: now, defaults: defaults)
        }
        let due = LocalReviewScheduleStore.dueQuestions(userID: "tester", now: now.addingTimeInterval(86401),
                                                       defaults: defaults)
        let expected = Dictionary(uniqueKeysWithValues: study.map { (ReviewAccessPolicy.key($0), $0.sourceQuizLevel!) })
        precondition(due.count == expected.count && Set(due.map(ReviewAccessPolicy.key)) == Set(expected.keys))
        for question in due {
            precondition(question.sourceQuizLevel == expected[ReviewAccessPolicy.key(question)])
        }
    }
}
