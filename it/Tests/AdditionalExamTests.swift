import Foundation

@main
struct AdditionalExamTests {
    @MainActor static func main() throws {
        var checks = 0
        func check(_ value: @autoclosure () -> Bool, _ label: String) {
            checks += 1
            precondition(value(), label)
        }
        let index = QuestionBankReviewCatalog.makeIndex()
        ReviewQuestionContent.install { index }
        let suite = "additional-exams-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let user = "qualification-test-\(UUID().uuidString)"
        defer {
            defaults.removePersistentDomain(forName: suite)
            UserDefaults.standard.removeObject(forKey: "localReviewSchedule.v1.\(user)")
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            try? FileManager.default.removeItem(at: support.appendingPathComponent("ITQuizReviewCache/\(user).json"))
        }
        var ids = Set<String>(), prompts = Set<String>()
        var answers = [0, 0, 0, 0]
        let now = Date()
        for exam in AdditionalExam.allCases {
            check(exam.categories.count == 4, "Four categories in \(exam.rawValue)")
            check(exam.reviewLevel.isLocalIncorrectReview, "Review mode is recognized")
            check(exam.reviewLevel.additionalExam == exam, "Review belongs to the selected exam")
            check(AdditionalExamQuestionBank.questions(for: exam.reviewLevel).isEmpty, "Review uses saved questions")
            for category in exam.categories {
                check(category.questions.count == 100, "One hundred questions per category")
                check(category.level.additionalExam == exam, "Category belongs to the selected exam")
                check(category.level.mistakeRetryLevel == exam.reviewLevel, "Retry keeps the exam scope")
                check(category.level.localReviewCategory == exam.reviewLevel.localReviewCategory, "Wrong answers and reviews use the same scope")
                check(category.level.localReviewCategory.revisionExam == exam.rawValue, "Review revision exam scope")
                check(!category.level.isLocalIncorrectReview, "Normal practice is not a review")
                check(category.level.battleAssetLevel == category.level, "Field-specific monster artwork")
                check(category.level.additionalExamBackgroundName == "\(category.id)Background", "Field-specific background")
                for stage in 1...2 {
                    let artwork = "\(category.id)Monster\(stage)"
                    check(PracticeMonsterNames.name(for: artwork) != "モンスター", "Dedicated monster name")
                }
                for question in category.questions {
                    check(question.id.map { ids.insert($0).inserted } == true, "Unique bank ID")
                    check(prompts.insert(question.question).inserted, "Unique prompt")
                    check(question.isFourChoices && question.hasValidAnswer, "Four valid choices")
                    check(Set(question.choices).count == 4 && question.choices.allSatisfy { !$0.isEmpty }, "Distinct nonempty choices")
                    check(!question.explanation.isEmpty, "Every question has an explanation")
                    check(question.sourceQuizLevel == category.id, "Source survives transport")
                    check(ReviewQuestionRevisionIndex.exam(for: category.id) == exam.rawValue, "Current catalog recognizes the exam")
                    answers[question.correctAnswerIndex] += 1
                    var old = question; old.id = "-remote-key"; old.explanation = "previous edition"
                    let updated = ReviewQuestionContent.updated(old)
                    check(updated.explanation == question.explanation && updated.id == old.id, "Review uses live content while keeping its storage ID")
                    check(ReviewQuestionContent.updated(old, exam: exam.rawValue == "sg" ? "sc" : "sg") == old,
                          "Another exam cannot replace the saved question")
                }
                let event = LearningStatsEvent(id: UUID().uuidString, userID: user, quizType: category.id,
                                               answers: 10, correct: 7, completedAt: now)!
                let totals = LearningStatsMutation.apply(event, to: nil, destination: .rates)!
                let bucket = totals[category.id] as! [String: Int]
                check(bucket["answer"] == 10 && bucket["correct"] == 7, "New category records its own accuracy")
                let repeated = LearningStatsMutation.apply(event, to: totals, destination: .rates)!
                check((repeated[category.id] as! [String: Int]) == bucket, "Retry cannot duplicate category accuracy")
                let daily = LearningStatsMutation.apply(event, to: nil, destination: .answers)!
                check((daily[category.id] as! [String: Int])[event.day] == 10, "New category contributes to daily learning totals")
                let first = category.questions[0]
                let wrong = IncorrectAnswer(userId: user, quizQuestion: first.question, choices: first.choices,
                    correctAnswerIndex: first.correctAnswerIndex, explanation: first.explanation, sourceQuizLevel: category.id)
                check(LocalIncorrectAnswerStore.save(wrong, quizLevel: category.level).succeeded, "Save real wrong answer")
                check(LocalIncorrectAnswerStore.save(wrong, quizLevel: category.level).succeeded, "Repeated mistake can be saved")
            }
            let saved = LocalIncorrectAnswerStore.questions(userId: user, category: exam.reviewLevel.localReviewCategory)
            check(saved.count == 4, "Repeated mistakes deduplicate within the exam")
            check(saved.allSatisfy { ReviewQuestionRevisionIndex.exam(for: $0.sourceQuizLevel ?? "") == exam.rawValue }, "Other exams stay out of the review list")
            let first = saved[0]
            LocalIncorrectAnswerStore.remove(userId: user, category: exam.reviewLevel.localReviewCategory, matching: first)
            check(LocalIncorrectAnswerStore.count(userId: user, category: exam.reviewLevel.localReviewCategory) == 3, "Correct review removes only that saved mistake")
            check(LocalIncorrectAnswerStore.count(userId: user+"-other", category: exam.reviewLevel.localReviewCategory) == 0, "Accounts remain isolated")
        }
        check(ids.count == 1600, "1600 questions")
        check(answers.max()! - answers.min()! <= 8, "Correct answers spread across the four positions")
        let all = AdditionalExam.allCases.flatMap { $0.categories.flatMap(\.questions) }
        let reference = try JSONDecoder().decode([String: String].self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        for (id, answer) in reference {
            let question = all.first { $0.id == id }!
            check(question.choices[question.correctAnswerIndex] == answer,
                  "Calculated network and SQL answer: \(id)")
        }
        for question in all.prefix(5) {
            check(ReviewAccessPolicy.record(question, userID: user, subscribed: false, now: now, defaults: defaults), "Free review answer accepted")
        }
        for exam in AdditionalExam.allCases {
            let questions = exam.categories.flatMap(\.questions)
            check(ReviewAccessPolicy.available(questions, userID: user, subscribed: false, now: now, defaults: defaults).isEmpty,
                  "Changing exams cannot reset the daily free limit")
            check(ReviewAccessPolicy.available(questions, userID: user, subscribed: true, now: now, defaults: defaults).count == 400,
                  "Subscribed users can review all eligible questions")
        }
        let remoteUser = user + "-remote"
        for exam in AdditionalExam.allCases {
            var question = exam.categories[0].questions[0]
            question.id = "-cloud-" + exam.rawValue
            LocalReviewScheduleStore.importRemote(question,
                progress: LocalReviewProgress(nextReviewAt: now.addingTimeInterval(-60)),
                userID: remoteUser, updatedAt: now, defaults: defaults)
        }
        for exam in AdditionalExam.allCases {
            let restored = AdditionalExamReviewStore.questions(exam: exam, userID: remoteUser, now: now, defaults: defaults)
            check(restored.count == 1 && restored[0].sourceQuizLevel == exam.categories[0].id,
                  "Restored cloud review belongs only to its qualification")
            let question = restored[0]
            _ = LocalReviewScheduleStore.recordAnswer(question, correct: true, userID: remoteUser,
                                                     now: now, defaults: defaults)
            check(AdditionalExamReviewStore.questions(exam: exam, userID: remoteUser, now: now, defaults: defaults).isEmpty,
                  "Completed cloud review leaves the due list until its next scheduled date")
        }
        let scheduled = LocalReviewScheduleStore.records(userID: user)
        check(scheduled.count == 16, "Every category reaches scheduled review storage")
        check(Set(scheduled.compactMap { $0.question.sourceQuizLevel }).count == 16, "Scheduled storage keeps every source category")
        print("Passed \(checks) checks; 1600 questions; answer positions \(answers)")
    }
}
