"""Run production battle lifecycle and completion callbacks with local stand-ins."""
from pathlib import Path
import subprocess, tempfile
ROOT = Path(__file__).resolve().parents[1]

def block(text, marker):
    opening = text.index('{', text.index(marker)); depth = 1; end = opening + 1
    while depth:
        depth += (text[end] == '{') - (text[end] == '}'); end += 1
    return text[opening+1:end-1]

monster = (ROOT/'Quiz/StoryQuizView.swift').read_text()
rival = (ROOT/'Quiz/StoryUserQuizView.swift').read_text()
result = (ROOT/'Quiz/StoryQuizResultView.swift').read_text()
answers = (ROOT/'Quiz/PracticeQuestionPanel.swift').read_text()
combo = (ROOT/'Quiz/MonsterCombo.swift').read_text()
exercise = (ROOT/'Quiz/DungeonBattleExercise.swift').read_text()
learning = (ROOT/'Quiz/QuizView.swift').read_text()
for component in ("PracticeBattleQuestion", "PracticeAnswers", "PracticeHitFeedback"):
    assert component + "(" in exercise and component + "(" in learning
assert "PracticeDeckBackground()" in exercise and "PracticeDeckEdge.self" in exercise
practice = block(learning, "private var practiceBattleContent:")
assert "PracticeBattleBackground(imageName: monsterBackground" in practice
assert "PracticeDeckBackground" not in practice and "PracticeDeckEdge" not in practice
assert ".disabled(!isInputEnabled)" in exercise and "onAnswer: onAnswer" in exercise
assert "PracticePlayerHUD(" in exercise
assert "showsQuestionBar: true" in exercise
for step in range(4, 8):
    assert f".dungeonBattleTutorialTarget({step}," in exercise
# The battle queues rewards before result navigation. Exiting is a UI operation.
if '.onDisappear {' in result:
    disappearance = block(result, '.onDisappear {')
    assert 'isPresenting = false' not in disappearance
    assert 'finishResultExit(' not in disappearance
    assert 'queueBattleResult(' not in disappearance
assert 'isPresenting = false' in block(result, 'private func finishResultExit()')
for s in [monster, rival]:
    assert 'isInputEnabled: canRunQuestionTimer' in s
    assert 'onAnswer: answerSelectionAction' in s
    assert 'onDetailPresentationChanged: { isQuestionDetailPresented = $0 }' in s
    assert 'PracticeEnemyHUD(' in s and 'usesPracticeStyle: true, practiceCombo: comboCount' in s
    assert 'navigateToQuizResultView = true' not in block(s, 'func moveToNextQuiz()')

support = r'''
import Foundation
@propertyWrapper final class Box<T> { var wrappedValue: T; init(wrappedValue: T) { self.wrappedValue = wrappedValue } }
struct Deadline { var seconds = 0.0; static func now() -> Deadline { Deadline() }; static func +(lhs: Deadline, rhs: Double) -> Deadline { Deadline(seconds: rhs) } }
struct DispatchQueue {
 enum QoS { case background }; static let main = DispatchQueue()
 static func global(qos: QoS) -> DispatchQueue { DispatchQueue() }
 func async(execute: () -> Void) { execute() }
 static var timeouts: [() -> Void] = []
 func asyncAfter(deadline: Deadline, execute: @escaping () -> Void) { if deadline.seconds == 8 { Self.timeouts.append(execute) } else { execute() } }
 static func fireTimeouts() { let pending = timeouts; timeouts.removeAll(); pending.forEach { $0() } }
}
final class Timer {
 static var created = 0
 var isValid = true
 let block: (Timer) -> Void
 init(_ block: @escaping (Timer) -> Void) { self.block = block }
 static func scheduledTimer(withTimeInterval: Double, repeats: Bool, block: @escaping (Timer) -> Void) -> Timer { created += 1; return Timer(block) }
 func invalidate() { isValid = false }
 func fire() { if isValid { block(self) } }
}
enum ScenePhase { case active, inactive, background }

struct Question {
 var length = 1
 let choices = ["A", "B", "C", "D"]
 let correctAnswerIndex = 0
 var quiz: QuizQuestion {
  QuizQuestion(question: String(repeating: "問", count: length), choices: choices,
               correctAnswerIndex: correctAnswerIndex, explanation: "")
 }
 var recommendedTimeLimit: Int { quiz.recommendedTimeLimit }
}
enum QuizLevel { case itBasic, incorrectITAnswer, incorrectInfoAnswer, incorrectAppliedAnswer, incorrectAnswer }
struct User { let userHp = 80; let userAttack = 12; let id = "rival"; let avatars: [[String:Any]] = [["health":20,"attack":20]] }
struct Helper { let attackBonus = 10 }
final class FriendManager {
 static let shared = FriendManager(); var consumed = 0
 func consumeActiveHelperIfNeeded() -> Helper? { consumed += 1; return Helper() }
}
final class Interstitial { func preloadIfNeeded() {} }
struct AppState { let shouldShowAds = false }
final class InterstitialOpportunityCoordinator {
 static let shared = InterstitialOpportunityCoordinator()
 func logLearningSetStart(surface: String, quizLevel: QuizLevel) {}
}
enum DungeonRewardPlanner { static func battleRewards(for: String) -> [Int] { [42] } }
final class AuthManager {
 static let shared = AuthManager(); var currentUserId: String? = "player"
 var userFlag = 0; var rewardFlag = 1; var fetches = 0; var experience = 0; var money = 0; var items:[Int] = []
 var ranks: [String:Int] = [:]
 var pending: [(String?, [[String:Any]]?, Int?, Int?, Int?, Int?) -> Void] = []
 func fetchUserInfo(completion: @escaping (String?, [[String:Any]]?, Int?, Int?, Int?, Int?) -> Void) { fetches += 1; pending.append(completion) }
 var hasPreloadedProfile = false
 func fetchDungeonBattlePlayer(completion: @escaping (String?, [[String:Any]]?, Int?, Int?, Int?, Int?) -> Void) {
  if hasPreloadedProfile { completion("Player", [["name":"ネッキー","attack":20,"health":20]], 100, 120, 24, 0) }
  else { fetchUserInfo(completion: completion) }
 }
 func resolve(tutorial: Int = 0, valid: Bool = true) { let callbacks = pending; pending.removeAll(); for c in callbacks { if valid { c("Player", [["attack":20,"health":20]], 100, 120, 24, tutorial) } else { c(nil,nil,nil,nil,nil,nil) } } }
 func fetchUserRewardFlag() {}; func fetchUserFlag() {}
 func updateTutorialNum(userId: String, tutorialNum: Int, completion: (Bool) -> Void) {}
 func addRankMatchPoints(for id: String, points: Int, onSuccess: () -> Void, onFailure: (Error) -> Void) { ranks[id,default:0] += points }
 func subtractRankMatchPoints(for id: String, points: Int, onSuccess: () -> Void, onFailure: (Error) -> Void) { ranks[id,default:0] -= points }
 func addExperience(points: Int, onSuccess: () -> Void, onFailure: (Error) -> Void) { experience += points }
 func addMoney(amount: Int) { money += amount }; func addItems(_ rewards:[Int]) { items += rewards }
 @discardableResult
 func enqueueQuizReward(sessionID: String, userID: String, experience: Int, coins: Int,
                        items: [Int] = [], otomoAward: OtomoExperienceAward? = nil) -> Bool {
  self.experience += experience; money += coins; self.items += items
  return true
 }
}
final class Progress {
 var userPosition = 2
 var rivalEncounterPosition: Int?
 var experience = 0, money = 0, queued = 0
 var items: [Int] = []
 var rivalID: String?
 var reject = false
 func queueBattleResult(id: String, userID: String, from: Int, victory: Bool, experience: Int,
                        coins: Int, items: [Int] = [], otomoAward: OtomoExperienceAward?,
                        rivalID: String? = nil, isBoss: Bool = false) -> Bool {
  guard !reject else { return false }
  self.experience += experience; self.money += coins; self.items += items; queued += 1
  self.rivalID = rivalID
  return true
 }
}
final class Audio { var cancellations = 0; func playCancelSound() { cancellations += 1 }; func playMonsterAttackSound() {} }
'''
properties = r'''
 @Box var quizzes = Array(repeating: Question(), count: 50)
 @Box var quizLevel = QuizLevel.itBasic
 @Box var hasInitializedBattle = false
 @Box var hasLoggedLearningSetStart = false
 @Box var leagueSessionId = UUID().uuidString
 var quizSessionID: String { leagueSessionId }
 @Box var learningSessionUserID: String? = "player"
 @Box var battleStartPosition: Int? = 2
 let viewModel = Progress()
 @Box var battleSaveFailed = false
 @Box var isBattleReady = false
 @Box var battleLoadFailed = false
 @Box var battleLoadRequestID = UUID()
 @Box var scenePhase = ScenePhase.active
 @Box var showAlert = false
 @Box var showCountdown = false
 @Box var isBattleVisible = false
 @Box var isPresenting = true
 @Box var showCompletionMessage = false
 @Box var hasAnswered = false
 @Box var showExplanationModal = false
 @Box var showHomeModal = false
 @Box var showSubFlag = false
 @Box var showsBookmarkPremium = false
 @Box var isQuestionDetailPresented = false
 @Box var comboCount = 0
 @Box var comboPulse = false
 @Box var timeoutMessage: String?
 @Box var showAttackImage = false
 @Box var showModal = false
 @Box var tutorialNum = 0
 @Box var monsterType = 0
 @Box var monsterName = "モンスター2"
 @Box var playerExperience = 0
 @Box var playerMoney = 0
 @Box var monsterHP = 100
 @Box var monsterUnderHP = 100
 @Box var monsterAttack = 10
 @Box var monsterLevel: Int?
 @Box var playerHP = 100
 @Box var userHp = 100
 @Box var userMaxHp = 100
 @Box var userAttack = 30
 @Box var userName = ""
 @Box var userMoney = 0
 @Box var avator: [[String:Any]] = []
 @Box var activeHelper: Helper?
 @Box var incorrectAnswerCount = 0
 @Box var incorrectCount = 0
 @Box var answerCount = 0
 @Box var userFlag = 0
 @Box var currentQuizIndex = 0
 @Box var remainingSeconds = 30
 @Box var selectedAnswerIndex: Int?
 @Box var startTime = Date()
 @Box var itemRewards: [Int] = []
 @Box var navigateToQuizResultView = false
 @Box var battleRewardMultiplier = 1
 @Box var victoryFlag = false
 @Box var timer: Timer?
 @Box var countdownTimer: Timer?
 @Box var savedStats = 0
 @Box var starts = 0
 var resumes: Int { Timer.created }
 @Box var countdowns = 0
 let authManager = AuthManager()
 let interstitial = Interstitial()
 let appState = AppState()
 let user = User()
 let audioManager = Audio()
 let backgroundName = "background"
 func startCountdown() { countdowns += 1 }
 var currentQuiz: QuizQuestion { (quizzes.indices.contains(currentQuizIndex) ? quizzes[currentQuizIndex] : Question()).quiz }
 func persistQuizStatsIfPossible() { savedStats += 1 }
 func fetchNumberOfIncorrectAnswers(userId:String, completion:(Int)->Void) { completion(0) }
 func fetchNumberOfIncorrectITAnswers(userId:String, completion:(Int)->Void) { completion(0) }
 func fetchNumberOfIncorrectInfoAnswers(userId:String, completion:(Int)->Void) { completion(0) }
 func fetchNumberOfIncorrectAppliedAnswers(userId:String, completion:(Int)->Void) { completion(0) }
'''
support += 'enum DungeonExpansion { static let monstersByName: [String: Monster] = [:] }\n'
support += "enum Color { case red, orange, yellow, blue, cyan }\n"
support += combo[combo.index("struct BattleComboTier"):combo.index("// MARK: - Combo Badge View")]
source = support + monster[monster.index('struct Monster:'):monster.index('struct StoryQuizView:')]
source += '\n' + (ROOT/'Quiz/OtomoProgress.swift').read_text()
source += '\n' + (ROOT/'Quiz/QuizQuestion.swift').read_text()
source += '\nstruct QuizResult {\n' + block((ROOT/'Quiz/QuizResultView.swift').read_text(), 'struct QuizResult {') + '\n}\n'
if 'private var otomoTurn:' in monster:
    source += '\n' + (ROOT/'Quiz/OtomoSkill.swift').read_text() + '\n' + (ROOT/'Quiz/OtomoBattle.swift').read_text()
for name,text in [('MonsterProbe',monster),('RivalProbe',rival)]:
    source += 'struct '+name+' {\n'+properties
    if 'earnedOtomoAward' in text:
        source += '@Box var earnedOtomoAward: OtomoExperienceAward?\n@Box var quizResults: [QuizResult] = []\n'
    if 'private var otomoTurn:' in text:
        source += '@Box var otomoBattle: OtomoBattle?\n@Box var otomoSkillActivation: OtomoSkillActivation?\n'
        for property_name, return_type in [('otomoTurn', 'OtomoBattleTurn'), ('appliesOtomoSkills', 'Bool')]:
            source += f'var {property_name}: {return_type} {{\n' + block(text, f'private var {property_name}:') + '\n}\n'
        for method in ('registerSuccessfulCombo', 'applyTimeoutComboPenalty'):
            source += f'func {method}() {{\n' + block(text, f'private func {method}()') + '\n}\n'
        source += 'func applyMonsterDamage(timedOut: Bool = false) {\n' + block(text, 'private func applyMonsterDamage(') + '\n}\n'
    else:
        source += 'func applyMonsterDamage() { playerHP -= monsterAttack }\n'
    source += 'func appear() {\n'+block(text,'.onAppear {\n            isBattleVisible = true')+'\n}\n'
    source += 'func moveToNextQuiz() {\n'+block(text,'func moveToNextQuiz()')+'\n}\n'
    # Execute the production entry gate and selection updates before feedback/services.
    selection = block(text, 'func answerSelectionAction(index: Int)')
    if 'private func canAcceptAnswer(index: Int)' in text:
        source += 'func canAcceptAnswer(index: Int) -> Bool {\n' + block(text, 'private func canAcceptAnswer(index: Int)') + '\n}\n'
    source += 'func selectBeforeFeedback(index: Int) {\n' + selection[:selection.index('let isAnswerCorrect')] + '\n}\n'
    source += 'func prepareBattlePlayer() {\n'+block(text,'private func prepareBattlePlayer()')+'\n}\n'
    wrong = block(text, 'func answerSelectionAction(index: Int)')
    wrong = wrong[wrong.index('audioManager.playUnCorrectSound()'):]
    source += 'func deliverWrongDamage() {\n' + block(wrong, 'DispatchQueue.main.asyncAfter') + '\n}\n'
    advance_marker = next(marker for marker in ['DispatchQueue.main.asyncAfter(deadline: .now() + 1.5)', 'DispatchQueue.main.asyncAfter(deadline: .now() + 1.0)'] if marker in wrong)
    source += 'func deliverWrongAdvance() {\n' + block(wrong, advance_marker) + '\n}\n'

    gate = block(text, 'private var canRunQuestionTimer:') if 'private var canRunQuestionTimer:' in text else 'isBattleVisible && isBattleReady && !showCompletionMessage'
    source += 'var canRunQuestionTimer: Bool {\n' + gate + '\n}\n'
    for function in ['pauseTimer', 'startTimer', 'resumeTimer', 'continueAfterExplanation',
                     'hideExplanation', 'finishBattle', 'advanceQuestion']:
        source += f'func {function}() {{\n' + block(text, f'func {function}()') + '\n}\n'
    source += '\n}\n'

source += '''
var checks = 0
func check(_ value: Bool, _ description: String) { checks += 1; precondition(value, description) }
'''
# PracticeAnswers forwards the tap directly. Only the parent owns selection.
tap = block(answers, 'return Button { onAnswer(index) }')
source += '''
let comboBattle = MonsterProbe()
for streak in [1, 2, 5, 6, 8, 12, 21] {
 comboBattle.comboCount = streak - 1
 comboBattle.registerSuccessfulCombo()
 check(comboBattle.comboCount == streak, "the displayed streak increments once per hit")
 comboBattle.applyTimeoutComboPenalty()
 check(comboBattle.comboCount == (streak >= 6 ? streak / 2 : 0), "the dungeon timeout preserves existing combo penalties")
}
let rivalBattle = RivalProbe()
rivalBattle.authManager.hasPreloadedProfile = true
rivalBattle.appear()
rivalBattle.comboCount = 5
rivalBattle.remainingSeconds = 1
rivalBattle.timer?.fire()
check(rivalBattle.comboCount == 0, "a rival timeout ends the streak")
'''
source += """
struct AnswerTapProbe {
 let onAnswer: (Int) -> Void
 func tap(_ index: Int) {
""" + tap + """
 }
}
"""
for kind in ['MonsterProbe','RivalProbe']:
    source += f'''
let interrupted{kind} = {kind}(); interrupted{kind}.authManager.hasPreloadedProfile = true; interrupted{kind}.appear()
let answerTap{kind} = AnswerTapProbe(onAnswer: interrupted{kind}.selectBeforeFeedback)
interrupted{kind}.scenePhase = .inactive
answerTap{kind}.tap(0)
check(interrupted{kind}.selectedAnswerIndex == nil && !interrupted{kind}.hasAnswered, "a tap rejected during deactivation does not lock the answer")
interrupted{kind}.scenePhase = .active
answerTap{kind}.tap(1)
check(interrupted{kind}.hasAnswered && interrupted{kind}.selectedAnswerIndex == 1,
      "the same question accepts a tap when the app is active again")
answerTap{kind}.tap(2)
check(interrupted{kind}.selectedAnswerIndex == 1, "a second tap cannot replace the accepted answer")
let detail{kind} = {kind}(); detail{kind}.authManager.hasPreloadedProfile = true; detail{kind}.appear()
detail{kind}.remainingSeconds = 9
detail{kind}.isQuestionDetailPresented = true
detail{kind}.timer?.fire()
detail{kind}.selectBeforeFeedback(index: 0)
check(detail{kind}.remainingSeconds == 9 && !detail{kind}.hasAnswered, "reading a term or full question blocks both timer and answers")
detail{kind}.isQuestionDetailPresented = false
detail{kind}.resumeTimer()
detail{kind}.timer?.fire()
check(detail{kind}.remainingSeconds == 8, "closing a question detail resumes the remaining time")
'''
    source += f'''
let explanation{kind} = {kind}()
explanation{kind}.isBattleReady = true
explanation{kind}.isBattleVisible = true
explanation{kind}.hasAnswered = true
explanation{kind}.selectedAnswerIndex = 1
explanation{kind}.moveToNextQuiz()
check(explanation{kind}.showExplanationModal && !explanation{kind}.hasAnswered, "explanation remains modal after answered state resets")
explanation{kind}.selectBeforeFeedback(index: 2)
check(explanation{kind}.selectedAnswerIndex == 1 && explanation{kind}.currentQuizIndex == 0, "background answer cannot replace the answer being explained")
// Mirror the explanation's Next button, then ensure answering becomes available.
explanation{kind}.continueAfterExplanation()
explanation{kind}.selectBeforeFeedback(index: 2)
check(explanation{kind}.selectedAnswerIndex == 2 && explanation{kind}.currentQuizIndex == 1, "next question accepts answers after explanation closes")
let ready{kind} = {kind}(); ready{kind}.authManager.hasPreloadedProfile = true
let readyTimers{kind} = Timer.created; let readyHelpers{kind} = FriendManager.shared.consumed
ready{kind}.appear()
check(ready{kind}.isBattleReady && ready{kind}.authManager.fetches == 0, "preloaded battle is ready immediately without another fetch")
check(ready{kind}.playerHP == 140 && ready{kind}.userAttack == 54, "preloaded profile applies equipment and helper bonuses")
check(Timer.created == readyTimers{kind} + 1 && FriendManager.shared.consumed == readyHelpers{kind} + 1, "preloaded battle starts timer and consumes helper once")
ready{kind}.playerHP -= 30; ready{kind}.appear()
check(ready{kind}.playerHP == 110 && FriendManager.shared.consumed == readyHelpers{kind} + 1, "preloaded battle reappearance retains HP and helper usage")

// A menu may open during delayed answer feedback. Moving on resets time but keeps it paused.
let menu{kind} = {kind}(); menu{kind}.authManager.hasPreloadedProfile = true; menu{kind}.appear()
menu{kind}.userFlag = 1; menu{kind}.showHomeModal = true; menu{kind}.hasAnswered = true
menu{kind}.remainingSeconds = 6; menu{kind}.moveToNextQuiz()
let menuTime{kind} = menu{kind}.remainingSeconds; menu{kind}.timer?.fire()
check(menu{kind}.remainingSeconds == menuTime{kind} && menu{kind}.timer?.isValid != true, "menu opened during feedback cannot run the next question timer")
menu{kind}.showHomeModal = false; menu{kind}.resumeTimer(); menu{kind}.timer?.fire()
check(menu{kind}.remainingSeconds == 29, "closing menu resumes a full next-question timer")
// App deactivation, overlays and accepted answers all stop a scheduled tick immediately.
for blocker in ["inactive", "background", "explanation", "paywall", "bookmarkLimit", "alert", "answered", "countdown", "tutorial", "exit"] {{
 let p = {kind}(); p.authManager.hasPreloadedProfile = true; p.appear(); p.remainingSeconds = 12
 switch blocker {{
 case "inactive": p.scenePhase = .inactive
 case "background": p.scenePhase = .background
 case "explanation": p.showExplanationModal = true
 case "paywall": p.showSubFlag = true
 case "bookmarkLimit": p.showsBookmarkPremium = true
 case "alert": p.showAlert = true
 case "answered": p.hasAnswered = true
 case "countdown": p.showCountdown = true
 case "tutorial": p.tutorialNum = 4
 default: p.isPresenting = false
 }}
 p.timer?.fire()
 check(p.remainingSeconds == 12 && p.timer?.isValid != true, "scheduled tick respects interruption: " + blocker)
 let count = Timer.created; p.resumeTimer()
 check(Timer.created == count, "interruption cannot restart timer: " + blocker)
}}
let deadline{kind} = {kind}(); deadline{kind}.authManager.hasPreloadedProfile = true; deadline{kind}.appear()
deadline{kind}.remainingSeconds = 1; let hpBefore{kind} = deadline{kind}.playerHP
deadline{kind}.timer?.fire()
check(deadline{kind}.playerHP == hpBefore{kind} - deadline{kind}.monsterAttack && deadline{kind}.currentQuizIndex == 1, "time limit deals damage and advances on the final second")
check(deadline{kind}.quizResults.last?.userAnswer == "時間切れ" && deadline{kind}.answerCount == 1,
      "a skipped question is counted as a timeout")
check(deadline{kind}.quizResults.last?.grantsOtomoExperience == false, "timeouts do not grant companion experience")
let pause{kind} = {kind}(); pause{kind}.authManager.hasPreloadedProfile = true
pause{kind}.quizzes = [Question(length: 1), Question(length: 60), Question(length: 80)]
pause{kind}.appear()
let initialTimer{kind} = pause{kind}.timer!
pause{kind}.remainingSeconds = 1; initialTimer{kind}.fire()
check(pause{kind}.remainingSeconds == 45, "first timeout resets the next question to 45 seconds")
initialTimer{kind}.block(initialTimer{kind})
check(pause{kind}.currentQuizIndex == 1 && pause{kind}.remainingSeconds == 45, "a discarded tick cannot affect the next question")
pause{kind}.remainingSeconds = 1; pause{kind}.timer?.fire()
check(pause{kind}.remainingSeconds == 60, "second timeout resets the next question to 60 seconds")
let rejected{kind} = {kind}(); rejected{kind}.viewModel.reject = true
rejected{kind}.finishBattle()
check(rejected{kind}.battleSaveFailed && !rejected{kind}.showCompletionMessage, "local save failure cannot show a completed result")
rejected{kind}.viewModel.reject = false; rejected{kind}.finishBattle()
check(rejected{kind}.showCompletionMessage && rejected{kind}.viewModel.queued == 1, "local save retries once")
let bounds{kind} = {kind}(); bounds{kind}.isBattleVisible = true; bounds{kind}.isBattleReady = true
bounds{kind}.selectBeforeFeedback(index: -1); bounds{kind}.selectBeforeFeedback(index: 4)
check(bounds{kind}.selectedAnswerIndex == nil && !bounds{kind}.hasAnswered, "invalid answer indices are rejected before indexing")
let exited{kind} = {kind}(); exited{kind}.appear(); exited{kind}.isPresenting = false
let helpersAtExit{kind} = FriendManager.shared.consumed; exited{kind}.authManager.resolve()
check(!exited{kind}.isBattleReady && FriendManager.shared.consumed == helpersAtExit{kind}, "late load after exit cannot consume a helper")
let switched{kind} = {kind}(); switched{kind}.appear(); switched{kind}.authManager.currentUserId = "other"
let helpersAtSwitch{kind} = FriendManager.shared.consumed; switched{kind}.authManager.resolve()
check(!switched{kind}.isBattleReady && FriendManager.shared.consumed == helpersAtSwitch{kind}, "late profile from an old account is ignored")
if "{kind}" == "RivalProbe" {{
 check(ready{kind}.monsterHP == 100 && ready{kind}.monsterAttack == 32, "rival stats use the rival profile without player helper bonuses")
}}


let late{kind} = {kind}(); late{kind}.authManager.hasPreloadedProfile = true; late{kind}.appear()
late{kind}.userFlag = 1; late{kind}.isPresenting = false
let lateHP{kind} = late{kind}.playerHP
late{kind}.deliverWrongDamage(); late{kind}.deliverWrongAdvance()
check(late{kind}.playerHP == lateHP{kind} && late{kind}.currentQuizIndex == 0, "delayed answer feedback cannot mutate a closed battle")
late{kind}.isPresenting = true; late{kind}.authManager.currentUserId = "other"
late{kind}.deliverWrongDamage(); late{kind}.deliverWrongAdvance()
check(late{kind}.playerHP == lateHP{kind} && late{kind}.currentQuizIndex == 0, "delayed answer feedback cannot mutate a switched account")
// A multiplier is captured at completion; defeat remains the fixed participation award.
for victory in [false, true] {{
 let award = {kind}(); award.authManager.rewardFlag = 2; award.monsterHP = victory ? 0 : 100
 award.playerHP = victory ? 100 : 0; award.playerExperience = 20; award.playerMoney = 30
 award.finishBattle(); award.authManager.rewardFlag = 1; award.finishBattle()
 check(award.viewModel.experience == (victory ? 40 : 5) && award.viewModel.money == (victory ? 60 : 5), "actual award matches the captured multiplier and fixed defeat amount")
 check(award.battleRewardMultiplier == (victory ? 2 : 1), "result receives the multiplier used for the award")
}}

let init{kind} = {kind}()
let helpersBefore{kind} = FriendManager.shared.consumed
init{kind}.appear(); init{kind}.appear()
check(init{kind}.authManager.fetches == 1, "one fetch while initialization is pending")
check(!init{kind}.isBattleReady, "wait for battle stats")
init{kind}.authManager.resolve()
check(init{kind}.isBattleReady, "ready after stats")
init{kind}.monsterHP -= 40; init{kind}.playerHP -= 30
let enemy{kind} = init{kind}.monsterHP; let player{kind} = init{kind}.playerHP
init{kind}.remainingSeconds = 7; init{kind}.appear()
check(init{kind}.monsterHP == enemy{kind} && init{kind}.playerHP == player{kind}, "reappearance retains both HP values")
check(init{kind}.remainingSeconds == 7, "reappearance does not reset time limit")
check(init{kind}.authManager.fetches == 1 && FriendManager.shared.consumed == helpersBefore{kind} + 1, "no extra helper consumption on reappearance")
init{kind}.showCompletionMessage = true; let resumes{kind} = init{kind}.resumes; init{kind}.appear()
check(init{kind}.resumes == resumes{kind}, "completed battle does not resume")
let hidden{kind} = {kind}(); hidden{kind}.appear(); hidden{kind}.isBattleVisible = false
let hiddenTimers{kind} = Timer.created; hidden{kind}.authManager.resolve(); hidden{kind}.startTimer(); hidden{kind}.resumeTimer()
check(Timer.created == hiddenTimers{kind}, "late stat loading cannot restart a hidden battle timer")
hidden{kind}.appear()
check(Timer.created == hiddenTimers{kind} + 1 && hidden{kind}.authManager.fetches == 1, "visible battle resumes once with the loaded stats")
for timedOut in [false,true] {{
 let p = {kind}(); p.quizzes = [Question()]; p.monsterHP = 1000; p.playerHP = 100; p.playerExperience = 500; p.playerMoney = 500; p.itemRewards = {'[42]' if kind == 'MonsterProbe' else '[]'}; p.remainingSeconds = timedOut ? 0 : 20
 p.moveToNextQuiz(); p.finishBattle()
 check(p.showCompletionMessage && !p.victoryFlag && p.navigateToQuizResultView, "question exhaustion is not a victory")
 check(p.playerExperience == 5 && p.playerMoney == 5 && p.itemRewards.isEmpty, "no victory rewards on exhaustion")
 let exp = p.viewModel.experience; p.finishBattle(); p.moveToNextQuiz()
 check(p.savedStats == 1 && p.viewModel.experience == exp && p.viewModel.queued == 1, "completion callbacks do not duplicate stats or rewards")

}}
for tutorial in [0, 2, 3, 4, 7] {{
 let profile = {kind}(); profile.appear(); profile.authManager.resolve(tutorial: tutorial)
 check(profile.tutorialNum == ((4...7).contains(tutorial) ? tutorial : 0), "obsolete tutorial states cannot prevent answers")
}}
let failed{kind} = {kind}(); failed{kind}.appear(); failed{kind}.authManager.resolve(valid: false)
check(failed{kind}.battleLoadFailed && !failed{kind}.isBattleReady, "failed profile load exposes retry")
failed{kind}.prepareBattlePlayer(); failed{kind}.authManager.resolve()
check(failed{kind}.isBattleReady, "retry succeeds after profile failure")
let stalled{kind} = {kind}(); stalled{kind}.appear()
let stalledTimers{kind} = Timer.created
DispatchQueue.fireTimeouts()
check(stalled{kind}.battleLoadFailed && !stalled{kind}.isBattleReady, "stalled load becomes retryable")
stalled{kind}.authManager.resolve()
check(!stalled{kind}.isBattleReady && Timer.created == stalledTimers{kind}, "expired response cannot start a battle")
stalled{kind}.prepareBattlePlayer(); stalled{kind}.authManager.resolve()
check(stalled{kind}.isBattleReady && !stalled{kind}.battleLoadFailed, "retry enables answers")
DispatchQueue.fireTimeouts()
check(!stalled{kind}.battleLoadFailed, "timeout cannot fail a ready battle")
let retried{kind} = {kind}(); retried{kind}.appear(); retried{kind}.prepareBattlePlayer()
retried{kind}.authManager.resolve()
check(retried{kind}.isBattleReady && retried{kind}.authManager.fetches == 2, "only latest request can prepare a battle")
let won{kind} = {kind}(); won{kind}.monsterHP = 0; won{kind}.playerHP = 100; won{kind}.playerExperience = 20; won{kind}.playerMoney = 20
won{kind}.moveToNextQuiz(); won{kind}.finishBattle()
check(won{kind}.victoryFlag && won{kind}.navigateToQuizResultView, "enemy defeat remains a victory")
if "{kind}" == "MonsterProbe" {{
 check(won{kind}.viewModel.experience == 20 && won{kind}.viewModel.money == 20 && won{kind}.viewModel.items == [42], "normal victory grants its original rewards")
 won{kind}.finishBattle()
 check(won{kind}.viewModel.experience == 20 && won{kind}.viewModel.items == [42], "victory rewards are granted once")
}}
let simultaneous{kind} = {kind}(); simultaneous{kind}.monsterHP = 0; simultaneous{kind}.playerHP = 0; simultaneous{kind}.moveToNextQuiz(); simultaneous{kind}.finishBattle()
check(!simultaneous{kind}.victoryFlag, "both HP values at zero are not a victory")
let lost{kind} = {kind}(); lost{kind}.playerHP = 0; lost{kind}.moveToNextQuiz(); lost{kind}.finishBattle()
check(!lost{kind}.victoryFlag, "player defeat remains a loss")
let invalid{kind} = {kind}(); invalid{kind}.quizzes = []; invalid{kind}.moveToNextQuiz(); invalid{kind}.finishBattle()
check(!invalid{kind}.victoryFlag, "missing questions do not produce a victory")
'''
if 'private var otomoTurn:' in monster:
    source += '''
let otomo = MonsterProbe()
otomo.authManager.hasPreloadedProfile = true
otomo.appear()
check(otomo.otomoBattle?.skill == .necky, "the preloaded companion starts its own skill state")
let otomoStartHP = otomo.playerHP
let otomoDamage = otomo.monsterAttack
let otomoPrevented = Int((Double(otomoDamage) * 0.5).rounded())
otomo.remainingSeconds = 1
otomo.timer?.fire()
check(otomo.playerHP == otomoStartHP - otomoDamage && otomo.otomoSkillActivation == nil, "timeout preserves its regular penalty")
otomo.deliverWrongDamage()
check(otomo.playerHP == otomoStartHP - otomoDamage * 2 + otomoPrevented && otomo.otomoSkillActivation?.prevented == otomoPrevented,
      "the next real miss still uses the first-miss guard")
otomo.appear()
otomo.deliverWrongDamage()
check(otomo.playerHP == otomoStartHP - otomoDamage * 3 + otomoPrevented && otomo.otomoSkillActivation == nil, "reappearing does not reset skill uses")
'''
source += '''
print("Dungeon battle regression: \\(checks) checks passed")
'''
with tempfile.TemporaryDirectory(prefix='itquiz-dungeon-tests-') as tmp:
    p=Path(tmp); (p/'Tests.swift').write_text(source)
    subprocess.run(['/Users/apple/.codex/bin/codex-heavy-task', '--', 'swiftc', '-swift-version', '5',
                    str(p/'Tests.swift'), '-o', str(p/'tests')], check=True)
    r = subprocess.run(['/Users/apple/.codex/bin/codex-heavy-task', '--', str(p/'tests')],capture_output=True,text=True)
    if r.returncode:
        print(r.stdout)
        print(r.stderr[:2500])
        r.check_returncode()
    print(r.stdout.splitlines()[-1])
