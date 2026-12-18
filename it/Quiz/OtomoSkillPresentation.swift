import Foundation

/// Presentation data is derived from the resolved battle event, never a preview fixture.
struct OtomoSkillPresentation {
  enum Style { case kick, lightning, fire, leaves, ice, healing, shield, time, signature }

  static let duration = 0.9
  let event: OtomoSkillActivation
  let isEnemy: Bool
  var showsFollowupDamage = true

  var isPreparation: Bool {
    event.prepared && event.followup == 0 && !event.hasPlayerEffect
  }

  var style: Style {
    // Charging a skill must not look like damage, healing, or a new shield.
    if isPreparation { return .signature }
    if !isEnemy {
      if event.survived { return event.skill == .chronoa ? .time : .signature }
      if event.shieldGained > 0 { return .shield }
      if event.recovered > 0 { return .healing }
      if event.skill == .necky { return .leaves }
      if event.skill == .blueDragon { return .ice }
      return .signature
    }
    switch event.skill {
    case .pyonkichi: return .kick
    case .raijin: return .lightning
    case .redDragon: return .fire
    default:
      let symbol = event.skill.details.visual.symbol
      if symbol.contains("bolt") { return .lightning }
      if symbol.contains("flame") { return .fire }
      if symbol.contains("snowflake") { return .ice }
      return .signature
    }
  }

  var feedback: String {
    if isEnemy, event.followup > 0, !showsFollowupDamage { return "追撃" }
    if isEnemy { return event.followup > 0 ? "追撃 +\(event.followup)" : "準備完了" }
    var values: [String] = []
    if event.survived {
      if event.skill == .chronoa { values.append("HP 1で耐えた") }
      else if event.skill == .phoenix || event.skill == .sakuraPhoenix { values.append("復活") }
      else { values.append("踏みとどまった") }
    }
    if event.prevented > 0 { values.append("\(event.prevented) 軽減") }
    if event.recovered > 0 { values.append("HP +\(event.recovered)") }
    if event.shieldGained > 0 { values.append("シールド +\(event.shieldGained)") }
    return values.isEmpty ? "準備完了" : values.joined(separator: " · ")
  }

  static func opacity(progress: Double) -> Double {
    let p = min(1, max(0, progress))
    return min(1, p / 0.08) * min(1, max(0, (1 - p) / 0.28))
  }

  static func scale(availableWidth: Double, isEnemy: Bool) -> Double {
    let denominator = isEnemy ? 150.0 : 276.0
    return min(1, max(0.55, availableWidth / denominator))
  }

  /// Keep the lower feedback capsule above the HP row immediately below the enemy.
  static func enemyVerticalOffset(availableHeight: Double, scale: Double) -> Double {
    -max(0, 104 * scale - max(0, availableHeight) / 2 + 4)
  }
}
