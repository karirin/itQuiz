#!/usr/bin/env python3
"""Exercise production quiz lifecycle callbacks without Firebase or live ads."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "Quiz/QuizView.swift").read_text()
RESULT_SOURCE = (ROOT / "Quiz/QuizResultView.swift").read_text()


def block(marker, source=SOURCE):
    opening = source.index("{", source.index(marker))
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[opening + 1:end - 1]


appearance = block(".onAppear {\n                isQuizVisible = true")
gate = appearance[:appearance.index("hasInitializedQuiz = true")]
gate += "hasInitializedQuiz = true"

probe = r'''
import Foundation
struct Deadline {
    static func now() -> Deadline { Deadline() }
    static func +(lhs: Deadline, rhs: Double) -> Deadline { lhs }
}
final class DispatchQueue {
    enum QoS { case background }
    static let main = DispatchQueue()
    static func global(qos: QoS) -> DispatchQueue { main }
    var pending: [() -> Void] = []
    func async(execute: () -> Void) { execute() }
    func asyncAfter(deadline: Deadline, execute: @escaping () -> Void) { pending.append(execute) }
    func flush() { let callbacks = pending; pending = []; callbacks.forEach { $0() } }
}
final class Timer {
    static var created = 0
    var valid = true
    var callback: ((Timer) -> Void)?
    static func scheduledTimer(withTimeInterval: Double, repeats: Bool,
                               block: @escaping (Timer) -> Void) -> Timer {
        created += 1
        let timer = Timer(); timer.callback = block; return timer
    }
    func invalidate() { valid = false }
}
typealias Question = QuizQuestion
extension QuizQuestion {
    init(question: String) {
        self.init(question: question, choices: ["A", "B"], correctAnswerIndex: 0, explanation: "")
    }
}
enum QuizLevel { case itBasic }
enum ScenePhase { case active, background }
final class Audio {
    func playAttackSound() {}
    func playDownSound() {}
}
func generateHapticFeedback() {}
final class AuthManager {
    var currentUserId: String? = "player"
    var level = 1
    var userFlag = 0
    var cachedOwnedAvatars: [Avatar]?
    var profileReads = 0
    var autoResolveProfile = true
    typealias ProfileCompletion = (String?, [[String: Any]]?, Int?, Int?, Int?, Int?) -> Void
    var profileCompletions: [ProfileCompletion] = []
    func fetchUserInfo(completion: @escaping ProfileCompletion) {
        profileReads += 1
        if autoResolveProfile { completion("Player", [["name": "ネッキー", "attack": 20, "health": 40]], 100, 100, 20, 0) }
        else { profileCompletions.append(completion) }
    }
    func fetchUserRewardFlag() {}
    func fetchUserFlag() {}
    func updateTutorialNum(userId: String, tutorialNum: Int, completion: (Bool) -> Void) { completion(true) }
    var awards: [OtomoExperienceAward] = []
    func enqueueQuizReward(sessionID: String, userID: String, experience: Int, coins: Int, otomoAward: OtomoExperienceAward? = nil) -> Bool {
        self.experience += experience; money += coins
        if let otomoAward { awards.append(otomoAward) }
        return true
    }
    var rewardFlag = 1
    var experience = 0
    var money = 0
    func addExperience(points: Int, onSuccess: () -> Void, onFailure: (Error) -> Void) { experience += points }
    func addMoney(amount: Int) { money += amount }
}
final class Connectivity { var isConnected = true }
final class InterstitialOpportunityCoordinator {
    static let shared = InterstitialOpportunityCoordinator()
    func logLearningSetStart(surface: String, quizLevel: QuizLevel, learningContext: Int?) {}
}
final class LearningTour { enum Step { case question, explanation }; var step = Step.question; func advance(from: Step) {} }
final class Probe {
    var hasInitializedQuiz = false
    var isQuizReady = false
    var isQuizVisible = false
    var isPresenting = true
    var showCompletionMessage = false
    var navigateToQuizResultView = false
    var reviewSessionUserID: String?
    var hasHandledCompletion = false
    var hasAnswered = false
    var showExplanationModal = false
    var showHomeModal = false
    var showsBookmarkPremium = false
    var showsPracticeHelp = false
    var showAlert = false
    var scenePhase = ScenePhase.active
    var showTutorial = false
    var reviewAccessMessage: String?
    var showSubFlag = false
    var showModal = false
    var tutorialNum = 0
    var isUntimedLearningSession = false
    var isInitialDiagnostic = false
    var isLearningTour = false
    var isReviewQuiz = false
    var isDailyLearning = false
    var isInfiniteMode = false
    var userFlag = 0
    var monsterType = 0
    var monsterHP = 0
    var monsterUnderHP = 80
    var monsterAttack = 10
    var userAttack = 40
    var userHp = 100
    var userName = ""
    var userMoney = 0
    var avator: [[String: Any]] = []
    var monsterDifficulty: MonsterDifficulty?
    var monsterLevel: Int?
    var playerHP = 0
    var userMaxHp = 140
    var playerExperience = 20
    var playerMoney = 10
    var currentQuizIndex = 0
    var answerID: UUID?
    var onAnswered: ((QuizQuestion) -> Void)?
    var selectedAnswerIndex: Int?
    var reviewUnansweredReason: Int?
    var timer: Timer?
    var remainingSeconds = 30
    var isQuestionDetailPresented = false
    var quizResults: [QuizResult] = []
    var otomoNameAtStart: String?
    var otomoBattle: OtomoBattle?
    var otomoSkillActivation: OtomoSkillActivation?
    var earnedOtomoAward: OtomoExperienceAward?
    var quizzes = [Question(question: "one"), Question(question: "two")]
    var replacementQuizzes: [Question]?
    var activeQuizzes: [Question] { replacementQuizzes ?? quizzes }
    var currentQuiz: Question { activeQuizzes[min(currentQuizIndex, activeQuizzes.count - 1)] }
    var answerCount = 0
    var correctAnswerCount = 0
    var hasPersistedQuizStats = false
    var quizSessionID = UUID().uuidString
    var showMonsterDownImage = false
    var showAttackImage = false
    var monsterLungeID: UUID?
    var attackImpact: Int?
    var showIncorrectBackground = false
    var comboCount = 0
    var startTime = Date()
    var endTime: Date?
    var elapsedTime: TimeInterval?
    var sessionDuration: TimeInterval = 0
    var initializations = 0
    var persisted = 0
    let authManager = AuthManager()
    let audioManager = Audio()
    let connectivity = Connectivity()
    let learningTour = LearningTour()
    let quizLevel = QuizLevel.itBasic
    var learningContext: Int?
    func configureMonster(for type: Int) {
        let hp = type == 1 ? 80 : 120
        if let difficulty = monsterDifficulty {
            let stats = difficulty.stats(hp: hp, attack: 10, experience: 20, coins: 10)
            monsterHP = stats.hp; monsterUnderHP = stats.hp; monsterLevel = stats.level
        } else { monsterHP = hp }
    }
    func persistQuizStatsIfPossible() {
        guard !hasPersistedQuizStats else { return }
        hasPersistedQuizStats = true
        persisted += 1
    }
    func recordUnansweredReview(_ reason: Reason) {}
    enum Reason { case timedOut }
    func applyTimeoutComboPenalty() {}
    func appear() {
'''
probe += gate
probe += r'''
        initializations += 1
        reviewSessionUserID = authManager.currentUserId
        monsterType = 1; configureMonster(for: 1)
        playerHP = userMaxHp; startTime = Date()
    }
    func resolveUserInfo() { isQuizReady = true; startTimer() }
'''
for name, type_name in [("appliesOtomoSkills", "Bool"), ("canUseOtomoAttack", "Bool"), ("otomoTurn", "OtomoBattleTurn"),
                        ("showsPracticeTutorial", "Bool"), ("isBattleFeedbackEnabled", "Bool"),
                        ("canInteractWithQuestion", "Bool"), ("canRunQuestionTimer", "Bool")]:
    probe += f"var {name}: {type_name} {{\n{block('private var ' + name + ':')}\n}}\n"
for function in ["pauseTimer", "resumeTimer", "startTimer", "presentBookmarkPremium", "hideExplanation", "continueAfterExplanation",
                 "moveToNextQuiz", "startNewQuestionSet", "resetOtomoBattle", "activateOtomoAttack",
                 "prepareQuizPlayer", "prepareLocalQuizPlayer"]:
    probe += f"func {function}() {{\n{block('func ' + function + '()')}\n}}\n"
probe += "func applyMonsterDamage(timedOut: Bool) {\n" + block("private func applyMonsterDamage(") + "\n}\n"
probe += "func complete(_ newValue: Bool) {\n"
probe += block(".onChange(of: showCompletionMessage)").replace(" newValue in", "", 1)
probe += "\n}\n}\n"
probe += (ROOT / "Quiz/QuizQuestion.swift").read_text()
probe += (ROOT / "Quiz/OtomoProgress.swift").read_text()
probe += "\nstruct Avatar {\n" + block("struct Avatar:", (ROOT / "Managers/AuthManager.swift").read_text()) + "\n}\n"
probe += (ROOT / "Quiz/OtomoSkill.swift").read_text()
probe += (ROOT / "Quiz/OtomoBattle.swift").read_text()
probe += "\nstruct QuizResult {\n" + block("struct QuizResult {", RESULT_SOURCE) + "\n}\n"
result_appearance = block(".onAppear {\n            presentPendingLevelUp()", RESULT_SOURCE)
probe += r'''
final class ResultProbe {
    let isInitialDiagnostic = false
    var isPresenting = true
    var isHandlingResultExit = false
    var hasShownExperienceModal = false
    var showModal = false
    func appear() {
'''
probe += result_appearance[result_appearance.index("if isInitialDiagnostic {"):]
probe += "\n}\n}\n"
probe += r'''
// Enter twice while the asynchronous user fetch is still pending.
let p = Probe()
p.appear(); p.appear()
assert(p.initializations == 1 && Timer.created == 0)
p.resolveUserInfo()
p.monsterType = 2; p.monsterHP = 52; p.playerHP = 90
p.currentQuizIndex = 1; p.remainingSeconds = 7
let startedAt = p.startTime
p.isQuizVisible = false; p.timer?.invalidate(); p.appear()
assert(p.initializations == 1 && p.monsterType == 2 && p.monsterHP == 52)
assert(p.playerHP == 90 && p.currentQuizIndex == 1 && p.remainingSeconds == 7)
assert(p.startTime == startedAt && p.timer?.valid == true)
for kind in 0..<4 {
    if kind == 0 { p.hasAnswered = true }
    if kind == 1 { p.showExplanationModal = true }
    if kind == 2 { p.showHomeModal = true }
    if kind == 3 { p.showSubFlag = true }
    let before = Timer.created; p.appear()
    assert(Timer.created == before)
    p.hasAnswered = false; p.showExplanationModal = false
    p.showHomeModal = false; p.showSubFlag = false
}
// Win, show the ad, click out of the app, and reappear repeatedly.
p.otomoNameAtStart = "ネッキー"
p.quizResults = [
    QuizResult(question: "one", userAnswer: "A", correctAnswer: "A", explanation: "", isCorrect: true),
    QuizResult(question: "two", userAnswer: "B", correctAnswer: "A", explanation: "", isCorrect: false),
    QuizResult(question: "three", userAnswer: "時間切れ", correctAnswer: "A", explanation: "", isCorrect: false,
               grantsOtomoExperience: false)
]
p.monsterHP = 0; p.showCompletionMessage = true; p.complete(true)
DispatchQueue.main.flush()
let earnedExperience = p.authManager.experience
let earnedMoney = p.authManager.money
let timers = Timer.created
for _ in 0..<3 {
    p.isQuizVisible = false; p.appear()
    p.startTimer(); p.resumeTimer(); p.moveToNextQuiz(); p.complete(true)
    assert(p.navigateToQuizResultView && p.showCompletionMessage)
    assert(p.monsterHP == 0 && p.monsterType == 2 && p.playerHP == 90)
    assert(p.remainingSeconds == 7 && Timer.created == timers)
}
assert(p.persisted == 1 && p.authManager.experience == earnedExperience)
assert(p.authManager.money == earnedMoney)
assert(p.authManager.awards.map(\.experience) == [15] && p.earnedOtomoAward?.name == "ネッキー")
// Only the explicit result action starts another set.
p.isQuizVisible = false
p.startNewQuestionSet(); p.complete(false)
assert(!p.showCompletionMessage && !p.navigateToQuizResultView)
assert(!p.hasHandledCompletion && p.currentQuizIndex == 0)
assert(p.earnedOtomoAward == nil)
assert(p.monsterType == 1 && p.monsterHP == 120 && p.playerHP == 140)
assert(p.remainingSeconds == 30)
p.appear()
assert(p.initializations == 1 && p.remainingSeconds == 30 && p.timer?.valid == true)
DispatchQueue.main.flush()
assert(!p.navigateToQuizResultView)
p.monsterHP = 0; p.showCompletionMessage = true; p.complete(true)
assert(p.persisted == 2 && p.authManager.experience == earnedExperience * 2)
DispatchQueue.main.flush()
assert(p.navigateToQuizResultView)
let restarted = Probe(); restarted.appear(); restarted.resolveUserInfo()
restarted.showCompletionMessage = true; restarted.complete(true)
restarted.startNewQuestionSet()
DispatchQueue.main.flush()
assert(!restarted.navigateToQuizResultView, "old delayed completion cannot reopen the result")
// A late stats fetch cannot start a hidden or completed timer.
let hidden = Probe(); hidden.appear(); hidden.isQuizVisible = false
let beforeHidden = Timer.created
hidden.resolveUserInfo(); hidden.resumeTimer()
assert(Timer.created == beforeHidden)
hidden.appear()
assert(Timer.created == beforeHidden + 1 && hidden.initializations == 1)
let bookmark = Probe(); bookmark.appear(); bookmark.resolveUserInfo()
bookmark.remainingSeconds = 19
bookmark.presentBookmarkPremium()
assert(bookmark.showsBookmarkPremium && bookmark.timer == nil)
bookmark.resumeTimer()
assert(bookmark.timer == nil && bookmark.remainingSeconds == 19)
bookmark.showsBookmarkPremium = false
bookmark.resumeTimer()
assert(bookmark.timer?.valid == true && bookmark.remainingSeconds == 19)
// Reading a definition pauses the existing countdown and closing preserves its time.
let definition = Probe(); definition.appear(); definition.resolveUserInfo()
definition.remainingSeconds = 11
let tickBeforeDefinition = definition.timer!
definition.isQuestionDetailPresented = true
definition.pauseTimer()
definition.resumeTimer()
tickBeforeDefinition.callback?(tickBeforeDefinition)
assert(definition.timer == nil && definition.remainingSeconds == 11)
definition.isQuestionDetailPresented = false
definition.resumeTimer()
definition.timer?.callback?(definition.timer!)
assert(definition.timer?.valid == true && definition.remainingSeconds == 10)
// The delayed answer can advance behind a menu, but the next timer must wait.
let menu = Probe(); menu.appear(); menu.resolveUserInfo()
menu.currentQuizIndex = 0
menu.hasAnswered = true
menu.userFlag = 1
menu.showHomeModal = true
let hiddenTick = menu.timer!
menu.moveToNextQuiz()
assert(menu.currentQuizIndex == 1 && menu.remainingSeconds == 30 && menu.timer == nil)
hiddenTick.callback?(hiddenTick)
assert(menu.remainingSeconds == 30)
menu.showHomeModal = false; menu.resumeTimer()
menu.timer?.callback?(menu.timer!)
assert(menu.remainingSeconds == 29)
menu.scenePhase = .background
let backgroundTick = menu.timer!
backgroundTick.callback?(backgroundTick)
assert(menu.remainingSeconds == 29 && !backgroundTick.valid)
menu.scenePhase = .active; menu.resumeTimer()
menu.timer?.callback?(menu.timer!)
assert(menu.remainingSeconds == 28)

// Explanation dismissal must give the next question a full limit through the alert.
let explanation = Probe(); explanation.appear(); explanation.resolveUserInfo()
explanation.hasAnswered = true; explanation.showExplanationModal = true
explanation.hideExplanation()
assert(explanation.currentQuizIndex == 1 && explanation.remainingSeconds == 30
       && explanation.showAlert && explanation.timer == nil)
explanation.showAlert = false; explanation.resumeTimer()
let expired = explanation.timer!
explanation.remainingSeconds = 1
expired.callback?(expired)
assert(explanation.quizResults.count == 1 && explanation.quizResults[0].userAnswer == "時間切れ")
assert(explanation.showCompletionMessage && !expired.valid)
expired.callback?(expired)
assert(explanation.quizResults.count == 1)
let completed = Probe(); completed.appear(); completed.showCompletionMessage = true
let beforeCompleted = Timer.created; completed.resolveUserInfo(); completed.resumeTimer()
assert(Timer.created == beforeCompleted)
completed.isPresenting = false; completed.navigateToQuizResultView = false
completed.appear(); completed.complete(true); DispatchQueue.main.flush()
assert(!completed.navigateToQuizResultView)
// Losing and question exhaustion open the result immediately and submit one reward.
for defeat in [false, true] {
    let terminal = Probe(); terminal.appear(); terminal.resolveUserInfo()
    terminal.quizzes = (1...5).map { Question(question: String($0)) }
    terminal.currentQuizIndex = 4
    if defeat { terminal.playerHP = 0 }
    terminal.moveToNextQuiz()
    assert(terminal.showCompletionMessage && terminal.navigateToQuizResultView)
    terminal.complete(true); terminal.appear(); terminal.complete(true)
    assert(terminal.persisted == 1 && terminal.navigateToQuizResultView)
    assert(DispatchQueue.main.pending.isEmpty, "immediate results cannot queue another transition")
    if defeat { assert(terminal.authManager.experience == 5 && terminal.authManager.money == 5) }
}

// An attack can finish the first wave without answering or skipping the current question.
let skill = Probe(); skill.appear(); skill.resolveUserInfo()
skill.reviewSessionUserID = skill.authManager.currentUserId
skill.otomoNameAtStart = "ルイーカ"
skill.resetOtomoBattle()
_ = skill.otomoBattle?.correct(skill.otomoTurn, damage: 40, storesSkillCharge: true)
assert(skill.otomoBattle?.canUseChargedAttack == true)
skill.remainingSeconds = 12
skill.monsterHP = 10
skill.showHomeModal = true
skill.activateOtomoAttack()
assert(skill.monsterHP == 10 && skill.otomoBattle?.canUseChargedAttack == true)
skill.showHomeModal = false
skill.activateOtomoAttack()
assert(skill.monsterHP == 0 && skill.showMonsterDownImage && skill.timer == nil)
skill.activateOtomoAttack()
assert(DispatchQueue.main.pending.count == 1)
DispatchQueue.main.flush()
assert(skill.monsterType == 2 && skill.currentQuizIndex == 0 && skill.remainingSeconds == 12)
assert(skill.otomoSkillActivation == nil, "Defeated enemy skill must not replay on the next enemy")
assert(skill.timer?.valid == true && skill.quizResults.isEmpty && skill.answerCount == 0)
skill.resetOtomoBattle()
_ = skill.otomoBattle?.correct(skill.otomoTurn, damage: 40, storesSkillCharge: true)
skill.monsterHP = 10
skill.activateOtomoAttack()
DispatchQueue.main.flush()
assert(skill.showCompletionMessage && skill.navigateToQuizResultView && skill.quizResults.isEmpty)

// Two appearances before the delay elapses must not queue two visible popups.
let result = ResultProbe()
result.appear(); result.appear()
DispatchQueue.main.pending.removeFirst()()
assert(result.showModal)
result.showModal = false
DispatchQueue.main.flush()
assert(!result.showModal, "a pending callback cannot reopen a closed reward popup")
for _ in 0..<3 {
    result.appear(); DispatchQueue.main.flush()
    assert(!result.showModal, "a closed reward popup stays closed")
}
let exiting = ResultProbe()
exiting.appear()
exiting.isHandlingResultExit = true
exiting.isPresenting = false
DispatchQueue.main.flush()
assert(!exiting.showModal)
let nextSet = ResultProbe()
nextSet.appear(); DispatchQueue.main.flush()
assert(nextSet.showModal, "a new set can show its own reward")
// Starting another set must fetch the confirmed level and companion growth again.
let fresh = Probe(); fresh.appear(); fresh.resolveUserInfo()
fresh.authManager.autoResolveProfile = false
fresh.startNewQuestionSet()
assert(!fresh.isQuizReady && fresh.timer == nil && fresh.monsterDifficulty == nil)
assert(fresh.authManager.profileReads == 1)
let staleProfile = fresh.authManager.profileCompletions.removeFirst()
fresh.startNewQuestionSet()
staleProfile("Old", [["attack": 1, "health": 1]], 0, 100, 20, 0)
assert(!fresh.isQuizReady, "a prior set's delayed profile cannot start the new set")
let legacyCompanionXP = (1..<23).reduce(0) { $0 + 100 + ($1 - 1) * 25 }
let latestProfile = fresh.authManager.profileCompletions.removeFirst()
latestProfile("Grown", [["name": "ネッキー", "attack": 100, "health": 130, "otomoExperience": legacyCompanionXP]], 200, 300, 60, 0)
assert(fresh.isQuizReady && fresh.userAttack == 204 && fresh.userMaxHp == 487)
assert(fresh.monsterLevel == 25 && fresh.monsterHP == 600,
       "new encounters must use Lv.21 player and Lv.23 companion instead of the previous set")
let offlineGrowth = Probe(); offlineGrowth.appear(); offlineGrowth.resolveUserInfo()
offlineGrowth.connectivity.isConnected = false; offlineGrowth.authManager.level = 21
offlineGrowth.authManager.cachedOwnedAvatars = [Avatar(name: "ネッキー", attack: 100, health: 130, usedFlag: 1, count: 1, otomoExperience: legacyCompanionXP)]
offlineGrowth.startNewQuestionSet(); offlineGrowth.startNewQuestionSet()
assert(offlineGrowth.isQuizReady && offlineGrowth.authManager.profileReads == 0)
assert(offlineGrowth.userAttack == 204 && offlineGrowth.monsterLevel == 25,
       "offline retries must refresh growth without adding companion stats twice")
let guest = Probe(); guest.appear(); guest.resolveUserInfo()
guest.authManager.currentUserId = nil; guest.authManager.level = 21
guest.startNewQuestionSet()
assert(guest.userAttack == 20 && guest.userMaxHp == 100 && guest.monsterLevel == 1,
       "a guest must not inherit a previous account's level")
print("Quiz lifecycle, reward popup, result exit, late callbacks and explicit retry passed")
'''

# SwiftUI's value-type view permits implicit self in escaping closures. The
# reference-type probe needs an explicit capture while retaining the same body.
for seconds in (1, 8):
    probe = probe.replace(f".now() + {seconds}) {{", f".now() + {seconds}) {{ [self] in")
probe = probe.replace("repeats: true) { timer in", "repeats: true) { [self] timer in")
probe = probe.replace(".now() + 2.0) {", ".now() + 2.0) { [self] in")
probe = probe.replace(".now() + 0.5) {", ".now() + 0.5) { [self] in")
probe = probe.replace(".now() + 1.0) {", ".now() + 1.0) { [self] in")

with tempfile.TemporaryDirectory(prefix="quiz-ad-return-") as temporary:
    path = Path(temporary)
    (path / "Probe.swift").write_text(probe)
    subprocess.run(["/Users/apple/.codex/bin/codex-heavy-task", "--", "xcrun", "swiftc", str(path / "Probe.swift"),
                    "-o", str(path / "tests")], check=True)
    subprocess.run([str(path / "tests")], check=True)
