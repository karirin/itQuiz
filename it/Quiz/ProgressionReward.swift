import Foundation

/// One immutable award, retained on disk until the server has stored its receipt.
struct ProgressionReward: Codable, Equatable, Identifiable {
    let id: String
    let userID: String
    let experience: Int
    let coins: Int
    let items: [InventoryReward]
    let otomoAward: OtomoExperienceAward?
    let dungeon: DungeonRewardSettlement?

    init?(id: String, userID: String, experience: Int, coins: Int, items: [InventoryReward] = [],
          otomoAward: OtomoExperienceAward? = nil, dungeon: DungeonRewardSettlement? = nil) {
        guard !id.isEmpty, id.utf8.count < 760,
              id.rangeOfCharacter(from: CharacterSet(charactersIn: ".#$[]/")) == nil,
              !userID.isEmpty, experience >= 0, coins >= 0,
              items.allSatisfy({ $0.amount > 0 }), otomoAward?.isValid ?? true else { return nil }
        self.id = id; self.userID = userID; self.experience = experience
        self.coins = coins; self.items = items
        self.otomoAward = otomoAward
        self.dungeon = dungeon
    }
}

struct DungeonRewardSettlement: Codable, Equatable {
    enum Kind: String, Codable {
        case victory, defeat, treasure
    }

    let kind: Kind
    let expectedPosition: Int
    let staminaCost: Int
    var rivalID: String? = nil
    var treasureID: Int? = nil
    var consumesCoinBonus = false
    var usesDefeatShield = false
    var isBoss = false
}

enum DungeonRivalRating {
    static let resultsKey = "dungeonRivalPointChanges"

    static func rating(in data: [String: Any]) -> (points: Int, rank: Int) {
        let base = ProgressionRewardMutation.integer(data["rankMatchPoint"], fallback: 100)
        let baseRank = ProgressionRewardMutation.integer(data["rank"], fallback: 1)
        let changes = data[resultsKey] as? [String: Any] ?? [:]
        let points = changes.values.reduce(base) { points, value in
            guard let change = value as? Int, change == 10 || change == -10 else { return points }
            let (total, overflow) = points.addingReportingOverflow(change)
            return overflow ? points : total
        }
        let rankChange = points / 100 - base / 100
        let (rank, overflow) = baseRank.addingReportingOverflow(rankChange)
        return (points, overflow ? max(1, baseRank) : max(1, rank))
    }

    static func updates(battleID: String, userID: String, rivalID: String, victory: Bool) -> [String: Int] {
        guard userID != rivalID, ReviewStorageKey.isValid(userID), ReviewStorageKey.isValid(rivalID),
              ReviewStorageKey.isValid(battleID) else { return [:] }
        let points = victory ? 10 : -10
        return [
            "users/\(userID)/\(resultsKey)/\(battleID)": points,
            "users/\(rivalID)/\(resultsKey)/\(battleID)": -points
        ]
    }
}

struct ProgressionLevelUp: Equatable {
    let id: String
    let previousLevel: Int
    let level: Int
}

struct QuizRewardExperienceChange: Equatable {
    let id: String
    let experience: Int
    let coins: Int
    let previousLevel: Int
    let previousExperience: Int?
    let level: Int
    let currentExperience: Int?
    let previousOtomoExperience: Int?
    let currentOtomoExperience: Int?

    init(reward: ProgressionReward, receipt: [String: Any]) {
        id = reward.id
        experience = reward.experience
        coins = reward.coins
        previousLevel = ProgressionRewardMutation.integer(receipt["previousLevel"], fallback: 1)
        previousExperience = receipt["previousExperience"] as? Int
        level = ProgressionRewardMutation.integer(receipt["level"], fallback: 1)
        currentExperience = receipt["experience"] as? Int
        previousOtomoExperience = (receipt["previousOtomoExperience"] as? Int).map {
            receipt[OtomoProgress.versionKey] as? Int == OtomoProgress.currentVersion
                ? $0 : OtomoProgress.normalizedExperience($0, version: nil)
        }
        currentOtomoExperience = (receipt["otomoExperience"] as? Int).map {
            receipt[OtomoProgress.versionKey] as? Int == OtomoProgress.currentVersion
                ? $0 : OtomoProgress.normalizedExperience($0, version: nil)
        }
    }
}

enum ProgressionRewardOutbox {
    private static let lock = NSLock()
    private static func key(_ userID: String) -> String { "progressionRewards.v1.\(userID)" }

    private static func load(_ userID: String, defaults: UserDefaults) -> [ProgressionReward] {
        guard let data = defaults.data(forKey: key(userID)) else { return [] }
        return (try? JSONDecoder().decode([ProgressionReward].self, from: data)) ?? []
    }

    static func enqueue(_ reward: ProgressionReward, defaults: UserDefaults = .standard) -> Bool {
        lock.lock()
        defer {
            lock.unlock()
            NotificationCenter.default.post(name: Notification.Name("itquiz.learningSyncPending"), object: nil)
            if reward.dungeon != nil {
                NotificationCenter.default.post(name: Notification.Name("itquiz.dungeonSettlementChanged"), object: nil)
            }
        }
        var pending = load(reward.userID, defaults: defaults)
        if let existing = pending.first(where: { $0.id == reward.id }) { return existing == reward }
        pending.append(reward)
        guard let data = try? JSONEncoder().encode(pending) else { return false }
        defaults.set(data, forKey: key(reward.userID))
        return true
    }

    static func pending(userID: String, defaults: UserDefaults = .standard) -> [ProgressionReward] {
        lock.lock(); defer { lock.unlock() }
        return load(userID, defaults: defaults)
    }

    static func acknowledge(_ reward: ProgressionReward, defaults: UserDefaults = .standard) {
        lock.lock()
        defer {
            lock.unlock()
            if reward.dungeon != nil {
                NotificationCenter.default.post(name: Notification.Name("itquiz.dungeonSettlementChanged"), object: nil)
            }
        }
        let pending = load(reward.userID, defaults: defaults).filter { $0 != reward }
        guard let data = try? JSONEncoder().encode(pending) else { return }
        defaults.set(data, forKey: key(reward.userID))
    }
}

/// No notifications, titles, or other side effects inside a retryable transaction.
enum ProgressionRewardMutation {
    static let receiptsKey = "progressionRewardReceipts"

    static func apply(_ reward: ProgressionReward, to value: Any?) -> [String: Any]? {
        guard var data = value as? [String: Any] else { return nil }
        var receipts = data[receiptsKey] as? [String: Any] ?? [:]
        if receipts[reward.id] != nil { return data }
        var level = max(1, integer(data["level"], fallback: 1))
        let previousLevel = level
        let previousExperience = max(0, integer(data["experience"]))
        let (total, xpOverflow) = previousExperience.addingReportingOverflow(reward.experience)
        let (coins, coinOverflow) = max(0, integer(data["userMoney"])).addingReportingOverflow(reward.coins)
        guard !xpOverflow, !coinOverflow else { return nil }
        var experience = total
        while true {
            let (required, overflow) = level.multipliedReportingOverflow(by: 100)
            guard !overflow else { return nil }
            if experience < required { break }
            experience -= required
            level += 1
        }
        data["experience"] = experience
        data["level"] = level
        data["userMoney"] = coins
        if reward.experience > 0 {
            data["userAttack"] = 20 + (level - 1) * 2
            data["userHp"] = 100 + (level - 1) * 10
        }
        for item in reward.items {
            let (count, overflow) = integer(data[item.type.userFieldKey]).addingReportingOverflow(item.amount)
            guard !overflow else { return nil }
            data[item.type.userFieldKey] = count
        }
        var receipt = ["previousLevel": previousLevel, "level": level]
        let isQuizReward = reward.id.hasPrefix("quiz-")
        if isQuizReward {
            receipt["previousExperience"] = previousExperience
            receipt["experience"] = experience
        }
        if let award = reward.otomoAward, award.isValid, var avatars = data["avatars"] as? [String: Any] {
            // Legacy accounts can have multiple rows for one name. All copies share that growth.
            let keys = avatars.keys.filter { (avatars[$0] as? [String: Any])?["name"] as? String == award.name }
            let previous = keys.compactMap { key -> Int? in
                guard let avatar = avatars[key] as? [String: Any] else { return nil }
                return OtomoProgress.normalizedExperience(avatar[OtomoProgress.experienceKey] as? Int ?? 0,
                                                          version: avatar[OtomoProgress.versionKey] as? Int,
                                                          growthExperience: avatar[OtomoProgress.growthExperienceKey] as? Int)
            }.max() ?? 0
            let startingExperience = min(max(0, previous), OtomoProgress.maximumExperience)
            let total = min(OtomoProgress.maximumExperience, startingExperience + award.experience)
            if isQuizReward && !keys.isEmpty {
                receipt["previousOtomoExperience"] = startingExperience
                receipt["otomoExperience"] = total
                receipt[OtomoProgress.versionKey] = OtomoProgress.currentVersion
            }
            for key in keys {
                guard var avatar = avatars[key] as? [String: Any] else { continue }
                avatar[OtomoProgress.experienceKey] = OtomoProgress.legacyExperience(from: total)
                avatar[OtomoProgress.growthExperienceKey] = total
                avatar[OtomoProgress.versionKey] = OtomoProgress.currentVersion
                avatars[key] = avatar
            }
            data["avatars"] = avatars
        }
        receipts[reward.id] = receipt
        data[receiptsKey] = receipts
        return data
    }

    static func integer(_ value: Any?, fallback: Int = 0) -> Int {
        if let number = value as? Int { return number }
        if let string = value as? String, let number = Int(string) { return number }
        return fallback
    }
}

/// A retry after a lost acknowledgement must never move or charge twice.
enum DungeonSettlementMutation {
    static let receiptsKey = "battleSettlementReceipts"

    enum Receipt: Int {
        case applied = 1
        case superseded = 2
    }

    static func initialize(_ value: Any?, maxStamina: Int) -> [String: Any]? {
        var data: [String: Any]
        if value == nil || value is NSNull { data = [:] }
        else if let saved = value as? [String: Any] { data = saved }
        else { return nil }
        if data["position"] == nil { data["position"] = 1 }
        if data["stamina"] == nil { data["stamina"] = maxStamina }
        return data
    }

    static func move(from expectedPosition: Int, staminaCost: Int,
                     finalFloor: Int, in data: inout [String: Any]) -> Bool {
        let position = ProgressionRewardMutation.integer(data["position"], fallback: 0)
        let stamina = ProgressionRewardMutation.integer(data["stamina"], fallback: -1)
        guard (1..<finalFloor).contains(expectedPosition), position == expectedPosition,
              staminaCost >= 0, stamina >= staminaCost else { return false }
        data["position"] = position + 1
        data["stamina"] = stamina - staminaCost
        return true
    }

    static func recoverStamina(by amount: Int, maximum: Int, in data: inout [String: Any]) -> Bool {
        let stamina = ProgressionRewardMutation.integer(data["stamina"], fallback: -1)
        guard (0...maximum).contains(stamina), amount > 0 else { return false }
        data["stamina"] = stamina + min(amount, maximum - stamina)
        return true
    }

    static func recoverElapsedStamina(at now: TimeInterval, interval: TimeInterval,
                                      maximum: Int, in data: inout [String: Any]) -> Bool {
        if let lastActive = data["lastActiveTime"] as? TimeInterval {
            let elapsed = now - lastActive
            guard elapsed.isFinite else { return false }
            guard elapsed >= interval else { return true }
            let amount = Int(min(elapsed / interval, Double(maximum)))
            guard recoverStamina(by: amount, maximum: maximum, in: &data) else { return false }
        }
        data["lastActiveTime"] = now
        return true
    }

    static func apply(id: String, expectedPosition: Int, victory: Bool, staminaCost: Int,
                      finalFloor: Int, to value: Any?) -> [String: Any]? {
        guard var data = value as? [String: Any], staminaCost >= 0,
              (1...finalFloor).contains(expectedPosition) else { return nil }
        var receipts = data[receiptsKey] as? [String: Any] ?? [:]
        if receipts[id] != nil { return data }
        let position = ProgressionRewardMutation.integer(data["position"], fallback: 1)
        let stamina = ProgressionRewardMutation.integer(data["stamina"], fallback: 100)
        // A stale result has no claim on the current tile or its rewards.
        if position != expectedPosition {
            receipts[id] = Receipt.superseded.rawValue
            data[receiptsKey] = receipts
            return data
        }
        guard stamina >= staminaCost else { return nil }
        data["position"] = victory ? min(position + 1, finalFloor) : position
        data["stamina"] = position == finalFloor && victory ? stamina : stamina - staminaCost
        receipts[id] = Receipt.applied.rawValue
        data[receiptsKey] = receipts
        return data
    }
}
