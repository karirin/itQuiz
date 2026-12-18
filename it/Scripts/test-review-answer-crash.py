#!/usr/bin/env python3
"""Run the shipped answer handlers against the SDK's real path validator.

UI/audio/persistence/network side effects are spies. No simulator, account, or
database is used. Objective-C exceptions are caught only by this probe so the
matrix can continue. Production does not catch these exceptions.
"""
from pathlib import Path
import json
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SDK = next((Path.home() / "Library/Developer/Xcode/DerivedData").glob(
    "it-*/SourcePackages/checkouts/firebase-ios-sdk"))


def method(source, signature):
    start = source.index(signature)
    opening = source.index("{", start)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


validation = (SDK / "FirebaseDatabase/Sources/Utilities/FValidation.m").read_text()
objc = '''#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
NSString *const kInvalidPathCharacters = @"[].#$";
@interface FValidation : NSObject
+ (BOOL)isValidPathString:(NSString *)pathString;
+ (void)validateFrom:(NSString *)fn validPathString:(NSString *)pathString;
@end
@implementation FValidation
'''
objc += method(validation, "+ (BOOL)isValidPathString:") + "\n"
objc += method(validation, "+ (void)validateFrom:(NSString *)fn validPathString:")
objc += '''
@end
int validateFirebasePath(const char *value) {
    @try {
        [FValidation validateFrom:@"child:" validPathString:@(value)];
        return 0;
    } @catch (NSException *exception) {
        return [exception.name isEqualToString:@"InvalidPathValidation"] ? 1 : 2;
    }
}
'''

quiz = (ROOT / "Quiz/QuizView.swift").read_text()
local = (ROOT / "Quiz/QuizList/QuizIncorrectAnswerListView.swift").read_text()
levels = local[local.index("enum LocalReviewCategory"):local.index("struct LocalIncorrectAnswerSaveResult")]
swift = r'''
import Foundation
@_silgen_name("validateFirebasePath") func validateFirebasePath(_ value: UnsafePointer<CChar>) -> Int32
'''
level_source=(ROOT/'App/PentagonShape.swift').read_text()
level_start=level_source.index('enum QuizLevel:')
level_end=level_source.index('\n}',level_start)+2
swift+=level_source[level_start:level_end]+r'''

enum Spy {
    static var rejected: [String] = []
    static var operations: [String] = []
    static func reset() { rejected = []; operations = [] }
}

enum DataEventType { case value }
final class MutableData { var value: Any?; init(_ value: Any?) { self.value = value } }
struct TransactionResult {
    let committed: Bool
    static func abort() -> Self { Self(committed: false) }
    static func success(withValue: MutableData) -> Self { Self(committed: true) }
}
final class Database {
    static let instance = Database()
    var records: [String: Any] = [:]
    var failRead = false, failWrite = false
    var uncached: Set<String> = []
    var beforeRead: (() -> Void)?
    var beforeTransaction: ((String) -> Void)?
    static func database() -> Database { instance }
    func reference() -> DatabaseReference { DatabaseReference(path: "") }
    func reset() {
        records = [:]; failRead = false; failWrite = false
        uncached = []; beforeRead = nil; beforeTransaction = nil
    }
}
final class DatabaseReference {
    let path: String
    init(path: String) { self.path = path }
    func child(_ key: String) -> DatabaseReference {
        if key.withCString({ validateFirebasePath($0) }) != 0 { Spy.rejected.append(key) }
        return DatabaseReference(path: path.isEmpty ? key : path + "/" + key)
    }
    func observeSingleEvent(of: DataEventType, with block: (DataSnapshot) -> Void, withCancel: (Error) -> Void) {
        Spy.operations.append("read:" + path)
        if Database.instance.failRead { withCancel(NSError(domain: "read", code: 1)); return }
        let prefix = path + "/"
        let children = Database.instance.records.keys.filter { $0.hasPrefix(prefix) && !$0.dropFirst(prefix.count).contains("/") }
            .sorted().map { DataSnapshot(ref: DatabaseReference(path: $0), value: Database.instance.records[$0]) }
        Database.instance.beforeRead?()
        block(DataSnapshot(ref: self, value: Database.instance.records[path], children: children))
    }
    func runTransactionBlock(_ block: (MutableData) -> TransactionResult,
                            andCompletionBlock completion: ((Error?, Bool, DataSnapshot?) -> Void)?, withLocalEvents: Bool) {
        if Database.instance.failWrite { completion?(NSError(domain: "write", code: 1), false, nil); return }
        Database.instance.beforeTransaction?(path)
        if Database.instance.uncached.remove(path) != nil {
            precondition(block(MutableData(nil)).committed, "Uncached first callback must retry")
        }
        let data = MutableData(Database.instance.records[path])
        let result = block(data)
        if result.committed {
            Database.instance.records[path] = data.value
            Spy.operations.append("write:" + path)
        }
        completion?(nil, result.committed, DataSnapshot(ref: self, value: data.value))
    }
}
final class DataSnapshot {
    let ref: DatabaseReference
    let value: Any?
    let children: [Any]
    var key: String { ref.path.components(separatedBy: "/").last! }
    init(ref: DatabaseReference, value: Any?, children: [Any] = []) {
        self.ref = ref; self.value = value; self.children = children
    }
}
struct Color { static let gray = Color(); static let black = Color(); func opacity(_ n: Double) -> Color { self } }
struct QuizResult { var question: String; var userAnswer: String; var correctAnswer: String; var explanation: String; var isCorrect: Bool; var grantsOtomoExperience = true }
struct QuizAttackImpact {
    static let delay = 0.1
    var hitDelay = 0.1
    init(damage: Int?, isBoosted: Bool, sequence: Int, comboCount: Int) {}
    func playHaptic() {}
}
enum QuizComboPresentation { static func strength(for n: Int) -> Int { n } }
enum QuizFinisherChoreography { static func windUp(strength: Int) -> Double { 0 } }
enum QuizMonsterLungeTiming { static let impactDelay = 0.1 }
enum ReviewUnansweredReason: String { case unknown = "わからない", timedOut = "時間切れ" }
final class Audio {
    func playCorrectSound() {}; func playAttackSound() {}; func playDownSound() {}
    func playUnCorrectSound() {}; func playMonsterAttackSound() {}
}
final class Auth {
    var currentUserId: String? = "probe-user"
    func recordAnswer(isCorrect: Bool) {}
    func recordLearningAnswer(isCorrect: Bool, quizLevel: QuizLevel, isReview: Bool) {}
}
final class Connectivity { var isConnected = true }
final class AppState { var isSubscribed = true }
final class Tour { enum Step { case question }; var step = Step.question }
final class GuildManager { static let shared = GuildManager(); func attackRaidBossIfPossible(damage: Int) {} }
final class WeaknessCourseStore {
    static let shared = WeaknessCourseStore()
    func recordMistake(question: QuizQuestion, selectedIndex: Int?, userID: String) {}
}
enum LocalIncorrectAnswerStore {
    static func remove(userId: String, category: LocalReviewCategory, matching: QuizQuestion) {}
    static func save(_ answer: IncorrectAnswer, quizLevel: QuizLevel) -> Bool { true }
}
enum ReviewAnalytics { static func logMistakeSave(result: Bool, quizLevel: QuizLevel) {} }
enum ReviewScheduleService {
    static func recordCorrectReview(userId: String, questionId: String) {
        _ = Database.database().reference().child("IncorrectAnswers").child(userId).child(questionId)
        Spy.operations.append("correct:" + questionId)
    }
    static func recordIncorrectReview(userId: String, questionId: String) {
        _ = Database.database().reference().child("IncorrectAnswers").child(userId).child(questionId)
        Spy.operations.append("incorrect:" + questionId)
    }
}
'''
swift += (ROOT / "Quiz/LegacyIncorrectAnswerService.swift").read_text().replace("import FirebaseDatabase", "")
swift += levels
swift += quiz[quiz.index("struct IncorrectAnswer {"):quiz.index("\nstruct ViewPositionKey0")]
swift += '''
final class Probe {
    var activeQuizzes: [QuizQuestion]
    var quizLevel: QuizLevel
    var currentQuizIndex = 0
    var answerID: UUID?
    var showIncorrectBackground = false
    var isPresenting = true
    var currentQuiz: QuizQuestion { activeQuizzes[currentQuizIndex] }
    var isQuizReady = true, showCompletionMessage = false, isLearningTour = false
    var hasAnswered = false, showExplanationModal = false, isInfiniteMode = false
    var isDailyLearning = false, isUntimedLearningSession = false
    var reviewUnansweredReason: ReviewUnansweredReason?
    var selectedAnswerIndex: Int?
    var monsterLungeID: UUID?
    var timer: Timer?
    var onAnswered: ((QuizQuestion) -> Void)?
    var authManager = Auth(), audioManager = Audio(), connectivity = Connectivity(), appState = AppState()
    var reviewSessionUserID: String? { authManager.currentUserId }
    var learningTour = Tour()
    var comboCount = 0, correctAnswerCount = 0, answerCount = 0, monsterHP = 3000, userAttack = 30, playerHP = 1000, monsterType = 0, monsterAttack = 30
    var attackImpact: QuizAttackImpact?
    var showMonsterDownImage = false, showAttackImage = false
    var appliesOtomoSkills: Bool { false }
    var otomoBattle: OtomoBattle?
    var otomoSkillActivation: OtomoSkillActivation?
    var otomoTurn: OtomoBattleTurn {
        .init(hp: playerHP, maxHP: 1000, attack: userAttack, enemyHP: monsterHP, enemyMaxHP: 3000, enemyID: monsterType)
    }
    var quizResults: [QuizResult] = []
    var isReviewQuiz: Bool { quizLevel == .incorrectAnswer || quizLevel.isLocalIncorrectReview }
    init(_ question: QuizQuestion, _ level: QuizLevel, online: Bool) {
        activeQuizzes = [question]; quizLevel = level; connectivity.isConnected = online
    }
    var canInteractWithQuestion: Bool { !hasAnswered && !showExplanationModal && !showCompletionMessage && reviewUnansweredReason == nil && currentQuiz.hasValidAnswer }
    func recordWeekAnswer(correct: Bool) {}
    func claimReviewAnswer() -> Bool { true }
    func recordLocalReview(correct: Bool) {}
    func comboAdjustedDamage() -> Int { 30 }
    func registerSuccessfulCombo() {}
    func moveToNextQuiz() {}
    func applyMonsterDamage() { playerHP -= monsterAttack }
    func resetCombo(withTitle: String, subtitle: String, colors: [Color]) {}
    func applyTimeoutComboPenalty() {}
    func saveIncorrectAnswerIfNeeded(_ answer: IncorrectAnswer) {}
'''
for signature in ["    func answerSelectionAction(", "    private func isCurrentAnswer(", "    private func canSelectAnswer(", "    private func recordUnansweredReview(",
                  "    private func recordReviewFailureIfNeeded(",
                  "    private func removeCorrectAnswer(at"]:
    # The probe is a reference type; make the original value-type closure's
    # implicit captures explicit without changing the handler's branches.
    body = method(quiz, signature).replace("private func", "func")
    body = re.sub(r"(DispatchQueue.main.asyncAfter\(deadline: [^\n]+\) \{)",
                  r"\1 [self] in", body).replace("isCurrentUser: { authManager", "isCurrentUser: { [self] in authManager")
    swift += body + "\n"

swift += '''}
enum ITPassportQuestionBank {}
enum FundamentalQuestionBank {}
enum AppliedQuestionBank {}
'''
swift += r'''
@main struct Checks {
    static func payload(_ question: QuizQuestion) -> [String: Any] {
        ["quizQuestion": question.question, "choices": question.choices,
         "correctAnswerIndex": question.correctAnswerIndex, "explanation": question.explanation]
    }
    static func seed(_ question: QuizQuestion, path: String = "IncorrectITAnswers") {
        Database.instance.reset()
        Database.instance.records[path + "/probe-user/-actual"] = payload(question)
        Database.instance.records[path + "/probe-user/-duplicate"] = payload(question)
        var other = question; other.choices = ["unrelated A", "unrelated B"]; other.correctAnswerIndex = 0
        Database.instance.records[path + "/probe-user/-other"] = payload(other)
    }
    static func main() {
        let banks: [(String, QuizLevel, [QuizQuestion])] = [
            ("it", .incorrectITAnswer, ITPassportQuestionBank.basic + ITPassportQuestionBank.technology + ITPassportQuestionBank.strategy + ITPassportQuestionBank.management),
            ("info", .incorrectInfoAnswer, FundamentalQuestionBank.basic + FundamentalQuestionBank.technology + FundamentalQuestionBank.strategy + FundamentalQuestionBank.management),
            ("applied", .incorrectAppliedAnswer, AppliedQuestionBank.basic + AppliedQuestionBank.technology + AppliedQuestionBank.strategy + AppliedQuestionBank.management)
        ]
        var rows: [[String: Any]] = []
        for (exam, level, bank) in banks {
            var invalid = 0
            for question in bank {
                precondition(question.choices.indices.contains(question.correctAnswerIndex))
                Spy.reset()
                let path = exam == "it" ? "IncorrectITAnswers" : exam == "info" ? "IncorrectInfoAnswers" : "IncorrectAppliedAnswers"
                seed(question, path: path)
                let probe = Probe(question, level, online: true)
                probe.answerSelectionAction(index: question.correctAnswerIndex)
                if !Spy.rejected.isEmpty { invalid += 1 }
                precondition(Database.instance.records[path + "/probe-user/-actual"] == nil)
                precondition(Database.instance.records[path + "/probe-user/-duplicate"] == nil)
                precondition(Database.instance.records[path + "/probe-user/-other"] != nil)
                precondition(probe.quizResults.count == 1 && probe.quizResults[0].isCorrect)
            }
            rows.append(["case": "result_retry_" + exam, "questions": bank.count,
                         "invalidPathExceptions": invalid])
        }
        for exam in AdditionalExam.allCases {
            let questions = exam.categories.flatMap(\.questions)
            for question in questions {
                for online in [false, true] {
                    for correct in [false, true] {
                        Spy.reset()
                        let probe = Probe(question, exam.reviewLevel, online: online)
                        let index = correct ? question.correctAnswerIndex : (question.correctAnswerIndex + 1) % 4
                        probe.answerSelectionAction(index: index)
                        precondition(Spy.rejected.isEmpty && probe.quizResults.count == 1)
                        precondition(probe.quizResults[0].isCorrect == correct)
                    }
                }
            }
            rows.append(["case": "new_exam_review_" + exam.rawValue, "questions": questions.count,
                         "answerScenarios": questions.count * 4, "invalidPathExceptions": 0])
        }
        let valid = QuizQuestion(id: "-remote123", question: "probe", choices: ["A", "B", "C", "D"], correctAnswerIndex: 0, explanation: "probe")
        if CommandLine.arguments.contains("--invalid-answer-index") {
            var corrupt = valid; corrupt.correctAnswerIndex = 4
            let probe = Probe(corrupt, .incorrectITAnswer, online: false)
            Spy.reset(); probe.answerSelectionAction(index: 0)
            precondition(probe.quizResults.isEmpty && Spy.operations.isEmpty)
            return
        }
        for (name, id, level) in [
            ("result_retry_bank", "it.81badc8090217681c8fe2458", QuizLevel.incorrectITAnswer),
            ("qualification_local", "local_123", .incorrectITAnswer),
            ("qualification_remote", "-remote123", .incorrectITAnswer),
            ("scheduled_local", "scheduled_local_123", .incorrectAnswer),
            ("scheduled_remote", "-remote123", .incorrectAnswer),
            ("learning_analysis_remote", "-remote123", .incorrectInfoAnswer),
            ("embedded_remote", "-remote123", .incorrectESAnswer),
            ("strategist_remote", "-remote123", .incorrectITStrategyAnswer)
        ] {
            for online in [false, true] {
                for outcome in ["correct", "incorrect", "unknown", "timeout"] {
                    var question = valid; question.id = id
                    let probe = Probe(question, level, online: online)
                    Spy.reset()
                    seed(question)
                    switch outcome {
                    case "correct": probe.answerSelectionAction(index: 0)
                    case "incorrect": probe.answerSelectionAction(index: 1)
                    case "unknown": probe.recordUnansweredReview(.unknown)
                    default: probe.recordUnansweredReview(.timedOut)
                    }
                    rows.append(["case": name, "online": online, "outcome": outcome,
                        "invalidPathExceptions": Spy.rejected.count, "operations": Spy.operations])
                }
            }
        }
        for (name, index, answered, explanation, completion) in [
            ("invalid_selected_index", 4, false, false, false),
            ("duplicate_answer", 0, true, false, false),
            ("answer_during_explanation", 0, false, true, false),
            ("answer_after_completion", 0, false, false, true)
        ] {
            let probe = Probe(valid, .incorrectITAnswer, online: true)
            probe.hasAnswered = answered; probe.showExplanationModal = explanation
            probe.showCompletionMessage = completion
            Spy.reset(); probe.answerSelectionAction(index: index)
            precondition(probe.quizResults.isEmpty && Spy.operations.isEmpty)
            rows.append(["case": name, "invalidPathExceptions": Spy.rejected.count, "blocked": true])
        }
        let serviceChecks = LegacyIncorrectAnswerServiceTests.run()
        rows.append(["case": "legacy_storage_safety", "checks": serviceChecks, "invalidPathExceptions": 0])
        let data = try! JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }
}
'''

with tempfile.TemporaryDirectory(prefix="review-crash-probe-") as tmp:
    tmp = Path(tmp)
    (tmp / "Validation.m").write_text(objc)
    (tmp / "Probe.swift").write_text(swift)
    subprocess.run(["xcrun", "clang", "-fobjc-arc", "-fblocks", "-c", str(tmp / "Validation.m"),
                    "-o", str(tmp / "Validation.o")], check=True)
    banks = [ROOT / "Quiz" / f"{exam}QuestionBank{section}.swift"
             for exam in ["ITPassport", "Fundamental", "Applied"]
             for section in ["Basic", "Technology", "Strategy", "Management"]]
    subprocess.run(["xcrun", "swiftc", str(ROOT / "Quiz/QuizQuestion.swift"),
                    str(ROOT / "Quiz/OtomoSkill.swift"), str(ROOT / "Quiz/OtomoBattle.swift"),
                    str(ROOT / "Quiz/ReviewQuestionContent.swift"), str(ROOT / "Quiz/ReviewQuestionContentPayload.swift"),
                    *map(str, banks),
                    str(ROOT / "Quiz/AdditionalExamCatalog.swift"),
                    *[str(ROOT / f"Quiz/AdditionalExamQuestionBank{exam}{suffix}.swift") for exam in ["SG", "SC", "NW", "DB"] for suffix in ["", "Expansion"]], str(ROOT / "Tests/LegacyIncorrectAnswerServiceTests.swift"), str(tmp / "Probe.swift"), str(tmp / "Validation.o"),
                    "-Xlinker", "-framework", "-Xlinker", "Foundation", "-o", str(tmp / "probe")], check=True)
    result = subprocess.run([str(tmp / "probe")], capture_output=True, text=True, check=True)
    rows = json.loads(result.stdout)
    assert all(row["invalidPathExceptions"] == 0 for row in rows)
    (ROOT / "Investigations/2026-10-27-review-answer-fix/matrix.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n")
    for row in rows:
        if row["invalidPathExceptions"]:
            print(json.dumps(row, ensure_ascii=False))
    print(f"Validated {len(rows)} matrix rows; production bank question count: {sum(r.get('questions', 0) for r in rows)}")
    # A separate process isolates the actual out-of-bounds trap in the handler.
    corrupt = subprocess.run([str(tmp / "probe"), "--invalid-answer-index"], capture_output=True, text=True)
    (ROOT / "Investigations/2026-10-27-review-answer-fix/invalid-answer-index.log").write_text(corrupt.stderr)
    assert corrupt.returncode == 0 and "Index out of range" not in corrupt.stderr
    print("Malformed locally saved correctAnswerIndex=4 safely rejected")
