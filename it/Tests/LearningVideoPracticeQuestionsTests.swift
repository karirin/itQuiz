import Foundation

// Use the actual bank literals without importing unrelated course UI dependencies.
enum ITPassportQuestionBank {
    static let all = basic + technology + strategy + management
}
enum FundamentalQuestionBank {
    static let all = basic + technology + strategy + management
}

@main
struct LearningVideoPracticeQuestionsTests {
    struct SourceQuestion: Decodable {
        let topic: String
        let exam: String
        let id: String
        let question: String
        let choices: [String]
        let correctAnswerIndex: Int
    }
    struct Manifest: Decodable {
        struct Topic: Decodable { let id: String }
        let topics: [Topic]
    }
    struct Seeded: RandomNumberGenerator {
        var value: UInt64 = 9
        mutating func next() -> UInt64 {
            value = value &* 6364136223846793005 &+ 1442695040888963407
            return value
        }
    }

    static func verifyRounds(_ groups: [[QuizQuestion]]) {
        var rng = Seeded()
        var previous: [QuizQuestion] = []
        var seen = Set<String>()
        let families = Dictionary(uniqueKeysWithValues: groups.enumerated().flatMap { index, questions in
            questions.map { ($0.id!, index) }
        })
        for _ in 0..<120 {
            let draw = LearningVideoPracticeQuestions.draw(from: groups, excluding: previous, using: &rng)
            let ids = Set(draw.compactMap(\.id))
            precondition(draw.count == 5 && ids.count == 5 && ids.isDisjoint(with: previous.compactMap(\.id)))
            precondition(Set(ids.compactMap { families[$0] }).count == 5)
            seen.formUnion(ids)
            previous = draw
        }
        precondition(seen.count == 30)
        var session = LearningVideoPracticePreviewSession(questions: previous)
        session.start()
        for i in 0..<5 {
            let correct = session.question.correctAnswerIndex
            precondition(session.answer(i == 1 ? -1 : (i == 3 ? (correct + 1) % 4 : correct)))
            if i < 4 { precondition(session.completedRoundCorrectCount == nil) }
            else { precondition(session.completedRoundCorrectCount == 3) }
            session.reviewVideo()
            session.returnFromVideo()
            precondition(session.question == previous[i] && session.selected != nil)
            session.advance()
        }
        precondition(session.phase == .result && session.correctCount == 3)
        precondition(session.completedRoundCorrectCount == 3)
        session.retry()
        precondition(session.queue == [1, 3])
        for i in [1, 3] {
            precondition(session.question == previous[i])
            precondition(session.answer(session.question.correctAnswerIndex))
            session.advance()
        }
        precondition(session.phase == .result && session.correctCount == 5)
        precondition(session.completedRoundCorrectCount == nil)
        session.start()
        precondition(session.completedRoundCorrectCount == nil)
        precondition(session.practiceQuestions == previous && session.correctCount == 0)
        for _ in 0..<5 {
            precondition(session.answer(-1))
            session.advance()
        }
        precondition(session.completedRoundCorrectCount == 0)
        session.retry()
        for _ in 0..<5 {
            precondition(session.answer(session.question.correctAnswerIndex))
            session.advance()
        }
        precondition(session.completedRoundCorrectCount == nil)
    }

    static func main() throws {
        let fixtureRoot = URL(fileURLWithPath: CommandLine.arguments[1])
        let decoder = JSONDecoder()
        var resolvedIDs = Set<String>()
        var allTopics = Set<String>()
        var singleTopics = 0
        var unlinkedTopics = 0
        for (file, count, prefix) in [("learning-videos-manifest.json", 72, "it."),
                                      ("learning-videos-fe-manifest.json", 69, "fe.")] {
            let manifest = try decoder.decode(Manifest.self, from: Data(contentsOf: fixtureRoot.appendingPathComponent(file)))
            precondition(manifest.topics.count == count)
            for topic in manifest.topics {
                let groups = LearningVideoPracticeQuestions.families(for: topic.id)
                guard let linkedID = LearningVideoPracticeQuestions.questionIDs[topic.id] else {
                    // Lessons whose confirmation question is original to the video show no practice button.
                    precondition(groups.isEmpty && LearningVideoPracticeQuestions.questionCount(for: topic.id) == 0, topic.id)
                    unlinkedTopics += 1
                    continue
                }
                allTopics.insert(topic.id)
                if groups.count == 1 {
                    // Added lessons reuse their video's in-app question, as AP lessons do.
                    let question = groups[0]
                    precondition(question.count == 1 && question[0].id == linkedID && question[0].hasValidAnswer, topic.id)
                    precondition(LearningVideoPracticeQuestions.questionCount(for: topic.id) == 1)
                    precondition(LearningVideoPracticeQuestions.draw(from: groups).map(\.id) == [linkedID])
                    singleTopics += 1
                    continue
                }
                let questions = groups.flatMap { $0 }
                precondition(questions.count == 30 && Set(questions.map(\.question)).count == 30, topic.id)
                precondition(groups.count >= 5 && groups.allSatisfy { $0.count == groups[0].count })
                for question in questions {
                    precondition(question.id?.hasPrefix(prefix) == true, "Cross-exam question: \(topic.id)")
                    precondition(question.hasValidAnswer && question.isFourChoices && !question.explanation.isEmpty)
                    precondition(Set(question.choices).count == 4 && !question.choices.contains(""))
                    precondition(resolvedIDs.insert(question.id!).inserted, "Duplicate question ID")
                }
                verifyRounds(groups)
            }
        }
        precondition(resolvedIDs.count == 3450)
        let ap = try decoder.decode(Manifest.self, from: Data(contentsOf:
            fixtureRoot.appendingPathComponent("learning-videos-ap-manifest.json")))
        let scripts = try decoder.decode([SourceQuestion].self, from: Data(contentsOf:
            fixtureRoot.appendingPathComponent("learning-video-ap-questions.json")))
        precondition(ap.topics.count == 58 && Set(scripts.map(\.topic)).isSubset(of: ap.topics.map(\.id)))
        for topic in ap.topics where !scripts.contains(where: { $0.topic == topic.id }) {
            let groups = LearningVideoPracticeQuestions.families(for: topic.id)
            if let linkedID = LearningVideoPracticeQuestions.questionIDs[topic.id] {
                allTopics.insert(topic.id)
                precondition(groups.count == 1 && groups[0].count == 1 && groups[0][0].id == linkedID, topic.id)
                precondition(groups[0][0].hasValidAnswer && resolvedIDs.insert(linkedID).inserted)
                singleTopics += 1
            } else {
                precondition(groups.isEmpty && LearningVideoPracticeQuestions.questionCount(for: topic.id) == 0, topic.id)
                unlinkedTopics += 1
            }
        }
        precondition(singleTopics == 27 && unlinkedTopics == 17)
        for q in scripts {
            allTopics.insert(q.topic)
            let groups = LearningVideoPracticeQuestions.families(for: q.topic)
            let draw = LearningVideoPracticeQuestions.draw(from: groups)
            precondition(LearningVideoPracticeQuestions.questionCount(for: q.topic) == 1 && draw.count == 1)
            let actual = draw[0]
            precondition(q.id.hasPrefix("ap.") && actual.id == q.id && actual.question == q.question, q.topic)
            precondition(actual.choices == q.choices && actual.correctAnswerIndex == q.correctAnswerIndex, q.topic)
            precondition(actual.isFourChoices && !actual.explanation.isEmpty && resolvedIDs.insert(q.id).inserted)
            var session = LearningVideoPracticePreviewSession(questions: draw)
            session.start()
            precondition(session.answer(-1) && session.completedRoundCorrectCount == 0)
            session.advance()
            session.retry()
            precondition(session.answer(q.correctAnswerIndex) && session.completedRoundCorrectCount == nil)
            session.advance()
            precondition(session.correctCount == 1 && session.phase == .result)
        }
        // ITストラテジスト(試作): 確認問題は台本と同じで、学習モード一覧の n 問目と一字一句同じ
        let stScripts = try decoder.decode([SourceQuestion].self, from: Data(contentsOf:
            fixtureRoot.appendingPathComponent("learning-video-st-questions.json")))
        let stLists: [String: [QuizQuestion]] = [
            "kikaku": StrategistKikakuBank().quizBeginnerList, "sekkei": StrategistSekkeiBank().quizBeginnerList,
            "kaihatu": StrategistKaihatuBank().quizBeginnerList, "unyouhoshu": StrategistUnyouHoshuBank().quizBeginnerList,
        ]
        precondition(stScripts.count == 4 && LearningVideoPracticeQuestions.strategistQuestions.count == 4)
        for q in stScripts {
            allTopics.insert(q.topic)
            precondition(q.exam == "st" && q.topic.hasPrefix("st_") && LearningVideoPracticeQuestions.questionIDs[q.topic] == q.id)
            let parts = q.id.split(separator: ".")
            guard parts.count == 3, parts[0] == "st", let list = stLists[String(parts[1])], let n = Int(parts[2]),
                  list.indices.contains(n - 1) else { preconditionFailure("Unknown strategist question: \(q.id)") }
            let source = list[n - 1]
            let groups = LearningVideoPracticeQuestions.families(for: q.topic)
            precondition(groups.count == 1 && groups[0].count == 1 && LearningVideoPracticeQuestions.questionCount(for: q.topic) == 1)
            let actual = groups[0][0]
            precondition(actual.id == q.id && actual.question == q.question && actual.choices == q.choices
                         && actual.correctAnswerIndex == q.correctAnswerIndex, "Question differs from video: \(q.topic)")
            precondition(source.question == actual.question && source.choices == actual.choices
                         && source.correctAnswerIndex == actual.correctAnswerIndex && source.explanation == actual.explanation,
                         "Question differs from learning mode: \(q.id)")
            precondition(actual.isFourChoices && resolvedIDs.insert(q.id).inserted)
        }
        precondition(VideoStudyQuestions.dungeon([], exam: .strategy).isEmpty)
        precondition(LearningVideoPracticeQuestions.supplement(topic: "st_sla", variant: "1.1") == nil)
        precondition(Set(LearningVideoPracticeQuestions.questionIDs.keys) == allTopics)
        precondition(LearningVideoPracticeQuestions.questionCount(for: "ap_unknown") == 0)
        precondition(VideoStudyQuestions.dungeon([], exam: .appliedInfo).isEmpty)
        VideoStudyQuestionsTests.verify()
        for invalid in ["", "unknown", "fe_internal", "mm1", "fe_dns", "internal/..", "ap_uml"] {
            precondition(LearningVideoPracticeQuestions.families(for: invalid).isEmpty)
        }
        let additions = try decoder.decode([SourceQuestion].self,
            from: Data(contentsOf: fixtureRoot.appendingPathComponent("learning-video-added-questions.json")))
        precondition(additions.count == 11)
        precondition(additions.filter { $0.exam == "it" }.count == 1)
        precondition(additions.filter { $0.exam == "fe" }.count == 10)
        for expected in additions {
            let actual = LearningVideoPracticeQuestions.families(for: expected.topic)[0][0]
            precondition(actual.id == expected.id && actual.question == expected.question)
            precondition(actual.choices == expected.choices && actual.correctAnswerIndex == expected.correctAnswerIndex,
                         "Question differs from video: \(expected.topic)")
            var session = LearningVideoPracticePreviewSession(questions: [actual])
            session.start()
            precondition(session.answer(actual.correctAnswerIndex))
            session.advance()
            precondition(session.phase == .result && session.correctCount == 1)
            session.start()
            precondition(session.answer((actual.correctAnswerIndex + 1) % 4))
            session.advance()
            precondition(session.correctCount == 0)
            session.retry()
            precondition(session.selected == nil && session.question.id == expected.id)
            precondition(session.answer(actual.correctAnswerIndex))
            session.advance()
            precondition(session.correctCount == 1)
        }
        // Independent calculations check the answers, including waiting vs response time.
        func answer(_ topic: String) -> String {
            let q = LearningVideoPracticeQuestions.families(for: topic)[0][0]
            return q.choices[q.correctAnswerIndex]
        }
        let waiting = (0.8 / (1 - 0.8) * 8).rounded()
        precondition(answer("fe_mm1") == "\(Int(waiting))分")
        var profits: [Int] = []
        for a in 0...4 {
            for b in 0...4 where a + b <= 4 && 2 * a + b <= 6 {
                profits.append(3 * a + 2 * b)
            }
        }
        precondition(answer("fe_lp") == "\(profits.max()!)万円")
        precondition(answer("fe_eoq") == "\(Int(sqrt(2.0 * 2000 * 4000 / 100)))個")
        precondition(answer("fe_radix") == String(Int("57", radix: 8)!, radix: 16).uppercased())
        let endC = 4 + 5, endE = 4 + 2
        precondition(answer("fe_critical") == "\(max(endC, max(3, endE) + 4))日")
        print("PASS: 40 exact AP script matches, 27 added single-question lessons, 17 lessons without practice, 115 pools of 30, 3450 unique IDs, 13800 five-question rounds, 11 original scripts, exam isolation, retry and calculations")
    }
}
