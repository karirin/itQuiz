"""Render the production practice components on macOS without an account or simulator."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]


def declaration(file, marker):
    source = (root / file).read_text()
    start = source.index(marker)
    end = source.index("{", start) + 1
    depth = 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


# Only the iOS device idiom and haptic output need stand-ins.
support = r"""
import SwiftUI
func isIPad() -> Bool { false }
struct UINotificationFeedbackGenerator {
    enum Feedback { case success, error }
    func notificationOccurred(_ feedback: Feedback) {}
}
"""
support += declaration("QuizDesignSystem.swift", "extension Color {") + "\n"
support += declaration("Quiz/QuizView.swift", "struct ViewPositionKey3:") + "\n"
for name in ("QuizBattleLayoutMetrics", "PracticeBattleLayout", "PracticeReadingAllocation",
             "QuizQuestionHeightLayout"):
    support += declaration("Quiz/QuizBattleLayout.swift", "struct " + name) + "\n"

checks = r"""
@main struct PracticePanelTests {
    @MainActor static func main() {
        let choices = ["署名者の秘密鍵", "署名者の公開鍵", "受信者の秘密鍵", "通信ごとに生成する共通鍵"]
        func quiz(_ length: Int, _ answers: [String], correct: Int = 1) -> QuizQuestion {
            QuizQuestion(question: String(repeating: "問", count: length), choices: answers,
                         correctAnswerIndex: correct, explanation: "")
        }
        func option(_ length: Int) -> String { String(repeating: "文", count: length) }
        let all = [0, 1, 2, 3]
        assert(quiz(79, choices).practiceChoiceIndices == all)
        assert(quiz(80, choices).practiceChoiceIndices == [0, 1, 2])
        assert(quiz(1, [option(54), "B", "C", "D"]).practiceChoiceIndices == all)
        assert(quiz(1, [option(55), "B", "C", "D"]).practiceChoiceIndices == [1, 2, 3])
        assert(quiz(1, [option(34), option(35), option(35), option(35)]).practiceChoiceIndices == all)
        assert(quiz(1, [option(34), option(35), option(36), option(35)]).practiceChoiceIndices == [0, 1, 3])
        assert(quiz(80, choices, correct: 4).practiceChoiceIndices == all)
        assert(quiz(80, Array(choices.prefix(3))).practiceChoiceIndices == [0, 1, 2])
        assert(quiz(80, choices + ["追加"]).practiceChoiceIndices == all + [4])
        for correct in all {
            let original = quiz(1, Array(repeating: option(55), count: 4), correct: correct)
            let visible = original.practiceChoiceIndices
            assert(visible.count == 3 && visible.contains(correct) && visible == visible.sorted())
            assert(visible == original.practiceChoiceIndices && original.choices.count == 4)
            assert(original.recommendedTimeLimit == 60)
            for index in visible {
                let state = PracticeChoiceState(index: index, selected: index, correct: correct)
                assert(state == (index == correct ? .correct : .incorrect))
            }
        }
        assert(PracticeAnswers.usesGrid(choices, typeSize: .large))
        assert(!PracticeAnswers.usesGrid(choices, typeSize: .accessibility1))
        assert(!PracticeAnswers.usesGrid(choices + ["追加の選択肢"], typeSize: .large))
        assert(!PracticeAnswers.usesGrid(["A", "B", "C", "改行\nあり"], typeSize: .large))
        assert(!PracticeAnswers.usesGrid(["A", "B", "C", String(repeating: "長", count: 15)], typeSize: .large))
        let cardSize = CGSize(width: 160, height: 100)
        for kind in [PracticeCardMotion.Kind.deal, .hit, .miss] {
            func motion(_ phase: CGFloat) -> ProjectionTransform {
                PracticeCardMotion(kind: kind, phase: phase).effectValue(size: cardSize)
            }
            assert(motion(0).isIdentity && motion(1).isIdentity)
            assert(!motion(0.5).isIdentity, "Missing feedback")
        }
        for correct in choices.indices {
            for selected in [nil, 0, 1, 2, 3] as [Int?] {
                let states = choices.indices.map { PracticeChoiceState(index: $0, selected: selected, correct: correct) }
                if let selected {
                    assert(states[correct] == .correct)
                    assert(states.filter { $0 == .correct }.count == 1)
                    assert(states[selected] == (selected == correct ? .correct : .incorrect))
                    assert(states.filter { $0 == .incorrect }.count == (selected == correct ? 0 : 1))
                } else {
                    assert(states.allSatisfy { $0 == .pending })
                }
            }
        }
        for (width, height) in [(CGFloat(320), CGFloat(548)), (375, 647), (390, 763), (430, 839)] {
            let metrics = QuizBattleLayoutMetrics(availableHeight: height, isPad: false)
            for question in [quiz(10, choices), quiz(80, choices),
                             quiz(10, choices.map { String(repeating: $0, count: 6) })] {
                var unanswered: CGFloat?
                for selected in [nil] + question.practiceChoiceIndices.map(Optional.some) {
                    let panel = PracticeBattleLayout(metrics: metrics, groundedStageHeight: 240,
                                                     minimumStageHeight: 44, showsQuestionBar: true) {
                        Color.clear.frame(height: 46)
                        Color.clear
                        PracticeQuestionPanel(remainingSeconds: selected == nil ? 30 : 4,
                                              totalSeconds: 30, isCorrect: selected.map { $0 == 1 }) {
                            Color.clear.frame(width: 44, height: 44)
                        } content: {
                            QuizQuestionHeightLayout(maximumHeight: .infinity) {
                                Color.clear.frame(height: 180)
                                Color.white
                            }
                        }
                        Color.clear.frame(height: 44)
                        PracticeAnswers(question: question, selectedIndex: selected,
                                        compact: height < 700, onAnswer: { _ in })
                    }.frame(width: width).fixedSize(horizontal: false, vertical: true)
                    guard let size = ImageRenderer(content: panel).nsImage?.size else { fatalError("Missing panel") }
                    assert(size.width == width)
                    if question.choices == choices { assert(size.height == height, "Ordinary choices require scrolling") }
                    if let unanswered { assert(size.height == unanswered, "Feedback moved the choices") }
                    else { unanswered = size.height }
                }
            }
        }
        print("Practice panel passed: 3/4 choices, thresholds, grid/list, motion, original answer identity, stable feedback")
    }
}
"""

with tempfile.TemporaryDirectory() as folder:
    folder = Path(folder)
    probe = folder / "Probe.swift"
    probe.write_text(support + checks)
    runner = "/Users/apple/.codex/bin/codex-heavy-task"
    executable = folder / "practice-tests"
    subprocess.run([runner, "--", "xcrun", "swiftc", "-j", "2", str(probe),
                    str(root / "Quiz/QuizQuestion.swift"), str(root / "Quiz/PracticeQuestionPanel.swift"),
                    "-o", str(executable)], check=True)
    subprocess.run([runner, "--", str(executable)], check=True)
