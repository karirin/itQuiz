import Foundation

enum InventoryItemType: String, Codable { case ticket; var userFieldKey: String { "ticket" } }
struct InventoryReward: Codable, Equatable { let type: InventoryItemType; let amount: Int }
enum ReviewStorageKey { static func isValid(_ value: String) -> Bool { !value.isEmpty } }

@main enum OtomoBalanceTests {
    static func main() throws {
        var legacyLevel = 1
        var nextThreshold = 100
        for experience in 0...34_300 {
            while legacyLevel < 50 && experience >= nextThreshold {
                legacyLevel += 1
                nextThreshold += 100 + (legacyLevel - 1) * 25
            }
            let migrated = OtomoProgress.normalizedExperience(experience, version: nil)
            let progress = OtomoProgress(avatar: ["otomoExperience": experience])
            precondition(progress.level == legacyLevel, "legacy level reduced at \(experience)")
            let compatible = OtomoProgress.legacyExperience(from: migrated)
            precondition(OtomoProgress(avatar: ["otomoExperience": compatible]).level == legacyLevel,
                         "old client level changed at \(experience)")
            precondition(migrated == OtomoProgress.normalizedExperience(OtomoProgress.legacyExperience(from: migrated), version: 2, growthExperience: migrated))
            if legacyLevel < 50 {
                let previousThreshold = nextThreshold - (100 + (legacyLevel - 1) * 25)
                let oldFraction = Double(experience - previousThreshold) / Double(100 + (legacyLevel - 1) * 25)
                precondition(abs(progress.fraction - oldFraction) < 0.011)
            }
        }
        precondition(OtomoProgress.requiredExperience(from: 1) == 100)
        precondition(OtomoProgress.requiredExperience(from: 20) == 690)
        precondition(OtomoProgress.requiredExperience(from: 40) == 1720)
        precondition(OtomoProgress.requiredExperience(from: 49) == 2340)
        precondition(OtomoExperienceAward.experience(forCorrectAnswer: true) == 10)
        precondition(OtomoExperienceAward.experience(forCorrectAnswer: false) == 5)

        let name = "ネッキー"
        let legacy = 6_750 // Lv.21, exactly at its original threshold.
        let starting = OtomoProgress.normalizedExperience(legacy, version: nil)
        let reward = ProgressionReward(id: "quiz-migrate", userID: "test", experience: 10, coins: 20,
                                      otomoAward: OtomoExperienceAward(name: name, experience: 10))!
        let user: [String: Any] = ["level": 1, "userMoney": 0, "avatars": [
            "legacy": ["name": name, "otomoExperience": legacy],
            "modern": ["name": name, "otomoExperience": legacy, "otomoExperienceVersion": 2, "otomoGrowthExperience": starting]
        ]]
        let applied = ProgressionRewardMutation.apply(reward, to: user)!
        let avatars = applied["avatars"] as! [String: [String: Any]]
        for avatar in avatars.values {
            precondition(avatar["otomoGrowthExperience"] as? Int == starting + 10)
            precondition(avatar["otomoExperienceVersion"] as? Int == 2)
            precondition(OtomoProgress(avatar: ["otomoExperience": avatar["otomoExperience"]!]).level == OtomoProgress(avatar: avatar).level,
                         "old clients must retain the exact same level")
            precondition(OtomoProgress(avatar: avatar).level == OtomoProgress(avatar: ["otomoExperience": legacy]).level)
        }
        var oldClient = avatars["modern"]!
        oldClient["otomoExperience"] = (oldClient["otomoExperience"] as! Int) + 10
        precondition(OtomoProgress(avatar: oldClient).current > OtomoProgress(avatar: avatars["modern"]).current,
                     "EXP earned by an older client must not disappear")
        let replayed = ProgressionRewardMutation.apply(reward, to: applied)!
        precondition(NSDictionary(dictionary: applied).isEqual(to: replayed), "retry must not migrate or award twice")
        let receipt = (applied[ProgressionRewardMutation.receiptsKey] as! [String: [String: Any]])[reward.id]!
        let change = QuizRewardExperienceChange(reward: reward, receipt: receipt)
        precondition(change.currentOtomoExperience! - change.previousOtomoExperience! == 10)

        let low = MonsterDifficulty(userLevel: 1, companionLevel: 1, companionAttack: 20, companionHP: 30)
        let high = MonsterDifficulty(userLevel: 41, companionLevel: 31, companionAttack: 100, companionHP: 130)
        let ordinary = low.stats(hp: 80, attack: 10, experience: 20, coins: 10)
        let trained = high.stats(hp: 80, attack: 10, experience: 20, coins: 10)
        precondition(ordinary.hp >= low.referenceAttack * 3)
        precondition(trained.hp >= high.referenceAttack * 3)
        precondition(trained.hp > ordinary.hp && trained.attack > ordinary.attack)
        precondition(trained.experience > ordinary.experience && trained.coins > ordinary.coins)
        precondition(MonsterDifficulty(userLevel: 49, companionLevel: 39, companionAttack: 100, companionHP: 130) == high,
                     "growth within a band must retain its advantage")
        precondition(high.stats(hp: 80, attack: 0, experience: 0, coins: 0).coins == 0)
        precondition(high.stats(hp: 3000, attack: 300, experience: 300, coins: 300).hp >= 3000)

        // A new story encounter snapshots its difficulty and reward across saves/retries.
        var story = AdventureProgress()
        _ = story.updatePlayerStats(AdventurePlayerStats(level: 41, companionName: name,
                                     companionHP: 208, companionAttack: 160, companionLevel: 31))
        // Find a reachable battle through production movement rules.
        for id in [1, 21, 22] { precondition(story.arrive(at: id)) }
        let question = AdventureQuestion(id: "balance", question: "RAMは？", choices: ["一時記憶", "印刷"],
                                         correctAnswerIndex: 0, explanation: "一時記憶です。")
        if story.currentNode.isBattle {
            precondition(story.startBattle(questions: [question]))
            let snapshot = story.battle!
            precondition(snapshot.levelStats != nil && snapshot.enemyHP > 160)
            let resumed = try JSONDecoder().decode(AdventureProgress.self, from: JSONEncoder().encode(story))
            precondition(resumed.battle == snapshot)
            precondition(!story.updatePlayerStats(AdventurePlayerStats(level: 99)))
            precondition(story.startBattle(questions: [question]) && story.battle == snapshot)
            while story.battle != nil {
                _ = story.answer(0)
                _ = story.advanceBattle()
            }
            precondition(story.rewardCoins(for: snapshot.nodeID) == snapshot.levelStats!.coins)
            precondition(story.rewardExperience(for: snapshot.nodeID) == snapshot.levelStats!.experience)
        } else { preconditionFailure("fixture must reach a battle") }
        print("Otomo balance: all 34,301 legacy EXP values preserve levels; migration, retry, scaling and story snapshots passed")
    }
}
