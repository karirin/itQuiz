import Foundation

struct OtomoProgress: Equatable {
    static let maximumLevel = 50
    static let maximumExperience = (1..<maximumLevel).reduce(0) { $0 + requiredExperience(from: $1) }
    static let experienceKey = "otomoExperience"
    static let versionKey = "otomoExperienceVersion"
    static let growthExperienceKey = "otomoGrowthExperience"
    static let currentVersion = 2

    let level: Int
    let current: Int
    let required: Int

    init(experience: Int) {
        var remaining = max(0, experience)
        var level = 1
        while level < Self.maximumLevel, remaining >= Self.requiredExperience(from: level) {
            remaining -= Self.requiredExperience(from: level)
            level += 1
        }
        self.level = level
        current = level == Self.maximumLevel ? 0 : remaining
        required = level == Self.maximumLevel ? 0 : Self.requiredExperience(from: level)
    }

    init(avatar: [String: Any]?) {
        self.init(experience: Self.normalizedExperience(avatar?[Self.experienceKey] as? Int ?? 0,
                                                     version: avatar?[Self.versionKey] as? Int,
                                                     growthExperience: avatar?[Self.growthExperienceKey] as? Int))
    }

    static func requiredExperience(from level: Int) -> Int {
        let level = min(maximumLevel, max(1, level))
        let base = 100 + (level - 1) * 25
        // Keep the first ten levels approachable; increase costs gradually to 1.8x.
        return Int((Double(base) * (1 + Double((level - 1) / 10) * 0.2)).rounded())
    }

    /// Unversioned rows use the original table. Preserve both level and gauge progress.
    static func normalizedExperience(_ experience: Int, version: Int?, growthExperience: Int? = nil) -> Int {
        let legacy = convertedLegacyExperience(experience)
        guard version == currentVersion, let growthExperience else { return legacy }
        // Older clients can still earn EXP in the compatible field. Retain those gains.
        return max(legacy, min(max(0, growthExperience), maximumExperience))
    }

    private static func convertedLegacyExperience(_ experience: Int) -> Int {
        var remaining = max(0, experience)
        var total = 0
        for level in 1..<maximumLevel {
            let oldCost = 100 + (level - 1) * 25
            let cost = requiredExperience(from: level)
            if remaining < oldCost {
                return total + Int((Double(remaining) * Double(cost) / Double(oldCost)).rounded(.down))
            }
            remaining -= oldCost
            total += cost
        }
        return maximumExperience
    }

    /// Keep the original field in coordinates understood by older apps and the league.
    static func legacyExperience(from experience: Int) -> Int {
        var remaining = min(max(0, experience), maximumExperience)
        var total = 0
        for level in 1..<maximumLevel {
            let cost = requiredExperience(from: level)
            let oldCost = 100 + (level - 1) * 25
            if remaining < cost {
                return total + Int((Double(remaining) * Double(oldCost) / Double(cost)).rounded(.down))
            }
            remaining -= cost
            total += oldCost
        }
        return total
    }

    var fraction: Double { required == 0 ? 1 : Double(current) / Double(required) }
    var remaining: Int { required - current }

    func stat(_ base: Int) -> Int {
        guard level > 1 else { return base }
        let scaled = (Double(base) * (1 + Double(level - 1) * 0.02)).rounded()
        return Int(exactly: scaled) ?? (base < 0 ? Int.min : Int.max)
    }
}

struct OtomoExperienceAward: Codable, Equatable {
    let name: String
    let experience: Int

    init?(name: String?, experience: Int) {
        guard let name, !name.isEmpty, experience > 0 else { return nil }
        self.name = name
        self.experience = min(experience, OtomoProgress.maximumExperience)
    }

    var isValid: Bool {
        !name.isEmpty && (1...OtomoProgress.maximumExperience).contains(experience)
    }

    static func experience(forCorrectAnswer correct: Bool) -> Int { correct ? 10 : 5 }
}

/// Saved with a story encounter so resuming or retrying settlement uses the same award ID.
struct OtomoBattleGrowth: Codable, Equatable {
    let id: UUID
    let name: String
    private(set) var experience = 0

    init(name: String) {
        self.id = UUID()
        self.name = name
    }

    mutating func recordAnswer(correct: Bool) {
        let maximum = OtomoProgress.maximumExperience
        experience = min(maximum, min(maximum, max(0, experience))
                         + OtomoExperienceAward.experience(forCorrectAnswer: correct))
    }

    var award: OtomoExperienceAward? { OtomoExperienceAward(name: name, experience: experience) }
}

/// Immutable difficulty snapshot. Reuse it until the learning set/battle ends.
struct MonsterDifficulty: Codable, Equatable {
    let level: Int
    let referenceAttack: Int
    let referenceHP: Int

    init(userLevel: Int, companionLevel: Int, companionAttack: Int, companionHP: Int) {
        let userBand = (min(9999, max(1, userLevel)) - 1) / 10
        let companionBand = (min(50, max(1, companionLevel)) - 1) / 10
        level = 1 + userBand * 10 + companionBand * 2
        // Growth within each band still makes battles easier. Equipment strength matters
        // so a rare companion cannot clear a whole learning set in two answers.
        let growth = 1 + Double(companionBand * 10) * 0.02
        referenceAttack = 20 + userBand * 20 + Int((Double(min(100_000, max(0, companionAttack))) * growth).rounded())
        referenceHP = 100 + userBand * 100 + Int((Double(min(100_000, max(0, companionHP))) * growth).rounded())
    }

    func stats(hp: Int, attack: Int, experience: Int, coins: Int) -> MonsterLevelStats {
        let baseHP = min(10_000_000, max(1, hp))
        let strength = 1 + Double(level - 1) * 0.025
        let answers = baseHP <= 100 ? 3 : baseHP <= 160 ? 4 : min(8, max(5, (baseHP + 79) / 80))
        let scaledHP = max(Int((Double(baseHP) * strength).rounded()), referenceAttack * answers)
        let scaledAttack = attack <= 0 ? 0 : max(attack, min(max(referenceHP / 10,
            Int((Double(max(0, attack)) * (1 + Double(level - 1) * 0.01)).rounded())), max(1, referenceHP / 5)))
        // HP +100% gives rewards +50%. Companion EXP stays tied to answered questions.
        let rewardMultiplier = 1 + (Double(scaledHP) / Double(baseHP) - 1) * 0.5
        return MonsterLevelStats(level: level, hp: scaledHP, attack: scaledAttack,
                                 experience: Self.reward(experience, multiplier: rewardMultiplier),
                                 coins: Self.reward(coins, multiplier: rewardMultiplier))
    }

    private static func reward(_ base: Int, multiplier: Double) -> Int {
        Int(min(50_000_000, (Double(min(10_000_000, max(0, base))) * multiplier).rounded()))
    }
}

struct MonsterLevelStats: Codable, Equatable {
    let level: Int
    let hp: Int
    let attack: Int
    let experience: Int
    let coins: Int
}
