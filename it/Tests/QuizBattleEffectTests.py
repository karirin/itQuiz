"""Exercise production hit identity, playback lifecycle, and combo balance with Swift."""
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 1
    end = opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


effects = (ROOT / "Quiz/QuizBattleEffects.swift").read_text()
combo = (ROOT / "Quiz/MonsterCombo.swift").read_text()
quiz = (ROOT / "Quiz/QuizView.swift").read_text()
finisher = (ROOT / "Quiz/QuizFinisherPresentation.swift").read_text()
support = """
import Foundation
struct Color {
    static let cyan = Color(), yellow = Color(), orange = Color(), red = Color()
    static let purple = Color(), blue = Color()
    init() {}
    init(red: Double, green: Double, blue: Double) {}
}
struct UIImpactFeedbackGenerator {
    enum Style { case rigid }
    init(style: Style) {}
    func impactOccurred(intensity: Double) {}
}
"""
production = "\n".join([
    declaration(effects, "enum QuizComboPresentation"),
    declaration(finisher, "enum QuizFinisherChoreography"),
    declaration(effects, "struct QuizEffectPlayback"),
    declaration(effects, "enum QuizBattleEffectStyle"),
    declaration(combo, "enum QuizAttackStyle"),
    declaration(combo, "struct QuizAttackImpact"),
    declaration(combo, "struct BattleComboTier"),
    declaration(combo, "enum MonsterComboSystem"),
])
production += """
struct EffectDurationProbe {
    let strength: Int
""" + declaration(effects, "private var duration") + """
    var value: Double { duration }
}
struct BattleFeedbackProbe {
    enum TourStep { case question, welcome }
    struct Tour { var step = TourStep.question }
    var isQuizVisible = true, isQuizReady = true, showCompletionMessage = false
    enum ScenePhase { case active, inactive }
    struct Auth { var currentUserId: String? = "player" }
    var scenePhase = ScenePhase.active
    var authManager = Auth()
    var reviewSessionUserID: String? = "player"
    var reviewAccessMessage: String?, reviewUnansweredReason: Int?
    var isPresenting = true, navigateToQuizResultView = false, showAlert = false, showTutorial = false
    var showExplanationModal = false, showHomeModal = false
    var showSubFlag = false, showModal = false, isLearningTour = false
    var showsBookmarkPremium = false
    var showsPracticeHelp = false
    var tutorialNum = 0, monsterHP = 0
    var learningTour = Tour()
""" + declaration(quiz, "private var isMonsterMotionEnabled") + "\n" + declaration(quiz, "private var isBattleFeedbackEnabled") + "\n" + declaration(quiz, "private var showsPracticeTutorial") + """
    var feedbackEnabled: Bool { isBattleFeedbackEnabled }
    var idleEnabled: Bool { isMonsterMotionEnabled }
}
"""
checks = """
// Equal-damage answers must be separate events; variation must cycle without repeats.
let hits = (1...18).map { QuizAttackImpact(damage: 30, isBoosted: false, sequence: $0) }
precondition(Set(hits.map(\\.id)).count == hits.count)
precondition(Set(hits.prefix(6).map { $0.style.rawValue }).count == 6)
for index in 1..<hits.count { precondition(hits[index].style != hits[index - 1].style) }
precondition(QuizAttackImpact(damage: nil, isBoosted: false, sequence: 0).style == .slash)
precondition(Set((0..<6).map { QuizBattleEffectStyle.damageStyle(sequence: $0).rawValue }).count == 6)

// Feedback strengthens at each milestone and remains bounded during long sessions.
for (streak, strength) in [(0, 1), (1, 1), (2, 2), (4, 2), (5, 3), (7, 3), (8, 4), (11, 4), (12, 5), (1000, 5)] {
    precondition(QuizAttackImpact(damage: 30, isBoosted: false, sequence: 1, comboCount: streak).comboStrength == strength)
}
// Visual changes must retain the existing gameplay multipliers and timeout penalty.
for (streak, multiplier) in [(1, 1.0), (2, 1.2), (5, 1.5), (8, 2.0), (12, 2.0), (1000, 2.0)] {
    precondition(MonsterComboSystem.multiplier(for: streak) == multiplier)
}
precondition(MonsterComboSystem.reducedComboCountAfterTimeout(from: 9) == 4)

// Finisher thresholds, wind-up, and camera bounds use the actual hit's snapshot.
for streak in [0, 7, 8, 9, 11, 12, 13, 1000] {
    let hit = QuizAttackImpact(damage: 30, isBoosted: false, sequence: 1, comboCount: streak)
    precondition(hit.isFinisher == (streak >= 8))
    precondition(hit.comboCount == streak)
    precondition((hit.hitDelay > 0) == (streak >= 8))
}
precondition(QuizAttackStyle.allCases.allSatisfy { !$0.finisherTitle.isEmpty })
precondition(Set(QuizAttackStyle.allCases.map(\\.finisherTitle)).count == 6)
precondition(QuizFinisherChoreography.windUp(strength: 5) > QuizFinisherChoreography.windUp(strength: 4))
precondition(QuizFinisherChoreography.shakeAmplitude(strength: 5) > QuizFinisherChoreography.shakeAmplitude(strength: 4))
for strength in 1...5 {
    for index in 0...1000 {
        let progress = Double(index) / 1000
        let offset = QuizFinisherChoreography.cameraOffset(progress: progress, strength: strength)
        let limit = QuizFinisherChoreography.shakeAmplitude(strength: strength)
        precondition(offset.x.isFinite && offset.y.isFinite)
        precondition(abs(offset.x) <= limit && abs(offset.y) <= limit)
        if index == 0 || index == 1000 || strength < 4 {
            precondition(offset.x == 0 && offset.y == 0)
        }
    }
}

// Paused/background hits are consumed; foreground/resume must not replay them.
var playback = QuizEffectPlayback()
precondition(playback.begin(eventID: "hit-1", isEnabled: true))
precondition(!playback.begin(eventID: "hit-1", isEnabled: true))
precondition(!playback.begin(eventID: "hit-2", isEnabled: false))
precondition(!playback.begin(eventID: "hit-2", isEnabled: true))
precondition(playback.begin(eventID: "hit-3", isEnabled: true))
// The killing blow must retain feedback even though the monster has stopped moving.
var battle = BattleFeedbackProbe()
precondition(battle.feedbackEnabled && !battle.idleEnabled)
battle.showHomeModal = true
precondition(!battle.feedbackEnabled)
battle.showHomeModal = false
battle.showExplanationModal = true
precondition(!battle.feedbackEnabled)
print("PASS: hit identity, variants, combo balance, finisher thresholds/timing, bounded camera/reset, pause/resume, killing blow")
"""
# Read the actual controllers' deadlines to catch an early question advance truncating a finisher.
advance_marker = "DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + feedbackDelay)"
advance_callback = declaration(declaration(quiz, "func answerSelectionAction"), advance_marker)
advance_body = advance_callback[advance_callback.index("{") + 1:-1]
production += """
final class MonsterTransitionProbe {
    var isInfiniteMode = false
    var monsterHP = 0
    var showCompletionMessage = false
    var completesOnAdvance = false
    var showMonsterDownImage = true
    var monsterType = 1
    var attackImpact: QuizAttackImpact?
    var otomoSkillActivation: UUID? = UUID()
    let id = UUID()
    var isPresenting = true, hasAnswered = true
    var authManager = BattleFeedbackProbe.Auth()
    var reviewSessionUserID: String? = "player"
    var answerID: UUID? { id }
""" + declaration(quiz, "private func isCurrentAnswer") + """
    func moveToNextQuiz() { showCompletionMessage = completesOnAdvance }
    func advance() {
""" + advance_body + """
    }
}
"""
checks += """
// Replacing the monster recreates its effect view. It must receive no old hit,
// including with explanation display enabled (where the question can stay put).
for streak in [1, 2, 5, 8, 12] {
    let battle = MonsterTransitionProbe()
    let killingBlow = QuizAttackImpact(damage: 72, isBoosted: true, sequence: 2, comboCount: streak)
    battle.attackImpact = killingBlow
    var previousPlayback = QuizEffectPlayback()
    precondition(previousPlayback.begin(eventID: killingBlow.id.uuidString, isEnabled: true))
    battle.advance()
    precondition(battle.monsterType == 2 && !battle.showMonsterDownImage)
    precondition(battle.attackImpact == nil && battle.otomoSkillActivation == nil, "Old attack or skill would replay on the replacement monster")
}
for completes in [false, true] {
    let battle = MonsterTransitionProbe()
    battle.monsterHP = completes ? 0 : 8
    battle.completesOnAdvance = completes
    battle.advance()
    precondition(battle.monsterType == 1, "Living/final monster must not be replaced")
}
print("PASS: replacement monster receives no previous attack; living/final monster stays unchanged")
"""
for filename, initial_delay in [
    ("Quiz/QuizView.swift", "QuizAttackImpact.delay"),
    ("Quiz/StoryQuizView.swift", "QuizAttackImpact.delay"),
    ("Guerrilla/GuerrillaBattleView.swift", "0.5"),
    ("Guerrilla/GuildBossBattleView.swift", "0.5"),
]:
    routine = declaration((ROOT / filename).read_text(), "func answerSelectionAction")
    deadlines = re.findall(r"asyncAfter\(deadline: \.now\(\) \+ ([\d.]+)( \+ feedbackDelay)?\)", routine)
    base, extension = next((base, extension) for base, extension in deadlines if float(base) >= 1.1)
    checks += f"""
for strength in [4, 5] {{
    let windUp = QuizFinisherChoreography.windUp(strength: strength)
    let nextQuestion = {base} + {"windUp" if extension else "0"}
    precondition({initial_delay} + windUp + EffectDurationProbe(strength: strength).value < nextQuestion,
                 "Finisher truncated in {filename}")
}}
"""
with tempfile.TemporaryDirectory() as directory:
    source = Path(directory) / "main.swift"
    executable = Path(directory) / "checks"
    source.write_text(support + production + checks)
    subprocess.run(["/Users/apple/.codex/bin/codex-heavy-task", "--", "swiftc",
                    str(source), "-o", str(executable)], check=True)
    subprocess.run([str(executable)], check=True)
