"""Check the actual lesson matcher against all three real exam banks, without networking."""
from pathlib import Path
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
quiz = root / "Quiz"


def declaration(path, marker):
    text = path.read_text()
    start = text.index(marker)
    return text[start:text.index("\n}", start) + 2] + "\n"


source = "import Foundation\n"
source += declaration(root / "App/PentagonShape.swift", "enum QuizLevel:")
source += declaration(quiz / "ResultLessonReview.swift", "enum ResultLessonIndex {")
files = ["QuizQuestion", "ReviewQuestionContent", "LearningVideoCatalog",
         "LearningVideoPracticeQuestions", "VideoStudyQuestions"]
for bank in ("ITPassportQuestionBank", "FundamentalQuestionBank", "AppliedQuestionBank"):
    source += declaration(quiz / (bank + ".swift"), "enum " + bank)
    files.extend(bank + field for field in ("Basic", "Management", "Technology", "Strategy"))

source += r'''
@main struct Tests {
    static func main() async throws {
        func topics(_ questions: [QuizQuestion], _ level: String? = nil) async -> [String] {
            await ResultLessonIndex.matches(questions, sourceLevel: level).map(\.topicID)
        }
        let fixtures = URL(fileURLWithPath: CommandLine.arguments[1])
        var playable = Set<String>()
        for suffix in ["", "-fe", "-ap"] {
            let path = fixtures.appendingPathComponent("learning-videos\(suffix)-access-manifest.json")
            let catalog = try JSONDecoder().decode(LearningVideoCatalog.self, from: Data(contentsOf: path)).validated()
            for topic in catalog.topics where topic.items(shorts: true).contains(where: \.isFree) {
                playable.insert(topic.id)
            }
        }
        let levels: [QuizLevel] = [.itBasic, .itTechnology, .itManagement, .itStrategy,
                                   .infoBasic, .infoTechnology, .infoManagement, .infoStrategy]
        let integrated = levels.flatMap { VideoStudyQuestions.study([], level: $0) }
        let correct = await topics(integrated)
        precondition(correct.count == 100 && Set(correct).isSubset(of: playable))
        for var question in integrated {
            let expected = String(question.id!.split(separator: ".")[2])
            question.id = "scheduled_local_123"
            let restored = await topics([question, question])
            precondition(restored == [expected], "wrong restored topic: \(expected)")
        }
        let applied = AppliedQuestionBank.all.filter { q in
            q.id.map { LearningVideoPracticeQuestions.questionIDs.values.contains($0) } ?? false
        }
        let matches = await topics(applied, "appliedBasic")
        let linkedTopics = Set(LearningVideoPracticeQuestions.questionIDs.keys.filter { $0.hasPrefix("ap_") })
        precondition(linkedTopics.count == 44 && linkedTopics.isSubset(of: playable))
        precondition(matches.count == linkedTopics.count && Set(matches) == linkedTopics)
        for other in ["itBasic", "infoBasic"] {
            let wrongExam = await topics(applied, other)
            precondition(wrongExam.isEmpty)
        }
        let dns = ITPassportQuestionBank.all.first { $0.id == "it.65ca88d49ade526fca0bf094" }!
        let dhcp = ITPassportQuestionBank.all.first { $0.id == "it.fc2f75a99a7d579af042876a" }!
        let proxy = ITPassportQuestionBank.all.first { $0.id == "it.33b4f91f08cbc29429dd585c" }!
        let classified = await topics([dns, proxy, dhcp], "itTechnology")
        precondition(classified == ["dns", "dhcp_nat"], "DNS distractors must not trigger DNS videos")
        for unsupported in ["infoTechnology", "appliedBasic", "unknown"] {
            let result = await topics([dns], unsupported)
            precondition(result.isEmpty)
        }
        var edited = dns
        edited.correctAnswerIndex = (edited.correctAnswerIndex + 1) % edited.choices.count
        let invalid = await topics([edited], "itTechnology")
        precondition(invalid.isEmpty, "Never trust a stale ID alone")
        print("PASS: \(matches.count) AP questions, 100 lesson variants, restored reviews, distractors, wrong exam, changed answers")
    }
}
'''
with tempfile.TemporaryDirectory(prefix="it-lesson-review-") as tmp:
    folder = Path(tmp)
    support, runner = folder / "Review.swift", folder / "run"
    support.write_text(source)
    shutil.copy2(quiz / "LearningVideoPracticeBank.json", folder)
    subprocess.run(["swiftc", "-j", "2", "-swift-version", "5", "-parse-as-library", str(support),
                    *[str(quiz / (f + ".swift")) for f in files], "-o", str(runner)], check=True)
    subprocess.run([str(runner), str(root / "Tests/Fixtures")], check=True)
