import Foundation

@main
enum OtomoSkillPresentationTests {
  static func event(
    _ skill: OtomoSkill, followup: Int = 0, recovered: Int = 0,
    prevented: Int = 0, shield: Int = 0, survived: Bool = false,
    prepared: Bool = false
  ) -> OtomoSkillActivation {
    .init(
      id: UUID(), skill: skill, step: 4, phase: 1, followup: followup,
      hitCount: skill == .raijin ? 2 : 1, recovered: recovered, prevented: prevented,
      shieldGained: shield, survived: survived, prepared: prepared,
      preparedOnEnemy: prepared && skill.preparesOnEnemy)
  }

  static func main() throws {
    let expected: [(OtomoSkillActivation, Bool, OtomoSkillPresentation.Style)] = [
      (event(.pyonkichi, followup: 27), true, .kick),
      (event(.raijin, followup: 27), true, .lightning),
      (event(.redDragon, followup: 27), true, .fire),
      (event(.necky, prevented: 12), false, .leaves),
      (event(.blueDragon, prevented: 12), false, .ice),
      (event(.ussan, recovered: 8), false, .healing),
      (event(.granshell, shield: 10), false, .shield),
      (event(.chronoa, survived: true), false, .time),
    ]
    for (activation, isEnemy, style) in expected {
      precondition(OtomoSkillPresentation(event: activation, isEnemy: isEnemy).style == style)
    }
    // One resolved event may affect both sides. Neither side may report the other's values.
    let combined = event(.levias, followup: 19, recovered: 7, shield: 5)
    let enemy = OtomoSkillPresentation(event: combined, isEnemy: true)
    let player = OtomoSkillPresentation(event: combined, isEnemy: false)
    precondition(enemy.feedback == "追撃 +19")
    let lesson = OtomoSkillPresentation(event: combined, isEnemy: true, showsFollowupDamage: false)
    precondition(lesson.style == enemy.style && lesson.feedback == "追撃")
    precondition(OtomoSkillPresentation(event: combined, isEnemy: false, showsFollowupDamage: false).feedback == player.feedback)
    precondition(player.feedback.contains("HP +7") && player.feedback.contains("シールド +5"))
    precondition(!player.feedback.contains("追撃"))
    precondition(
      OtomoSkillPresentation(event: event(.holyPhoenix, survived: true), isEnemy: false).style
        == .signature)

    let revived = OtomoSkillPresentation(event: event(.phoenix, recovered: 32, survived: true), isEnemy: false)
    precondition(revived.feedback == "復活 · HP +32")
    let halved = OtomoSkillPresentation(event: event(.scoopMero, prevented: 50, survived: true), isEnemy: false)
    precondition(halved.feedback == "踏みとどまった · 50 軽減")
    precondition(!halved.feedback.contains("HP 1"), "Damage-halving survival does not imply HP 1")
    for skill in OtomoSkill.allCases {
      let pending = OtomoSkillPresentation(
        event: event(skill, prepared: true), isEnemy: skill.preparesOnEnemy)
      precondition(pending.isPreparation && pending.style == .signature)
      precondition(pending.feedback == "準備完了", "Charge must not claim damage or HP changes")
      for activation in [
        event(skill, followup: 17), event(skill, recovered: 9), event(skill, prevented: 6),
        event(skill, shield: 11),
      ] {
        let display = OtomoSkillPresentation(event: activation, isEnemy: activation.followup > 0)
        precondition(!display.feedback.isEmpty && !display.isPreparation)
      }
    }
    for tick in -20...120 {
      let opacity = OtomoSkillPresentation.opacity(progress: Double(tick) / 100)
      precondition(opacity.isFinite && (0...1).contains(opacity))
    }
    precondition(OtomoSkillPresentation.opacity(progress: 0) == 0)
    precondition(OtomoSkillPresentation.opacity(progress: 1) == 0)
    precondition(OtomoSkillPresentation.opacity(progress: 0.42) == 1)
    for width in [0.0, 44, 64, 72, 100, 150, 276, 390, 1024] {
      for isEnemy in [true, false] {
        precondition(
          (0.55...1).contains(OtomoSkillPresentation.scale(availableWidth: width, isEnemy: isEnemy))
        )
      }
    }
    // Numeric feedback may not spill into the enemy HP row, even in a compact stage.
    for size in [44.0, 64, 72, 100, 116, 150, 190, 300] {
      let scale = OtomoSkillPresentation.scale(availableWidth: size, isEnemy: true)
      let offset = OtomoSkillPresentation.enemyVerticalOffset(availableHeight: size, scale: scale)
      precondition(offset.isFinite && offset <= 0)
      precondition(size / 2 + offset + 104 * scale <= size - 4 + 0.0001)
    }
    // Read real controller deadlines: neither a kill nor an enemy lunge may truncate 0.9 s feedback.
    let root = URL(fileURLWithPath: CommandLine.arguments[1])
    for file in ["Quiz/QuizView.swift", "Quiz/StoryQuizView.swift"] {
      let source = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
      let start = source.range(of: "private func activateOtomoAttack()")!.lowerBound
      let ending = source.range(
        of: "\n    private func ", range: source.index(after: start)..<source.endIndex)!.lowerBound
      let manual = String(source[start..<ending])
      precondition(manual.contains(".now() + 1.0)"))
      precondition(
        manual.contains("otomoSkillActivation = nil"),
        "Replacement enemy must not replay the previous skill")
      precondition(1.0 > OtomoSkillPresentation.duration)
      precondition(source.contains(".now() + 1.5)"))
      precondition(0.5 + OtomoSkillPresentation.duration < 1.5)
      precondition(0.15 + OtomoSkillPresentation.duration < 1.2)
    }
    for file in ["Story/AdventureEventSheet.swift", "Story/ChapterMapSheets.swift"] {
      let source = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
      precondition(
        source.contains("otomoSkillActivation == nil ? 0 : OtomoSkillPresentation.duration + 0.1"),
        "Explanation must wait for resolved skill feedback")
    }
    let league = try String(
      contentsOf: root.appendingPathComponent("Ranking/RankedLeagueView.swift"), encoding: .utf8)
    precondition(
      league.contains("skillActivation == nil ? .milliseconds(700) : .milliseconds(1000)"))
    precondition(league.contains("try? await Task.sleep(for: .milliseconds(1000))"))
    print(
      "PASS: 8 approved styles, \(OtomoSkill.allCases.count) companions, preparation vs resolved events, combined effects, opacity/size bounds, kill/lunge/explanation deadlines"
    )
  }
}
