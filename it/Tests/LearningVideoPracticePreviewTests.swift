import Foundation

@main
struct LearningVideoPracticePreviewTests {
    static func main() {
        let questions = LearningVideoPracticePreviewSession.questions
        precondition(questions.count == 3)
        precondition(Set(questions.compactMap(\.id)).count == 3)
        precondition(questions.allSatisfy { $0.hasValidAnswer && $0.choices.count == 4 && !$0.explanation.isEmpty })

        var session = LearningVideoPracticePreviewSession()
        precondition(!session.answer(0))
        session.start()
        session.advance()
        precondition(session.position == 0)
        precondition(!session.answer(4))
        precondition(session.answer(0))
        precondition(!session.answer(1))
        session.reviewVideo()
        precondition(session.phase == .replay)
        session.returnFromVideo()
        precondition(session.phase == .question && session.selected == 0)
        session.advance()
        precondition(session.answer(1))
        session.advance()
        precondition(session.answer(0))
        session.advance()
        precondition(session.phase == .result && session.correctCount == 2)
        precondition(session.incorrectIndices == [2])
        session.retry()
        precondition(session.queue == [2] && session.originalIndex == 2 && session.selected == nil)
        precondition(session.answers[0] == 0 && session.answers[1] == 1)
        precondition(session.answer(2))
        session.advance()
        precondition(session.phase == .result && session.correctCount == 3)
        session.retry()
        precondition(session.phase == .result)

        session.start()
        for index in 0..<3 {
            precondition(session.answer(-1))
            session.reviewVideo()
            precondition(session.phase == .replay && session.isReviewingVideo)
            session.returnFromVideo()
            precondition(session.phase == .question && session.selected == -1 && session.position == index)
            session.advance()
        }
        precondition(session.phase == .result && session.correctCount == 0)
        precondition(session.incorrectIndices == [0, 1, 2])
        session.retry()
        precondition(session.queue.count == 3)
        for index in [0, 1, 2] { precondition(session.answer(index)); session.advance() }
        precondition(session.correctCount == 3)
        var single = LearningVideoPracticePreviewSession(questions: [questions[0]])
        single.start()
        precondition(single.queue.count == 1 && single.isLastQuestion)
        precondition(single.answer(0))
        single.advance()
        precondition(single.phase == .result && single.correctCount == 1)
        single.start()
        precondition(single.answer(-1))
        single.advance()
        single.retry()
        precondition(single.queue == [0] && single.selected == nil)
        print("PASS: DNS fixtures, duplicate/invalid answers, unanswered advance, video return, 2/3 result, wrong-only retry, 3/3 result, unknown answers, all-wrong retry")
    }
}
