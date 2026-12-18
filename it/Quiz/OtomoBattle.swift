import Foundation

struct OtomoBattleTurn {
    let hp: Int
    let maxHP: Int
    let attack: Int
    let enemyHP: Int
    let enemyMaxHP: Int
    let enemyID: Int
}

struct OtomoSkillActivation: Codable, Equatable, Identifiable {
    let id: UUID
    let skill: OtomoSkill
    let step: Int
    let phase: Int
    let followup: Int
    let hitCount: Int
    let recovered: Int
    let prevented: Int
    let shieldGained: Int
    let survived: Bool
    let prepared: Bool
    let preparedOnEnemy: Bool

    var hasPlayerEffect: Bool { recovered > 0 || prevented > 0 || shieldGained > 0 || survived }
}

struct OtomoBattleOutcome {
    var hp: Int
    var enemyHP: Int
    var incoming = 0
    var followup = 0
    var hitCount = 0
    var recovered = 0
    var prevented = 0
    var shieldGained = 0
    var survived = false
    var prepared = false
    var storesSkillCharge = false
    var chargedAttack: OtomoChargedAttack?

    mutating func strike(_ damage: Int, hits: Int = 1) {
        guard damage > 0 else { return }
        if storesSkillCharge {
            if chargedAttack == nil { chargedAttack = OtomoChargedAttack() }
            chargedAttack?.damage += damage
            chargedAttack?.hitCount += hits
            return
        }
        let applied = min(enemyHP, damage)
        guard applied > 0 else { return }
        followup += applied
        hitCount += hits
        enemyHP -= applied
    }

    mutating func healOnSkillDefeat(_ amount: Int, maxHP: Int) {
        if storesSkillCharge {
            chargedAttack?.healingOnDefeat = amount
        } else if enemyHP == 0 {
            heal(amount, maxHP: maxHP)
        }
    }

    mutating func heal(_ amount: Int, maxHP: Int) {
        guard hp > 0 else { return }
        let applied = min(max(0, maxHP - hp), amount)
        hp += applied
        recovered += applied
    }

    func activation(for skill: OtomoSkill, step: Int, phase: Int = 0) -> OtomoSkillActivation? {
        guard followup > 0 || recovered > 0 || prevented > 0 || shieldGained > 0 || survived || prepared else { return nil }
        return OtomoSkillActivation(id: UUID(), skill: skill, step: step, phase: phase, followup: followup, hitCount: hitCount,
                                    recovered: recovered, prevented: prevented, shieldGained: shieldGained,
                                    survived: survived, prepared: prepared, preparedOnEnemy: prepared && skill.preparesOnEnemy)
    }
}

struct OtomoChargedAttack: Codable, Equatable {
    var damage = 0
    var hitCount = 0
    var healingOnDefeat = 0
    var phase = 0
}

/// A snapshot of the selected companion and its counters for one battle.
/// Story saves include this value with the HP and the accepted answer.
struct OtomoBattle: Codable, Equatable {
    let skill: OtomoSkill
    let singleEnemy: Bool

    private(set) var shield = 0
    private(set) var activation: OtomoSkillActivation?
    private(set) var lastIncoming: Int?
    private var questionCount = 0
    private var answerCount = 0
    private var correctCount = 0
    private var streak = 0
    private var wrongStreak = 0
    private var recoveryChain = false
    private var firstQuestionCorrect = false
    private var previousDamage = 0
    private var enemyID: Int?
    private var enemyNumber = 0
    private var enemyCorrect = 0
    private var enemyStreak = 0
    private var enemyHits = 0
    private var incomingHits = 0
    private var lowEnemyCorrect = 0
    private var usedOnEnemy = false
    private var lastMilestone: Int?
    private var clearedWithoutMiss = 0
    private var uses = 0
    private var armed = false
    private var charges = 0
    private var guardPercent = 0
    private var guardHits = 0
    private var immediateQuestion: Int?
    private var storedHP = 0
    private var accumulatedDamage = 0
    // Optional so battle snapshots saved before manual attacks still decode.
    private var chargedAttack: OtomoChargedAttack?

    var canUseChargedAttack: Bool { chargedAttack != nil }

    var attackGaugeProgress: Double? {
        if canUseChargedAttack { return 1 }
        switch skill {
        case .pyonkichi, .heroDel, .raijin, .seiryu, .gateSeiryu, .nightmareDel, .lumina, .auroria, .ether,
             .ghostPyonkichi, .mechaMouse, .rainbowDragon, .mamemaru, .moonRainbow, .fukuten,
             .shinryushi, .holyShinryushi, .astra, .festivalRaijin, .ashura, .levias, .tenka:
            guard let interval = periodicTrigger else { return nil }
            let count = interval.consecutive ? streak : correctCount
            return Double(count % interval.count) / Double(interval.count)
        default: return nil
        }
    }

    init(skill: OtomoSkill, maxHP: Int, singleEnemy: Bool = true) {
        self.skill = skill
        self.singleEnemy = singleEnemy
        var result = OtomoBattleOutcome(hp: maxHP, enemyHP: 0)
        switch skill {
        case .tama: grantShield(percent(maxHP, 12), result: &result)
        case .mechaBear: grantShield(percent(maxHP, 15), result: &result)
        case .fujin: prepareGuard(40, result: &result)
        default: break
        }
        activation = result.activation(for: skill, step: 0)
    }

    var progressHint: String? {
        guard charges == 0, guardHits == 0, immediateQuestion == nil,
              let interval = periodicTrigger else { return nil }
        let count = interval.consecutive ? streak : correctCount
        return "あと\(interval.count - count % interval.count)問\(interval.consecutive ? "連続" : "")正解"
    }

    private var periodicTrigger: (count: Int, consecutive: Bool)? {
        switch skill {
        case .kagerou: return (2, true)
        case .pyonkichi, .abyss, .oniRaijin, .flora, .ghostPyonkichi, .auroria: return (3, true)
        case .heroDel, .raijin, .nightmareDel, .lumina: return (4, true)
        case .seiryu, .gateSeiryu, .ether: return (5, true)
        case .mechaMouse: return (2, false)
        case .ussan, .rainbowDragon, .mamemaru, .blackCatUssan, .moonRainbow, .cookie: return (3, false)
        case .redDragon, .blueDragon, .fukuten, .shinryushi, .genbu, .sakuran, .holyShinryushi, .ciel, .astra: return (4, false)
        case .amaterasu, .granshell, .festivalRaijin: return (5, false)
        case .ashura, .levias, .tenka: return (6, false)
        default: return nil
        }
    }

    mutating func correct(_ turn: OtomoBattleTurn, damage: Int, storesSkillCharge: Bool = false) -> OtomoBattleOutcome {
        selectEnemy(turn.enemyID)
        questionCount += 1
        answerCount += 1
        correctCount += 1
        streak += 1
        enemyCorrect += 1
        enemyStreak += 1
        if questionCount == 1 { firstQuestionCorrect = true }
        let afterWrong = wrongStreak > 0
        wrongStreak = 0
        var result = OtomoBattleOutcome(hp: turn.hp, enemyHP: max(0, turn.enemyHP - damage),
                                        storesSkillCharge: storesSkillCharge)
        applyQueuedAttack(turn, result: &result)
        applyCorrectSkill(turn, afterWrong: afterWrong, result: &result)
        applyMilestones(turn, result: &result)
        if chargedAttack == nil, var newCharge = result.chargedAttack {
            newCharge.phase = visualPhase
            chargedAttack = newCharge
        }
        if immediateQuestion == questionCount { immediateQuestion = nil }
        previousDamage = 0
        lastIncoming = nil
        activation = result.activation(for: skill, step: questionCount, phase: visualPhase)
        return result
    }

    // Lessons spend the same charge on a weaker counter without skipping questions.
    mutating func takeChargedAttack() -> OtomoChargedAttack? {
        defer { chargedAttack = nil }
        return chargedAttack
    }

    mutating func useChargedAttack(_ turn: OtomoBattleTurn) -> OtomoBattleOutcome? {
        guard turn.hp > 0, turn.enemyHP > 0, let chargedAttack = takeChargedAttack() else { return nil }
        selectEnemy(turn.enemyID)
        var result = OtomoBattleOutcome(hp: turn.hp, enemyHP: turn.enemyHP)
        result.strike(chargedAttack.damage, hits: chargedAttack.hitCount)
        result.healOnSkillDefeat(chargedAttack.healingOnDefeat, maxHP: turn.maxHP)
        applyMilestones(turn, result: &result, fromAnswer: false)
        activation = result.activation(for: skill, step: questionCount, phase: chargedAttack.phase)
        return result
    }

    mutating func miss(_ turn: OtomoBattleTurn, damage: Int, timedOut: Bool = false) -> OtomoBattleOutcome {
        selectEnemy(turn.enemyID)
        questionCount += 1
        let priorStreak = streak
        streak = 0
        enemyStreak = 0
        clearedWithoutMiss = 0
        if immediateQuestion == questionCount { immediateQuestion = nil }
        var result = OtomoBattleOutcome(hp: max(0, turn.hp - damage), enemyHP: turn.enemyHP)
        result.incoming = min(turn.hp, damage)
        if timedOut {
            // A timeout breaks answer chains and keeps the dungeon's separate timeout penalty.
            recoveryChain = false
            wrongStreak = 0
        } else {
            answerCount += 1
            wrongStreak += 1
            recoveryChain = true
            if skill == .yura && use(1) { prepareCharges(2, result: &result) }
            if damage > 0 {
                incomingHits += 1
                enemyHits += 1
                applyIncomingSkill(turn, damage: damage, priorStreak: priorStreak, result: &result)
            }
        }
        applyAnswerMilestone(result: &result)
        lastIncoming = result.incoming
        activation = result.activation(for: skill, step: questionCount, phase: visualPhase)
        return result
    }

    private var visualPhase: Int {
        switch skill {
        case .tsukuyomi: return correctCount / 3
        case .kohaku: return correctCount / 2
        case .ganzo, .tetra: return incomingHits
        case .blueDragon: return 2 - guardHits
        case .awakenedLime: return min(streak, 6)
        default: return 0
        }
    }

    private mutating func selectEnemy(_ id: Int) {
        guard enemyID != id else { return }
        enemyID = id
        enemyNumber += 1
        enemyCorrect = 0
        enemyStreak = 0
        enemyHits = 0
        lowEnemyCorrect = 0
        usedOnEnemy = false
        switch skill {
        case .redDragon, .suzaku, .abyss, .nightSuzaku: charges = 0
        case .oryu, .luke, .frostFox: guardPercent = 0; guardHits = 0; charges = 0
        default: break
        }
    }

    private func periodic(_ n: Int) -> Bool { correctCount % n == 0 }
    private func chained(_ n: Int) -> Bool { streak % n == 0 }

    private func percent(_ value: Int, _ rate: Int) -> Int {
        Int((Double(value) * Double(rate) / 100).rounded())
    }

    private func atMost(_ value: Int, _ total: Int, _ rate: Int) -> Bool {
        Double(value) * 100 <= Double(total) * Double(rate)
    }

    private func atLeast(_ value: Int, _ total: Int, _ rate: Int) -> Bool {
        Double(value) * 100 >= Double(total) * Double(rate)
    }

    private mutating func use(_ limit: Int) -> Bool {
        guard uses < limit else { return false }
        uses += 1
        return true
    }

    private mutating func grantShield(_ amount: Int, result: inout OtomoBattleOutcome) {
        guard amount > shield else { return }
        result.shieldGained += amount - shield
        shield = amount
    }

    private mutating func prepareGuard(_ reduction: Int, hits: Int = 1, result: inout OtomoBattleOutcome) {
        result.prepared = result.prepared || guardHits < hits || guardPercent < reduction
        guardPercent = reduction
        guardHits = hits
    }

    private mutating func prepareCharges(_ count: Int, result: inout OtomoBattleOutcome) {
        charges = count
        result.prepared = true
    }

    private mutating func applyAnswerMilestone(result: inout OtomoBattleOutcome) {
        if skill == .tick && answerCount > 0 && answerCount % 4 == 0 && charges == 0 {
            prepareCharges(1, result: &result)
        }
    }

    private mutating func applyQueuedAttack(_ turn: OtomoBattleTurn, result outcome: inout OtomoBattleOutcome) {
        if charges > 0 {
            switch skill {
            case .redDragon, .burst, .oryu, .abyss, .nightSuzaku: outcome.strike(percent(turn.attack, 35))
            case .izanagi, .suzaku: outcome.strike(percent(turn.attack, 60))
            case .tick: outcome.strike(percent(turn.attack, 45))
            case .sakurahime: outcome.strike(percent(turn.attack, 30))
            case .hotaru: outcome.strike(percent(turn.attack, 20))
            case .deliveryMouse: outcome.strike(percent(turn.attack, 15))
            case .ciel: outcome.strike(percent(turn.attack, 40))
            case .tama, .maskLumi, .mummyMoriko, .yura:
                outcome.heal(percent(turn.maxHP, skill == .yura ? 3 : 5), maxHP: turn.maxHP)
            default: break
            }
            charges -= 1
        }

        guard immediateQuestion == questionCount else { return }
        switch skill {
        case .ancientMark, .sakuraPhoenix: outcome.heal(percent(turn.maxHP, 10), maxHP: turn.maxHP)
        case .whiteFox: outcome.heal(percent(turn.maxHP, 5), maxHP: turn.maxHP)
        case .schoolLime, .miniBell: outcome.heal(percent(turn.maxHP, 4), maxHP: turn.maxHP)
        case .oniRaijin: outcome.strike(percent(turn.attack, 30) * 2, hits: 2)
        case .lumina: outcome.strike(percent(turn.attack, 45))
        case .chronoa: outcome.heal(min(max(0, storedHP - outcome.hp), percent(turn.maxHP, 20)), maxHP: turn.maxHP)
        default: break
        }
    }

    private mutating func applyCorrectSkill(_ turn: OtomoBattleTurn, afterWrong: Bool, result outcome: inout OtomoBattleOutcome) {
        let low = atMost(turn.hp, turn.maxHP, 50)
        let enemyLow = atMost(turn.enemyHP, turn.enemyMaxHP, 50)
        switch skill {
        case .pyonkichi where chained(3): outcome.strike(percent(turn.attack, 45))
        case .luika where correctCount == 1: outcome.strike(percent(turn.attack, 65))
        case .ussan where periodic(3): outcome.heal(percent(turn.maxHP, 4), maxHP: turn.maxHP)
        case .kirikirin where atLeast(turn.enemyHP, turn.enemyMaxHP, 80): outcome.strike(percent(turn.attack, 20))
        case .kagerou where chained(2): prepareGuard(30, result: &outcome)
        case .lime where afterWrong && use(2): outcome.strike(percent(turn.attack, 40))
        case .raon where atMost(turn.enemyHP, turn.enemyMaxHP, 35): outcome.strike(percent(turn.attack, 35))
        case .redDragon where periodic(4) && outcome.enemyHP > 0: prepareCharges(2, result: &outcome)
        case .blueDragon where periodic(4): prepareGuard(25, hits: 2, result: &outcome)
        case .rainbowDragon where periodic(3):
            switch (correctCount / 3 - 1) % 3 {
            case 0: outcome.strike(percent(turn.attack, 60))
            case 1: outcome.heal(percent(turn.maxHP, 8), maxHP: turn.maxHP)
            default: grantShield(percent(turn.maxHP, 10), result: &outcome)
            }
        case .ninta where enemyCorrect == 3: outcome.strike(percent(turn.attack, 25) * 2, hits: 2)
        case .pyokon where recoveryChain && streak == 2 && use(2): outcome.heal(percent(turn.maxHP, 8), maxHP: turn.maxHP)
        case .kamizo where correctCount == 3: prepareGuard(60, result: &outcome)
        case .catMadam where turn.hp == turn.maxHP: grantShield(percent(turn.maxHP, 5), result: &outcome)
        case .mitchy where armed:
            outcome.strike(percent(turn.attack, 40))
            armed = false
        case .heroDel where chained(4):
            outcome.strike(percent(turn.attack, 45))
            grantShield(percent(turn.maxHP, 6), result: &outcome)
        case .awakenedLime: outcome.strike(percent(turn.attack, min(18, 3 * streak)))
        case .fukuten where periodic(4):
            if low { outcome.heal(percent(turn.maxHP, 9), maxHP: turn.maxHP) }
            else { outcome.strike(percent(turn.attack, 50)) }
        case .mechaMouse where periodic(2): outcome.strike(percent(turn.attack, 10) * 2, hits: 2)
        case .robon where armed:
            outcome.heal(percent(turn.maxHP, 10), maxHP: turn.maxHP)
            armed = false
        case .robonoko: outcome.strike(percent(turn.attack, min(20, 5 * enemyCorrect)))
        case .robocar where questionCount == 2 && streak == 2: outcome.strike(percent(turn.attack, 75))
        case .burst where correctCount == 3: prepareCharges(2, result: &outcome)
        case .mechaLionel where atLeast(turn.hp, turn.maxHP, 80): outcome.strike(percent(turn.attack, 22))
        case .chiefBerg where correctCount == 4:
            armed = true
            outcome.prepared = true
        case .luke where outcome.enemyHP > 0 && guardHits == 0:
            lowEnemyCorrect += 1
            if lowEnemyCorrect == 3 {
                lowEnemyCorrect = 0
                prepareGuard(35, result: &outcome)
            }
        case .ultimateBerg:
            if correctCount == 5 { grantShield(percent(turn.maxHP, 14), result: &outcome) }
            if shield > 0 { outcome.strike(percent(turn.attack, 20)) }
        case .tengumaru where afterWrong && guardHits == 0 && use(2): prepareGuard(50, result: &outcome)
        case .shinryushi where periodic(4): outcome.strike(percent(turn.attack, 60))
        case .raijin where chained(4): outcome.strike(percent(turn.attack, 30) * 2, hits: 2)
        case .ashura where periodic(6): outcome.strike(percent(turn.attack, 15) * 6, hits: 6)
        case .bishamon where recoveryChain && streak == 3 && use(2): outcome.strike(percent(turn.attack, 90))
        case .amaterasu where periodic(5):
            let amount = percent(turn.maxHP, 8)
            outcome.heal(amount, maxHP: turn.maxHP)
            grantShield(min(amount - outcome.recovered, percent(turn.maxHP, 6)), result: &outcome)
        case .tsukuyomi where correctCount == 3: outcome.strike(percent(turn.attack, 30))
        case .tsukuyomi where correctCount == 6: outcome.strike(percent(turn.attack, 50))
        case .tsukuyomi where correctCount == 9: outcome.strike(percent(turn.attack, 80))
        case .susanoo where enemyLow && !usedOnEnemy:
            lowEnemyCorrect += 1
            if lowEnemyCorrect == 2 {
                usedOnEnemy = true
                outcome.strike(percent(turn.attack, 70))
            }
        case .okuninushi where low && use(3): outcome.heal(percent(turn.maxHP, 4), maxHP: turn.maxHP)
        case .izanagi where correctCount == 5:
            outcome.heal(percent(turn.maxHP, 10), maxHP: turn.maxHP)
            grantShield(percent(turn.maxHP, 10), result: &outcome)
            prepareCharges(1, result: &outcome)
        case .youngSouryu where correctCount == 1: outcome.heal(percent(turn.maxHP, 6), maxHP: turn.maxHP)
        case .youngByakko where enemyCorrect == 2: outcome.strike(percent(turn.attack, 30))
        case .kirin where afterWrong && previousDamage > 0 && use(2): outcome.heal(percent(previousDamage, 40), maxHP: turn.maxHP)
        case .oryu where enemyCorrect == 4 && outcome.enemyHP > 0: prepareGuard(45, result: &outcome)
        case .genbu where periodic(4):
            armed = true
            outcome.prepared = true
        case .seiryu where chained(5): outcome.strike(percent(turn.attack, 85))
        case .byakko where atMost(turn.enemyHP, turn.enemyMaxHP, 40): outcome.strike(percent(turn.attack, 20) * 2, hits: 2)
        case .huanglong where correctCount == 4: grantShield(percent(turn.maxHP, 12), result: &outcome)
        case .huanglong where correctCount == 8:
            outcome.strike(shield)
            shield = 0
            outcome.heal(percent(turn.maxHP, 8), maxHP: turn.maxHP)
        case .lumi where atMost(turn.hp, turn.maxHP, 60) && chained(2) && use(2): outcome.heal(percent(turn.maxHP, 5), maxHP: turn.maxHP)
        case .mero where afterWrong && previousDamage > 0 && use(3): outcome.heal(percent(previousDamage, 15), maxHP: turn.maxHP)
        case .crista where afterWrong && previousDamage > 0 && use(2):
            outcome.strike(min(percent(previousDamage, 45), percent(turn.attack, 50)))
        case .shadowShark where turn.enemyHP == turn.enemyMaxHP: outcome.strike(percent(turn.attack, 45))
        case .granshell where periodic(5): grantShield(percent(turn.maxHP, atMost(turn.hp, turn.maxHP, 30) ? 18 : 12), result: &outcome)
        case .phantom where enemyCorrect == 3 || enemyCorrect == 6: outcome.strike(percent(turn.attack, 55))
        case .kraken where enemyCorrect == 5: outcome.strike(percent(turn.attack, 10) * 8, hits: 8)
        case .abyss where chained(3) && outcome.enemyHP > 0: prepareCharges(2, result: &outcome)
        case .dunkle where armed:
            outcome.strike(percent(turn.attack, 75))
            armed = false
        case .levias where periodic(6):
            outcome.strike(percent(turn.attack, 80))
            if low { outcome.heal(percent(turn.maxHP, 8), maxHP: turn.maxHP) }
        default: applyLimitedCorrectSkill(turn, low: low, enemyLow: enemyLow, afterWrong: afterWrong, result: &outcome)
        }
        applyAnswerMilestone(result: &outcome)
    }

    private mutating func applyLimitedCorrectSkill(_ turn: OtomoBattleTurn, low: Bool, enemyLow: Bool,
                                                  afterWrong: Bool, result outcome: inout OtomoBattleOutcome) {
        switch skill {
        case .redOniLime where afterWrong && use(1): outcome.strike(percent(turn.attack, low ? 65 : 45))
        case .mamemaru where periodic(3): outcome.strike(percent(turn.attack, 12) * 3, hits: 3)
        case .komainu where streak == 2 && use(1): grantShield(percent(turn.maxHP, 10), result: &outcome)
        case .ehomakiPanda where streak == 4 && use(1): outcome.heal(percent(turn.maxHP, 14), maxHP: turn.maxHP)
        case .beanMechaMouse where correctCount == 2 || correctCount == 4:
            outcome.strike(percent(turn.attack, 15) * 3, hits: 3)
        case .oniRaijin where chained(3):
            immediateQuestion = questionCount + 1
            outcome.prepared = true
        case .maskLumi where correctCount == 3: prepareGuard(45, result: &outcome)
        case .gateSeiryu where chained(5):
            outcome.strike(percent(turn.attack, 65))
            prepareGuard(35, result: &outcome)
        case .garuma where enemyLow && !usedOnEnemy:
            usedOnEnemy = true
            outcome.strike(percent(turn.attack, 85))
        case .enga where recoveryChain && streak == 2 && use(1):
            outcome.strike(percent(turn.attack, 90))
            outcome.heal(percent(turn.maxHP, 6), maxHP: turn.maxHP)
        case .schoolLime where afterWrong && use(1):
            outcome.strike(percent(turn.attack, 35))
            immediateQuestion = questionCount + 1
        case .sakuran where periodic(4): outcome.heal(percent(turn.maxHP, 6), maxHP: turn.maxHP)
        case .momon where streak == 3 && use(1): prepareGuard(20, hits: 2, result: &outcome)
        case .schoolMechaMouse where questionCount == 3 && firstQuestionCorrect: outcome.strike(percent(turn.attack, 60))
        case .flowerMero where previousDamage > 0 && use(2): grantShield(percent(previousDamage, 35), result: &outcome)
        case .flora where chained(3):
            if turn.hp == turn.maxHP { grantShield(percent(turn.maxHP, 8), result: &outcome) }
            else { outcome.heal(percent(turn.maxHP, 4), maxHP: turn.maxHP) }
        case .sakurahime where correctCount == 6:
            outcome.heal(percent(turn.maxHP, 12), maxHP: turn.maxHP)
            prepareCharges(2, result: &outcome)
        case .goldfishLime where afterWrong && use(2):
            outcome.strike(percent(turn.attack, 30))
            outcome.heal(percent(turn.maxHP, 2), maxHP: turn.maxHP)
        case .hotaru where streak == 3 && use(1): prepareCharges(2, result: &outcome)
        case .churo where correctCount == 3:
            armed = true
            outcome.prepared = true
        case .kohaku where correctCount == 2 || correctCount == 4 || correctCount == 6:
            outcome.strike(percent(turn.attack, correctCount / 2 * 15))
        case .festivalRaijin where periodic(5): outcome.strike(percent(turn.attack, 25) * 3, hits: 3)
        case .orihime where correctCount == 4: grantShield(percent(turn.maxHP, 6), result: &outcome)
        case .hoshigaruma where low && enemyLow && use(2): outcome.strike(percent(turn.attack, 60))
        case .tenka where periodic(6):
            outcome.strike(percent(turn.attack, 100))
            if outcome.followup > 0 || outcome.storesSkillCharge {
                outcome.healOnSkillDefeat(percent(turn.maxHP, 5), maxHP: turn.maxHP)
            }
        case .pumpkinLime where afterWrong && previousDamage > 0 && use(2):
            outcome.strike(min(percent(previousDamage, 50), percent(turn.attack, 50)))
        case .ghostPyonkichi where chained(3):
            let hits = low ? 3 : 2
            outcome.strike(percent(turn.attack, 20) * hits, hits: hits)
        case .candyLuika:
            if correctCount == 1 { outcome.strike(percent(turn.attack, 35)) }
            if enemyLow && use(1) { outcome.strike(percent(turn.attack, 35)) }
        case .blackCatUssan where periodic(3): outcome.heal(percent(turn.maxHP, afterWrong ? 6 : 3), maxHP: turn.maxHP)
        case .witchNecky where streak == 2 && use(1): prepareGuard(100, result: &outcome)
        case .batKirikirin where correctCount <= 2 && atLeast(turn.enemyHP, turn.enemyMaxHP, 75): outcome.strike(percent(turn.attack, 35))
        case .werewolfLimeBrother where low: outcome.strike(percent(turn.attack, 30))
        case .nightmareDel where chained(4):
            outcome.strike(percent(turn.attack, 60))
            prepareGuard(25, result: &outcome)
        case .moonRainbow where periodic(3):
            if low { outcome.heal(percent(turn.maxHP, 8), maxHP: turn.maxHP) }
            else if enemyLow { outcome.strike(percent(turn.attack, 70)) }
            else { grantShield(percent(turn.maxHP, 9), result: &outcome) }
        case .snowLime where afterWrong && use(2):
            outcome.strike(percent(turn.attack, 30))
            prepareGuard(20, result: &outcome)
        case .noel where questionCount == 1: grantShield(percent(turn.maxHP, 8), result: &outcome)
        case .miniBell where streak == 2 && use(1):
            outcome.heal(percent(turn.maxHP, 3), maxHP: turn.maxHP)
            immediateQuestion = questionCount + 1
        case .cookie where periodic(3) && !armed:
            armed = true
            outcome.prepared = true
        case .frostFox where enemyStreak == 2 && !usedOnEnemy && outcome.enemyHP > 0:
            usedOnEnemy = true
            prepareGuard(40, result: &outcome)
        case .holyShinryushi where periodic(4):
            outcome.strike(percent(turn.attack, 40))
            outcome.heal(percent(turn.maxHP, 3), maxHP: turn.maxHP)
        case .ribbon where correctCount == 3 || correctCount == 6:
            if correctCount == 6 && shield > 0 { outcome.heal(percent(turn.maxHP, 6), maxHP: turn.maxHP) }
            grantShield(percent(turn.maxHP, 6), result: &outcome)
        case .starLumi where low && guardHits == 0 && use(3): prepareGuard(30, result: &outcome)
        case .auroria where chained(3):
            // Count completed activations across separate answer chains.
            switch uses % 3 {
            case 0: outcome.strike(percent(turn.attack, 65))
            case 1: outcome.heal(percent(turn.maxHP, 7), maxHP: turn.maxHP)
            default: prepareGuard(50, result: &outcome)
            }
            uses += 1
        case .polari where enemyCorrect == 2: grantShield(percent(turn.maxHP, 5), result: &outcome)
        case .polari where enemyCorrect == 4: outcome.strike(percent(turn.attack, 45))
        case .kuon where correctCount == 1:
            outcome.strike(percent(turn.attack, 45))
            if atMost(turn.hp, turn.maxHP, 60) { outcome.heal(percent(turn.maxHP, 5), maxHP: turn.maxHP) }
        case .ciel where periodic(4):
            if correctCount % 8 == 4 { prepareGuard(40, result: &outcome) }
            else { prepareCharges(1, result: &outcome) }
        case .mil where correctCount == 2: outcome.strike(percent(turn.attack, 35))
        case .mil where correctCount == 4: outcome.heal(percent(turn.maxHP, 6), maxHP: turn.maxHP)
        case .mil where correctCount == 6: grantShield(percent(turn.maxHP, 9), result: &outcome)
        case .orfe where atMost(turn.enemyHP, turn.enemyMaxHP, 25) && !usedOnEnemy:
            usedOnEnemy = true
            outcome.strike(percent(turn.attack, 55))
            outcome.healOnSkillDefeat(percent(turn.maxHP, 4), maxHP: turn.maxHP)
        case .astra where periodic(4):
            if Double(turn.hp) * Double(turn.enemyMaxHP) < Double(turn.enemyHP) * Double(turn.maxHP) {
                outcome.heal(percent(turn.maxHP, 8), maxHP: turn.maxHP)
            } else {
                outcome.strike(percent(turn.attack, 60))
            }
        case .vera where accumulatedDamage > 0 && use(2):
            grantShield(min(percent(accumulatedDamage, 35), percent(turn.maxHP, 12)), result: &outcome)
            accumulatedDamage = 0
        case .lumina where chained(4):
            outcome.strike(percent(turn.attack, 40))
            immediateQuestion = questionCount + 1
        case .sora where questionCount == 2 && streak == 2: outcome.strike(percent(turn.attack, 65))
        case .aurelio where correctCount == 3: grantShield(percent(turn.maxHP, 10), result: &outcome)
        case .aurelio where correctCount == 6:
            outcome.strike(percent(turn.attack, 65))
            if shield > 0 { outcome.heal(percent(turn.maxHP, 6), maxHP: turn.maxHP) }
        case .ether where chained(5):
            outcome.strike(percent(turn.attack, 70))
            if low { outcome.heal(percent(turn.maxHP, 7), maxHP: turn.maxHP) }
            else { grantShield(percent(turn.maxHP, 9), result: &outcome) }
        default: break
        }
    }

    private mutating func applyMilestones(_ turn: OtomoBattleTurn, result outcome: inout OtomoBattleOutcome,
                                          fromAnswer: Bool = true) {
        let defeated = turn.enemyHP > 0 && outcome.enemyHP == 0
        let crossedHalf = outcome.enemyHP > 0 && !atMost(turn.enemyHP, turn.enemyMaxHP, 50)
            && atMost(outcome.enemyHP, turn.enemyMaxHP, 50)

        if crossedHalf {
            switch skill {
            case .suzaku: prepareCharges(1, result: &outcome)
            case .nightSuzaku: prepareCharges(2, result: &outcome)
            case .koharu where singleEnemy:
                clearedWithoutMiss = 1
                outcome.prepared = true
            default: break
            }
        }

        // The story map and normal dungeon stages each have one enemy.
        // In a single-enemy stage, the first phase transition takes the place of a defeated wave.
        if singleEnemy ? crossedHalf : defeated {
            switch skill {
            case .mitchy:
                armed = true
                outcome.prepared = true
            case .maskedMitchy: prepareGuard(45, result: &outcome)
            case .pikari where use(1): prepareGuard(55, result: &outcome)
            case .sakuraFujin, .stallPanda:
                lastMilestone = questionCount
                outcome.prepared = true
            case .deliveryMouse: prepareCharges(2, result: &outcome)
            default: break
            }
        }
        if fromAnswer && skill == .stallPanda && lastMilestone == questionCount - 1 {
            outcome.heal(percent(turn.maxHP, 5), maxHP: turn.maxHP)
        }

        guard defeated else { return }
        switch skill {
        case .happyPanda where use(3): outcome.heal(percent(turn.maxHP, 4), maxHP: turn.maxHP)
        case .kinmantoku where correctCount >= 6 && use(1): outcome.heal(percent(turn.maxHP, 15), maxHP: turn.maxHP)
        case .fujin where !singleEnemy: prepareGuard(40, result: &outcome)
        case .koharu:
            clearedWithoutMiss += 1
            if clearedWithoutMiss == 2 {
                clearedWithoutMiss = 0
                outcome.heal(percent(turn.maxHP, 10), maxHP: turn.maxHP)
            }
        case .flowerCat where atLeast(turn.hp, turn.maxHP, 90): grantShield(percent(turn.maxHP, 8), result: &outcome)
        case .churo where armed:
            armed = false
            outcome.prepared = false
            outcome.heal(percent(turn.maxHP, 9), maxHP: turn.maxHP)
        case .orihime where shield > 0 && use(1): outcome.heal(percent(turn.maxHP, 6), maxHP: turn.maxHP)
        case .vampireRaon where atMost(turn.enemyHP, turn.enemyMaxHP, 30) && use(3): outcome.heal(percent(turn.maxHP, 7), maxHP: turn.maxHP)
        case .snowPanda where atMost(turn.hp, turn.maxHP, 50) && use(2): outcome.heal(percent(turn.maxHP, 9), maxHP: turn.maxHP)
        case .nagi where streak >= 3 && use(2): outcome.heal(percent(turn.maxHP, 7), maxHP: turn.maxHP)
        default: break
        }
    }

    private mutating func applyIncomingSkill(_ turn: OtomoBattleTurn, damage: Int, priorStreak: Int,
                                             result outcome: inout OtomoBattleOutcome) {
        let low = atMost(turn.hp, turn.maxHP, 50)
        var reduction = guardHits > 0 ? guardPercent : 0
        if guardHits > 0 {
            guardHits -= 1
            if skill == .oryu || skill == .maskLumi { charges = 1 }
        }
        switch skill {
        case .necky where incomingHits == 1: reduction = 50
        case .limeBrother where low: reduction = 20
        case .mechaDog where incomingHits <= 2: reduction = 30
        case .fudo where atMost(turn.hp, turn.maxHP, 30): reduction = 35
        case .youngSuzaku where priorStreak >= 2 && use(2): reduction = 40
        case .youngGenbu where turn.hp == turn.maxHP: reduction = 45
        case .ganzo where incomingHits <= 3: reduction = 55 - incomingHits * 15
        case .kurobe where atMost(turn.hp, turn.maxHP, 40) && use(1): reduction = 65
        case .sakuraFujin where lastMilestone == questionCount - 1 && use(2): reduction = 70
        case .lanternDog where enemyNumber <= 2 && enemyHits == 1: reduction = 35
        case .pukuri where atLeast(damage, turn.maxHP, 15) && use(1): reduction = 50
        case .curseCat where turn.hp == turn.maxHP && use(2): reduction = 55
        case .noel where questionCount == 1: reduction = 30
        case .holyGran where low && use(2): reduction = 40
        case .tetra where incomingHits <= 4: reduction = 18
        case .kanata where wrongStreak == 2 && use(2): reduction = 65
        case .sora where questionCount == 1: reduction = 100
        default: break
        }

        var prevented = percent(damage, reduction)
        if skill == .genbu && reduction == 0 && armed {
            prevented = min(damage, percent(turn.maxHP, 10))
            armed = false
        }
        let priorShield = shield
        let absorbed = min(shield, damage - prevented)
        shield -= absorbed
        prevented += absorbed
        var received = damage - prevented
        if received >= turn.hp && skill == .scoopMero && use(1) {
            let halved = percent(received, 50)
            prevented += received - halved
            received = halved
            outcome.survived = true
        }
        outcome.hp = max(0, turn.hp - received)
        if outcome.hp == 0 {
            applySurvivalSkill(turn, result: &outcome)
        }
        outcome.prevented = prevented
        outcome.incoming = outcome.survived && outcome.hp == 1 ? min(received, max(0, turn.hp - 1)) : min(turn.hp, received)
        previousDamage = outcome.incoming

        if skill == .tama && priorShield > 0 && shield == 0 { prepareCharges(1, result: &outcome) }
        guard outcome.hp > 0 else { return }
        let nowLow = atMost(outcome.hp, turn.maxHP, 50)
        switch skill {
        case .moriko where received > 0 && nowLow && use(1): outcome.heal(percent(turn.maxHP, 10), maxHP: turn.maxHP)
        case .robon where received > 0 && use(1):
            armed = true
            outcome.prepared = true
        case .chiefBerg where armed && received > 0 && nowLow:
            armed = false
            grantShield(percent(turn.maxHP, 15), result: &outcome)
        case .dunkle where atLeast(outcome.incoming, turn.maxHP, 20) && !armed && use(2):
            armed = true
            outcome.prepared = true
        case .whiteFox where received > 0 && !low && nowLow && use(1):
            grantShield(percent(turn.maxHP, 8), result: &outcome)
            immediateQuestion = questionCount + 1
        case .komori where nowLow && use(2): outcome.heal(percent(turn.maxHP, 7), maxHP: turn.maxHP)
        case .mummyMoriko where received > 0 && nowLow && use(1): prepareCharges(2, result: &outcome)
        case .cookie where armed && received > 0:
            armed = false
            outcome.heal(percent(turn.maxHP, 5), maxHP: turn.maxHP)
        case .vera where priorShield == 0 && received > 0 && uses < 2:
            accumulatedDamage = min(turn.maxHP, accumulatedDamage + outcome.incoming)
        default: break
        }
    }

    private mutating func applySurvivalSkill(_ turn: OtomoBattleTurn, result outcome: inout OtomoBattleOutcome) {
        switch skill {
        case .ancientMark where use(1):
            outcome.hp = 1
            immediateQuestion = questionCount + 1
        case .phoenix where use(1): outcome.hp = max(1, percent(turn.maxHP, 16))
        case .sakuraPhoenix where use(1):
            outcome.hp = max(1, percent(turn.maxHP, 10))
            immediateQuestion = questionCount + 1
        case .holyPhoenix where use(1):
            outcome.hp = 1
            grantShield(percent(turn.maxHP, 18), result: &outcome)
        case .chronoa where use(1):
            outcome.hp = 1
            storedHP = turn.hp
            immediateQuestion = questionCount + 1
        case .scoopMero where outcome.survived: outcome.hp = 1
        default: return
        }
        outcome.survived = true
        if outcome.hp > 1 { outcome.recovered = outcome.hp }
    }
}
