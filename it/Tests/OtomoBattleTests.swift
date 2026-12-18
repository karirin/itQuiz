import Foundation

@main
enum OtomoBattleTests {
    static func main() throws {
        try restoresTheExactBattle()
        checkIncomingAndRecovery()
        checkChainedAndTargetedAttacks()
        try checkManualSkillCharges()
        checkSingleEnemyAndMultipleEnemies()
        try checkStoryBattleEntryPoints()
        checkEverySkillCanAffectASingleEnemyBattle()
        print("OtomoBattleTests passed (152 skills)")
    }

    static func turn(_ hp: Int = 200, enemy: Int = 300, enemyMax: Int = 300, id: Int = 1) -> OtomoBattleTurn {
        OtomoBattleTurn(hp: hp, maxHP: 200, attack: 40, enemyHP: enemy, enemyMaxHP: enemyMax, enemyID: id)
    }

    static func restoresTheExactBattle() throws {
        var battle = OtomoBattle(skill: .tama, maxHP: 200)
        precondition(battle.shield == 24 && battle.activation?.shieldGained == 24)
        let first = battle.miss(turn(), damage: 18)
        precondition(first.hp == 200 && battle.shield == 6 && battle.lastIncoming == 0)
        let data = try JSONEncoder().encode(battle)
        var restored = try JSONDecoder().decode(OtomoBattle.self, from: data)
        precondition(restored == battle)
        let second = restored.miss(turn(), damage: 10)
        precondition(second.hp == 196 && restored.shield == 0)
        let recovery = restored.correct(turn(196), damage: 40)
        precondition(recovery.hp == 200 && recovery.recovered == 4 && restored.activation?.recovered == 4)

        let question = AdventureQuestion(id: "otomo", question: "RAMの役割は？",
                                         choices: ["保存", "印刷"], correctAnswerIndex: 0, explanation: "一時保存します。")
        let oldBattle = AdventureBattle(nodeID: 3, questions: [question], enemyHP: 100)
        let oldData = try JSONEncoder().encode(oldBattle)
        var oldRestored = try JSONDecoder().decode(AdventureBattle.self, from: oldData)
        precondition(oldRestored.otomo == nil)
        var hp = 200
        oldRestored.resolveAnswer(correct: false, playerHP: &hp, maximumHP: 200, playerAttack: 40)
        precondition(hp == 180)
    }

    static func checkIncomingAndRecovery() {
        var necky = OtomoBattle(skill: .necky, maxHP: 200)
        let timeout = necky.miss(turn(), damage: 20, timedOut: true)
        precondition(timeout.hp == 180 && necky.activation == nil)
        let firstWrong = necky.miss(turn(180), damage: 20)
        precondition(firstWrong.hp == 170 && necky.activation?.prevented == 10)
        precondition(necky.miss(turn(170), damage: 20).hp == 150 && necky.activation == nil)

        var witch = OtomoBattle(skill: .witchNecky, maxHP: 200)
        _ = witch.correct(turn(), damage: 40)
        _ = witch.correct(turn(enemy: 260), damage: 40)
        precondition(witch.activation?.prepared == true)
        precondition(witch.miss(turn(enemy: 220), damage: 80).hp == 200)
        precondition(witch.activation?.prevented == 80)
        precondition(witch.miss(turn(enemy: 220), damage: 80).hp == 120)

        var chronoa = OtomoBattle(skill: .chronoa, maxHP: 200)
        let survival = chronoa.miss(turn(65), damage: 80)
        precondition(survival.hp == 1 && survival.survived)
        let restore = chronoa.correct(turn(1), damage: 40)
        precondition(restore.hp == 41 && restore.recovered == 40)
        precondition(chronoa.miss(turn(41), damage: 80).hp == 0)

        var genbu = OtomoBattle(skill: .genbu, maxHP: 200)
        for _ in 0..<4 { _ = genbu.correct(turn(), damage: 40) }
        precondition(genbu.miss(turn(), damage: 35).incoming == 15)
        precondition(genbu.miss(turn(185), damage: 35).incoming == 35)
    }

    static func checkChainedAndTargetedAttacks() {
        var pyon = OtomoBattle(skill: .pyonkichi, maxHP: 200)
        _ = pyon.correct(turn(), damage: 80)
        _ = pyon.correct(turn(enemy: 220), damage: 80)
        _ = pyon.miss(turn(enemy: 140), damage: 20, timedOut: true)
        for _ in 0..<2 {
            precondition(pyon.correct(turn(enemy: 1000, enemyMax: 1000), damage: 80).followup == 0)
        }
        let followup = pyon.correct(turn(enemy: 200), damage: 80)
        precondition(followup.followup == 18 && followup.enemyHP == 102)

        var red = OtomoBattle(skill: .redDragon, maxHP: 200, singleEnemy: false)
        for _ in 0..<4 { _ = red.correct(turn(), damage: 40) }
        precondition(red.activation?.prepared == true)
        precondition(red.correct(turn(id: 2), damage: 40).followup == 0)

        var raijin = OtomoBattle(skill: .raijin, maxHP: 200)
        for _ in 0..<4 { _ = raijin.correct(turn(), damage: 40) }
        precondition(raijin.activation?.hitCount == 2 && raijin.activation?.followup == 24)
    }

    static func checkSingleEnemyAndMultipleEnemies() {
        var single = OtomoBattle(skill: .mitchy, maxHP: 200)
        precondition(single.correct(turn(enemy: 170), damage: 40).prepared)
        precondition(single.correct(turn(enemy: 130), damage: 40).followup == 16)
        precondition(single.correct(turn(enemy: 74), damage: 40).followup == 0)

        var waves = OtomoBattle(skill: .mitchy, maxHP: 200, singleEnemy: false)
        precondition(!waves.correct(turn(enemy: 170), damage: 40).prepared)
        precondition(waves.correct(turn(enemy: 35), damage: 40).prepared)
        precondition(waves.correct(turn(id: 2), damage: 40).followup == 16)

        var koharu = OtomoBattle(skill: .koharu, maxHP: 200)
        _ = koharu.correct(turn(150, enemy: 160), damage: 40)
        let finish = koharu.correct(turn(150, enemy: 35), damage: 40)
        precondition(finish.recovered == 20)
        var interrupted = OtomoBattle(skill: .koharu, maxHP: 200)
        _ = interrupted.correct(turn(150, enemy: 160), damage: 40)
        _ = interrupted.miss(turn(150, enemy: 120), damage: 20, timedOut: true)
        precondition(interrupted.correct(turn(130, enemy: 35), damage: 40).recovered == 0)
    }

    static func checkManualSkillCharges() throws {
        var pyon = OtomoBattle(skill: .pyonkichi, maxHP: 200, singleEnemy: false)
        precondition(pyon.useChargedAttack(turn()) == nil)
        _ = pyon.correct(turn(), damage: 40, storesSkillCharge: true)
        precondition(pyon.attackGaugeProgress == 1.0 / 3)
        _ = pyon.miss(turn(), damage: 20, timedOut: true)
        precondition(pyon.attackGaugeProgress == 0)
        for _ in 0..<2 { _ = pyon.correct(turn(), damage: 40, storesSkillCharge: true) }
        // Even a normal killing blow can fill the gauge for the next wave.
        let killingAnswer = pyon.correct(turn(enemy: 35), damage: 40, storesSkillCharge: true)
        precondition(killingAnswer.followup == 0 && killingAnswer.enemyHP == 0)
        precondition(pyon.canUseChargedAttack && pyon.attackGaugeProgress == 1)
        for _ in 0..<3 { _ = pyon.correct(turn(id: 2), damage: 40, storesSkillCharge: true) }
        let data = try JSONEncoder().encode(pyon)
        var restored = try JSONDecoder().decode(OtomoBattle.self, from: data)
        precondition(restored.useChargedAttack(turn(0, id: 2)) == nil && restored.canUseChargedAttack)
        let attack = restored.useChargedAttack(turn(enemy: 100, id: 2))
        precondition(attack?.enemyHP == 82 && attack?.followup == 18 && attack?.hitCount == 1)
        precondition(!restored.canUseChargedAttack && restored.useChargedAttack(turn(id: 2)) == nil)
        // Using a skill doesn't count as a correct answer or extend the streak.
        _ = restored.correct(turn(id: 2), damage: 40, storesSkillCharge: true)
        precondition(restored.attackGaugeProgress == 1.0 / 3)

        var del = OtomoBattle(skill: .heroDel, maxHP: 200)
        for _ in 0..<4 { _ = del.correct(turn(), damage: 40, storesSkillCharge: true) }
        precondition(del.canUseChargedAttack && del.shield == 12 && del.activation?.shieldGained == 12)

        var tenka = OtomoBattle(skill: .tenka, maxHP: 200)
        for _ in 0..<6 { _ = tenka.correct(turn(150), damage: 40, storesSkillCharge: true) }
        let finish = tenka.useChargedAttack(turn(150, enemy: 25))
        precondition(finish?.enemyHP == 0 && finish?.hp == 160 && finish?.followup == 25)
    }

    static func checkStoryBattleEntryPoints() throws {
        let question = AdventureQuestion(id: "otomo-story", question: "RAMの役割は？",
                                         choices: ["保存", "印刷"], correctAnswerIndex: 0, explanation: "一時保存します。")
        let stats = AdventurePlayerStats(level: 1, companionName: "ネッキー", companionHP: 20, companionAttack: 10)
        var forest = AdventureProgress()
        precondition(forest.updatePlayerStats(stats))
        precondition(forest.arrive(at: 1) && forest.arrive(at: 21) && forest.arrive(at: 22))
        precondition(forest.startBattle(questions: [question]))
        let forestAttack = forest.battle!.attack
        precondition(forest.answer(1) == false && forest.hp == 120 - forestAttack / 2)
        precondition(forest.battle?.otomo?.activation?.skill == .necky)
        var restored = try JSONDecoder().decode(AdventureProgress.self, from: JSONEncoder().encode(forest))
        precondition(restored == forest && restored.answer(1) == nil)
        precondition(restored.advanceBattle() == .question)
        precondition(restored.answer(1) == false && restored.hp == 120 - forestAttack / 2 - forestAttack)

        var laterChapter = ChapterMapProgress(chapterID: 2)
        precondition(laterChapter.updatePlayerStats(stats))
        precondition(laterChapter.arrive(at: 1) && laterChapter.arrive(at: 2))
        precondition(laterChapter.startBattle(questions: [question]))
        let chapterAttack = laterChapter.battle!.attack
        precondition(laterChapter.answer(1) == false && laterChapter.hp == 120 - chapterAttack / 2)
        precondition(laterChapter.battle?.otomo?.activation?.skill == .necky)
    }

    static func checkEverySkillCanAffectASingleEnemyBattle() {
        enum Answer { case correct, wrong }
        let patterns: [[Answer]] = [
            [.correct], [.wrong, .correct], [.wrong, .correct, .correct, .correct, .correct, .correct],
            [.correct, .wrong, .correct, .correct, .correct, .correct, .correct, .correct],
            [.correct, .correct, .wrong, .wrong, .correct, .correct, .correct, .correct],
            [.correct, .correct, .correct, .correct, .correct, .wrong, .correct, .correct],
            [.wrong, .correct, .correct, .correct, .wrong, .correct, .correct, .correct, .correct, .correct],
        ]

        func activates(_ skill: OtomoSkill) -> Bool {
            for pattern in patterns {
                for startingHP in [70, 120, 190, 200] {
                    for enemyMax in [100, 170, 230, 300, 470, 820] {
                        for enemyAttack in [15, 50, 120, 260] {
                            var state = OtomoBattle(skill: skill, maxHP: 200)
                            if state.activation?.hasPlayerEffect == true { return true }
                            var hp = startingHP
                            var enemyHP = enemyMax
                            for index in 0..<18 {
                                let input = turn(hp, enemy: enemyHP, enemyMax: enemyMax)
                                let result = pattern[index % pattern.count] == .correct
                                    ? state.correct(input, damage: 40)
                                    : state.miss(input, damage: enemyAttack)
                                if let activation = state.activation, activation.followup > 0 || activation.hasPlayerEffect {
                                    return true
                                }
                                hp = result.hp
                                enemyHP = result.enemyHP
                                if hp == 0 || enemyHP == 0 { break }
                            }
                        }
                    }
                }
            }
            return false
        }

        let skills = OtomoSkill.allCases
        precondition(skills.count == 152)
        precondition(Set(skills.map { $0.details.title }).count == 152)
        let visuals = skills.map { $0.details.visual }
        precondition(Set(visuals.map { "\($0.symbol):\($0.motion.rawValue)" }).count == 152)
        let inactive = skills.filter { !activates($0) }
        precondition(inactive.isEmpty, "No applied effect was observed for \(inactive)")
    }
}
