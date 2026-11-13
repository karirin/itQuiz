import Foundation

/// One immutable award, retained on disk until the server has stored its receipt.
struct ProgressionReward: Codable, Equatable, Identifiable {
    let id: String
    let userID: String
    let experience: Int
    let coins: Int
    let items: [InventoryReward]
    let otomoAward: OtomoExperienceAward?

    init?(id: String, userID: String, experience: Int, coins: Int, items: [InventoryReward] = [],
          otomoAward: OtomoExperienceAward? = nil) {
        guard !id.isEmpty, id.utf8.count < 760,
              id.rangeOfCharacter(from: CharacterSet(charactersIn: ".#$[]/")) == nil,
              !userID.isEmpty, experience >= 0, coins >= 0,
              items.allSatisfy({ $0.amount > 0 }), otomoAward?.isValid ?? true else { return nil }
        self.id = id; self.userID = userID; self.experience = experience
        self.coins = coins; self.items = items
        self.otomoAward = otomoAward
    }
}

struct ProgressionLevelUp: Equatable {
    let id: String
    let previousLevel: Int
    let level: Int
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
        lock.lock(); defer { lock.unlock() }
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
        let (total, xpOverflow) = max(0, integer(data["experience"])).addingReportingOverflow(reward.experience)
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
        if let award = reward.otomoAward, award.isValid, var avatars = data["avatars"] as? [String: Any] {
            // Legacy accounts can have multiple rows for one name. All copies share that growth.
            let keys = avatars.keys.filter { (avatars[$0] as? [String: Any])?["name"] as? String == award.name }
            let previous = keys.compactMap { (avatars[$0] as? [String: Any])?[OtomoProgress.experienceKey] as? Int }.max() ?? 0
            let total = min(OtomoProgress.maximumExperience,
                            min(max(0, previous), OtomoProgress.maximumExperience) + award.experience)
            for key in keys {
                guard var avatar = avatars[key] as? [String: Any] else { continue }
                avatar[OtomoProgress.experienceKey] = total
                avatars[key] = avatar
            }
            data["avatars"] = avatars
        }
        receipts[reward.id] = ["previousLevel": previousLevel, "level": level]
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
        var receipts = data["battleSettlementReceipts"] as? [String: Any] ?? [:]
        if receipts[id] != nil { return data }
        let position = ProgressionRewardMutation.integer(data["position"], fallback: 1)
        let stamina = ProgressionRewardMutation.integer(data["stamina"], fallback: 100)
        // A different battle has already advanced this tile. Preserve its progress.
        if position > expectedPosition {
            receipts[id] = 1
            data["battleSettlementReceipts"] = receipts
            return data
        }
        guard position == expectedPosition, stamina >= staminaCost else { return nil }
        data["position"] = victory ? min(position + 1, finalFloor) : position
        data["stamina"] = position == finalFloor && victory ? stamina : stamina - staminaCost
        receipts[id] = 1
        data["battleSettlementReceipts"] = receipts
        return data
    }
}
