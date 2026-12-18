const {randomUUID} = require("node:crypto");

// Keep these single-opponent rules in sync with Quiz/OtomoBattle.swift.
// The server owns the counters and HP. Clients only receive the skill display state.
const companions = new Set(require("./ranked-league-companions.json").map((name) => name.normalize()));
const seasonalSkillTemplates = require("./seasonal-companion-skills.json");
companions.delete("ふっくん"); // This companion has no OtomoSkill in the app.
const enemyPreparations = new Set(["レッドドラゴン", "悪意ロボ ルーク", "応龍", "朱雀", "深淵海蛇 アビス", "夜空の朱雀"]);
const gaugeIntervals = new Map([
  ["ピョン吉", [3, true]], ["おばけピョン吉", [3, true]], ["極光龍オーロリア", [3, true]],
  ["英雄デル", [4, true]], ["雷神太郎", [4, true]], ["悪夢の騎士デル", [4, true]], ["彗星のリュミナ", [4, true]],
  ["青龍", [5, true]], ["鬼門の青龍", [5, true]], ["創世の極煌竜エーテル", [5, true]],
  ["メカマウス", [2, false]],
  ["レインボードラゴン", [3, false]], ["まめまる", [3, false]], ["月影レインボードラゴン", [3, false]],
  ["七福神 福天丸", [4, false]], ["神龍子", [4, false]], ["聖夜の神龍子", [4, false]], ["天秤のアストラ", [4, false]],
  ["祭りの雷神太郎", [5, false]],
  ["阿修羅王", [6, false]], ["深海王 リヴァイアス", [6, false]], ["花火龍・天華", [6, false]],
]);

function startSkill(avatarName, maxHP) {
  const companion = avatarName.trim().normalize();
  if (!companions.has(companion)) return null;
  const skill = seasonalSkillTemplates[companion] ?? companion;
  const state = {
    skill, shield: 0, questionCount: 0, answerCount: 0, correctCount: 0, streak: 0, wrongStreak: 0,
    recoveryChain: false, firstQuestionCorrect: false, previousDamage: 0, enemyCorrect: 0, enemyStreak: 0,
    incomingHits: 0, lowEnemyCorrect: 0, usedOnEnemy: false, lastMilestone: null, clearedWithoutMiss: 0,
    uses: 0, armed: false, charges: 0, guardPercent: 0, guardHits: 0, immediateQuestion: null,
    storedHP: 0, accumulatedDamage: 0, chargedAttack: null, activation: null,
  };
  const outcome = makeOutcome(maxHP, 0);
  if (skill === "七福神 玉") grantShield(state, percent(maxHP, 12), outcome);
  if (skill === "メカベアー") grantShield(state, percent(maxHP, 15), outcome);
  if (skill === "風神次郎") prepareGuard(state, 40, outcome);
  state.activation = activation(state, outcome);
  return state;
}

function skillView(state) {
  if (!state) return null;
  const interval = gaugeIntervals.get(state.skill);
  let progress = null;
  if (state.chargedAttack) {
    progress = 1;
  } else if (interval) {
    const [count, consecutive] = interval;
    progress = (consecutive ? state.streak : state.correctCount) % count / count;
  }
  return {skill: state.skill, shield: state.shield, attackGaugeProgress: progress,
    canUseChargedAttack: state.chargedAttack !== null, activation: state.activation};
}

function resolveSkillTurn(battle, correct) {
  const turn = skillTurn(battle);
  const dealt = correct ? Math.min(turn.enemyHP, turn.attack) : 0;
  const damage = correct ? 0 : battle.opponent.attack;
  const outcome = makeOutcome(Math.max(0, turn.hp - damage), turn.enemyHP - dealt);
  outcome.incoming = Math.min(turn.hp, damage);
  const state = battle.skill ? {...battle.skill} : null;
  if (state) {
    state.questionCount += 1;
    state.answerCount += 1;
    if (correct) {
      resolveCorrect(state, turn, outcome);
    } else {
      resolveMiss(state, turn, damage, outcome);
    }
    state.activation = activation(state, outcome);
  }
  return {playerHP: outcome.hp, opponentHP: outcome.enemyHP, dealt, received: outcome.incoming, skill: state};
}

function useChargedSkill(battle) {
  const state = {...battle.skill};
  const charge = state.chargedAttack;
  const turn = skillTurn(battle);
  if (!charge || turn.hp <= 0 || turn.enemyHP <= 0) return null;
  state.chargedAttack = null;
  const outcome = makeOutcome(turn.hp, turn.enemyHP);
  strike(outcome, charge.damage, charge.hitCount);
  healOnSkillDefeat(outcome, charge.healingOnDefeat, turn.maxHP);
  applyMilestones(state, turn, outcome, false);
  state.activation = activation(state, outcome, charge.phase);
  return {playerHP: outcome.hp, opponentHP: outcome.enemyHP, skill: state};
}

function skillTurn(battle) {
  return {hp: battle.playerHP, maxHP: battle.player.maxHP, attack: battle.player.attack,
    enemyHP: battle.opponentHP, enemyMaxHP: battle.opponent.maxHP};
}

function resolveCorrect(state, turn, outcome) {
  const afterWrong = state.wrongStreak > 0;
  state.wrongStreak = 0;
  state.correctCount += 1;
  state.streak += 1;
  state.enemyCorrect += 1;
  state.enemyStreak += 1;
  if (state.questionCount === 1) state.firstQuestionCorrect = true;

  outcome.storesSkillCharge = true;
  applyQueuedAttack(state, turn, outcome);
  applyCorrectSkill(state, turn, afterWrong, outcome);
  applyMilestones(state, turn, outcome, true);
  if (!state.chargedAttack && outcome.chargedAttack) {
    state.chargedAttack = {...outcome.chargedAttack, phase: visualPhase(state)};
  }
  if (state.immediateQuestion === state.questionCount) state.immediateQuestion = null;
  state.previousDamage = 0;
}

function resolveMiss(state, turn, damage, outcome) {
  const priorStreak = state.streak;
  state.streak = 0;
  state.enemyStreak = 0;
  state.clearedWithoutMiss = 0;
  if (state.immediateQuestion === state.questionCount) state.immediateQuestion = null;
  state.wrongStreak += 1;
  state.recoveryChain = true;
  if (state.skill === "桜灯のユラ" && use(state, 1)) prepareCharges(state, 2, outcome);
  if (damage > 0) {
    state.incomingHits += 1;
    applyIncomingSkill(state, turn, damage, priorStreak, outcome);
  }
  applyAnswerMilestone(state, outcome);
}

function makeOutcome(hp, enemyHP) {
  return {hp, enemyHP, incoming: 0, followup: 0, hitCount: 0, recovered: 0, prevented: 0,
    shieldGained: 0, survived: false, prepared: false, storesSkillCharge: false, chargedAttack: null};
}

function visualPhase(state) {
  switch (state.skill) {
    case "月読命": return Math.floor(state.correctCount / 3);
    case "盆踊りコハク": return Math.floor(state.correctCount / 2);
    case "ヨロイエビ ガンゾ":
    case "白銀のテトラ": return state.incomingHits;
    case "ブルードラゴン": return 2 - state.guardHits;
    case "覚醒 ライム": return Math.min(state.streak, 6);
    default: return 0;
  }
}

function activation(state, outcome, phase = visualPhase(state)) {
  const {followup, hitCount, recovered, prevented, shieldGained, survived, prepared} = outcome;
  if (!(followup || recovered || prevented || shieldGained || survived || prepared)) return null;
  return {id: randomUUID(), skill: state.skill, step: state.questionCount, phase, followup, hitCount,
    recovered, prevented, shieldGained, survived, prepared, preparedOnEnemy: prepared && enemyPreparations.has(state.skill)};
}

function strike(outcome, damage, hits = 1) {
  if (damage <= 0) return;
  if (outcome.storesSkillCharge) {
    outcome.chargedAttack ??= {damage: 0, hitCount: 0, healingOnDefeat: 0};
    outcome.chargedAttack.damage += damage;
    outcome.chargedAttack.hitCount += hits;
    return;
  }
  const applied = Math.min(outcome.enemyHP, damage);
  if (applied <= 0) return;
  outcome.followup += applied;
  outcome.hitCount += hits;
  outcome.enemyHP -= applied;
}

function healOnSkillDefeat(outcome, amount, maxHP) {
  if (outcome.storesSkillCharge) {
    if (outcome.chargedAttack) outcome.chargedAttack.healingOnDefeat = amount;
  } else if (outcome.enemyHP === 0) {
    heal(outcome, amount, maxHP);
  }
}

function heal(outcome, amount, maxHP) {
  if (outcome.hp <= 0) return;
  const applied = Math.min(Math.max(0, maxHP - outcome.hp), amount);
  outcome.hp += applied;
  outcome.recovered += applied;
}

function percent(value, rate) { return Math.round(value * rate / 100); }
function atMost(value, total, rate) { return value * 100 <= total * rate; }
function atLeast(value, total, rate) { return value * 100 >= total * rate; }
function periodic(state, count) { return state.correctCount % count === 0; }
function chained(state, count) { return state.streak % count === 0; }

function use(state, limit) {
  if (state.uses >= limit) return false;
  state.uses += 1;
  return true;
}

function grantShield(state, amount, outcome) {
  if (amount <= state.shield) return;
  outcome.shieldGained += amount - state.shield;
  state.shield = amount;
}

function prepareGuard(state, reduction, outcome, hits = 1) {
  outcome.prepared ||= state.guardHits < hits || state.guardPercent < reduction;
  state.guardPercent = reduction;
  state.guardHits = hits;
}

function prepareCharges(state, count, outcome) {
  state.charges = count;
  outcome.prepared = true;
}

function applyAnswerMilestone(state, outcome) {
  if (state.skill === "花時計ティック" && state.answerCount > 0 && state.answerCount % 4 === 0 && state.charges === 0) {
    prepareCharges(state, 1, outcome);
  }
}

function applyQueuedAttack(state, turn, outcome) {
  if (state.charges > 0) {
    if (state.skill === "レッドドラゴン" || state.skill === "バースト" || state.skill === "応龍" || state.skill === "深淵海蛇 アビス" || state.skill === "夜空の朱雀") {
      strike(outcome, percent(turn.attack, 35));
    } else if (state.skill === "創世神イザナギ" || state.skill === "朱雀") {
      strike(outcome, percent(turn.attack, 60));
    } else if (state.skill === "花時計ティック") {
      strike(outcome, percent(turn.attack, 45));
    } else if (state.skill === "千年桜の主・桜姫") {
      strike(outcome, percent(turn.attack, 30));
    } else if (state.skill === "提灯ほたる") {
      strike(outcome, percent(turn.attack, 20));
    } else if (state.skill === "配送メカマウス") {
      strike(outcome, percent(turn.attack, 15));
    } else if (state.skill === "天輪のシエル") {
      strike(outcome, percent(turn.attack, 40));
    } else if (state.skill === "七福神 玉" || state.skill === "鬼面クラゲ・ルミ" || state.skill === "ミイラもりこう" || state.skill === "桜灯のユラ") {
      heal(outcome, percent(turn.maxHP, state.skill === "桜灯のユラ" ? 3 : 5), turn.maxHP);
    }
    state.charges -= 1;
  }

  if (state.immediateQuestion !== state.questionCount) return;
  if (state.skill === "古代ロボ マーク" || state.skill === "桜舞う鳳凰") {
    heal(outcome, percent(turn.maxHP, 10), turn.maxHP);
  } else if (state.skill === "白狐の福使い") {
    heal(outcome, percent(turn.maxHP, 5), turn.maxHP);
  } else if (state.skill === "新入生ライム" || state.skill === "星鈴ミニベル") {
    heal(outcome, percent(turn.maxHP, 4), turn.maxHP);
  } else if (state.skill === "雷鬼・雷神太郎") {
    strike(outcome, percent(turn.attack, 30) * 2, 2);
  } else if (state.skill === "彗星のリュミナ") {
    strike(outcome, percent(turn.attack, 45));
  } else if (state.skill === "時護神クロノア") {
    heal(outcome, Math.min(Math.max(0, state.storedHP - outcome.hp), percent(turn.maxHP, 20)), turn.maxHP);
  }
}

function applyCorrectSkill(state, turn, afterWrong, outcome) {
  const low = atMost(turn.hp, turn.maxHP, 50);
  const enemyLow = atMost(turn.enemyHP, turn.enemyMaxHP, 50);
  if (state.skill === "ピョン吉" && chained(state, 3)) {
    strike(outcome, percent(turn.attack, 45));
  } else if (state.skill === "ルイーカ" && state.correctCount === 1) {
    strike(outcome, percent(turn.attack, 65));
  } else if (state.skill === "うっさん" && periodic(state, 3)) {
    heal(outcome, percent(turn.maxHP, 4), turn.maxHP);
  } else if (state.skill === "キリキリン" && atLeast(turn.enemyHP, turn.enemyMaxHP, 80)) {
    strike(outcome, percent(turn.attack, 20));
  } else if (state.skill === "カゲロウ" && chained(state, 2)) {
    prepareGuard(state, 30, outcome);
  } else if (state.skill === "ライム" && afterWrong && use(state, 2)) {
    strike(outcome, percent(turn.attack, 40));
  } else if (state.skill === "ラオン" && atMost(turn.enemyHP, turn.enemyMaxHP, 35)) {
    strike(outcome, percent(turn.attack, 35));
  } else if (state.skill === "レッドドラゴン" && periodic(state, 4) && outcome.enemyHP > 0) {
    prepareCharges(state, 2, outcome);
  } else if (state.skill === "ブルードラゴン" && periodic(state, 4)) {
    prepareGuard(state, 25, outcome, 2);
  } else if (state.skill === "レインボードラゴン" && periodic(state, 3)) {
    if ((Math.floor(state.correctCount / 3) - 1) % 3 === 0) {
      strike(outcome, percent(turn.attack, 60));
    } else if ((Math.floor(state.correctCount / 3) - 1) % 3 === 1) {
      heal(outcome, percent(turn.maxHP, 8), turn.maxHP);
    } else {
      grantShield(state, percent(turn.maxHP, 10), outcome);
    }
  } else if (state.skill === "忍太" && state.enemyCorrect === 3) {
    strike(outcome, percent(turn.attack, 25) * 2, 2);
  } else if (state.skill === "ぴょこん" && state.recoveryChain && state.streak === 2 && use(state, 2)) {
    heal(outcome, percent(turn.maxHP, 8), turn.maxHP);
  } else if (state.skill === "かみ蔵" && state.correctCount === 3) {
    prepareGuard(state, 60, outcome);
  } else if (state.skill === "キャット夫人" && turn.hp === turn.maxHP) {
    grantShield(state, percent(turn.maxHP, 5), outcome);
  } else if (state.skill === "ミッチー" && state.armed) {
    strike(outcome, percent(turn.attack, 40));
    state.armed = false;
  } else if (state.skill === "英雄デル" && chained(state, 4)) {
    strike(outcome, percent(turn.attack, 45));
    grantShield(state, percent(turn.maxHP, 6), outcome);
  } else if (state.skill === "覚醒 ライム") {
    strike(outcome, percent(turn.attack, Math.min(18, 3 * state.streak)));
  } else if (state.skill === "七福神 福天丸" && periodic(state, 4)) {
    if (low) {
      heal(outcome, percent(turn.maxHP, 9), turn.maxHP);
    } else { strike(outcome, percent(turn.attack, 50)); }
  } else if (state.skill === "メカマウス" && periodic(state, 2)) {
    strike(outcome, percent(turn.attack, 10) * 2, 2);
  } else if (state.skill === "ロボン" && state.armed) {
    heal(outcome, percent(turn.maxHP, 10), turn.maxHP);
    state.armed = false;
  } else if (state.skill === "ロボノコ") {
    strike(outcome, percent(turn.attack, Math.min(20, 5 * state.enemyCorrect)));
  } else if (state.skill === "ロボカー" && state.questionCount === 2 && state.streak === 2) {
    strike(outcome, percent(turn.attack, 75));
  } else if (state.skill === "バースト" && state.correctCount === 3) {
    prepareCharges(state, 2, outcome);
  } else if (state.skill === "メカライオネル" && atLeast(turn.hp, turn.maxHP, 80)) {
    strike(outcome, percent(turn.attack, 22));
  } else if (state.skill === "ロボ長 バーグ" && state.correctCount === 4) {
    state.armed = true;
    outcome.prepared = true;
  } else if (state.skill === "悪意ロボ ルーク" && outcome.enemyHP > 0 && state.guardHits === 0) {
    state.lowEnemyCorrect += 1;
    if (state.lowEnemyCorrect === 3) {
      state.lowEnemyCorrect = 0;
      prepareGuard(state, 35, outcome);
    }
  } else if (state.skill === "究極完全体バーグ") {
    if (state.correctCount === 5) { grantShield(state, percent(turn.maxHP, 14), outcome); }
    if (state.shield > 0) { strike(outcome, percent(turn.attack, 20)); }
  } else if (state.skill === "天狗丸" && afterWrong && state.guardHits === 0 && use(state, 2)) {
    prepareGuard(state, 50, outcome);
  } else if (state.skill === "神龍子" && periodic(state, 4)) {
    strike(outcome, percent(turn.attack, 60));
  } else if (state.skill === "雷神太郎" && chained(state, 4)) {
    strike(outcome, percent(turn.attack, 30) * 2, 2);
  } else if (state.skill === "阿修羅王" && periodic(state, 6)) {
    strike(outcome, percent(turn.attack, 15) * 6, 6);
  } else if (state.skill === "毘沙門天" && state.recoveryChain && state.streak === 3 && use(state, 2)) {
    strike(outcome, percent(turn.attack, 90));
  } else if (state.skill === "天照大神" && periodic(state, 5)) {
    const amount = percent(turn.maxHP, 8);
    heal(outcome, amount, turn.maxHP);
    grantShield(state, Math.min(amount - outcome.recovered, percent(turn.maxHP, 6)), outcome);
  } else if (state.skill === "月読命" && state.correctCount === 3) {
    strike(outcome, percent(turn.attack, 30));
  } else if (state.skill === "月読命" && state.correctCount === 6) {
    strike(outcome, percent(turn.attack, 50));
  } else if (state.skill === "月読命" && state.correctCount === 9) {
    strike(outcome, percent(turn.attack, 80));
  } else if (state.skill === "須佐之男命" && enemyLow && !state.usedOnEnemy) {
    state.lowEnemyCorrect += 1;
    if (state.lowEnemyCorrect === 2) {
      state.usedOnEnemy = true;
      strike(outcome, percent(turn.attack, 70));
    }
  } else if (state.skill === "大国主命" && low && use(state, 3)) {
    heal(outcome, percent(turn.maxHP, 4), turn.maxHP);
  } else if (state.skill === "創世神イザナギ" && state.correctCount === 5) {
    heal(outcome, percent(turn.maxHP, 10), turn.maxHP);
    grantShield(state, percent(turn.maxHP, 10), outcome);
    prepareCharges(state, 1, outcome);
  } else if (state.skill === "蒼龍の子 ソウ" && state.correctCount === 1) {
    heal(outcome, percent(turn.maxHP, 6), turn.maxHP);
  } else if (state.skill === "白虎の子 ライ" && state.enemyCorrect === 2) {
    strike(outcome, percent(turn.attack, 30));
  } else if (state.skill === "麒麟" && afterWrong && state.previousDamage > 0 && use(state, 2)) {
    heal(outcome, percent(state.previousDamage, 40), turn.maxHP);
  } else if (state.skill === "応龍" && state.enemyCorrect === 4 && outcome.enemyHP > 0) {
    prepareGuard(state, 45, outcome);
  } else if (state.skill === "玄武" && periodic(state, 4)) {
    state.armed = true;
    outcome.prepared = true;
  } else if (state.skill === "青龍" && chained(state, 5)) {
    strike(outcome, percent(turn.attack, 85));
  } else if (state.skill === "白虎" && atMost(turn.enemyHP, turn.enemyMaxHP, 40)) {
    strike(outcome, percent(turn.attack, 20) * 2, 2);
  } else if (state.skill === "黄龍" && state.correctCount === 4) {
    grantShield(state, percent(turn.maxHP, 12), outcome);
  } else if (state.skill === "黄龍" && state.correctCount === 8) {
    strike(outcome, state.shield);
    state.shield = 0;
    heal(outcome, percent(turn.maxHP, 8), turn.maxHP);
  } else if (state.skill === "灯クラゲ ルミ" && atMost(turn.hp, turn.maxHP, 60) && chained(state, 2) && use(state, 2)) {
    heal(outcome, percent(turn.maxHP, 5), turn.maxHP);
  } else if (state.skill === "メンダコ メロ" && afterWrong && state.previousDamage > 0 && use(state, 3)) {
    heal(outcome, percent(state.previousDamage, 15), turn.maxHP);
  } else if (state.skill === "宝石ガニ クリスタ" && afterWrong && state.previousDamage > 0 && use(state, 2)) {
    strike(outcome, Math.min(percent(state.previousDamage, 45), percent(turn.attack, 50)));
  } else if (state.skill === "影鮫 シャドウ" && turn.enemyHP === turn.enemyMaxHP) {
    strike(outcome, percent(turn.attack, 45));
  } else if (state.skill === "古代海亀 グランシェル" && periodic(state, 5)) {
    grantShield(state, percent(turn.maxHP, atMost(turn.hp, turn.maxHP, 30) ? 18 : 12), outcome);
  } else if (state.skill === "幽灯鯨 ファントム" && (state.enemyCorrect === 3 || state.enemyCorrect === 6)) {
    strike(outcome, percent(turn.attack, 55));
  } else if (state.skill === "大王烏賊 クラーケン" && state.enemyCorrect === 5) {
    strike(outcome, percent(turn.attack, 10) * 8, 8);
  } else if (state.skill === "深淵海蛇 アビス" && chained(state, 3) && outcome.enemyHP > 0) {
    prepareCharges(state, 2, outcome);
  } else if (state.skill === "海皇鎧魚 ダンクル" && state.armed) {
    strike(outcome, percent(turn.attack, 75));
    state.armed = false;
  } else if (state.skill === "深海王 リヴァイアス" && periodic(state, 6)) {
    strike(outcome, percent(turn.attack, 80));
    if (low) { heal(outcome, percent(turn.maxHP, 8), turn.maxHP); }
  } else {
    applyLimitedCorrectSkill(state, turn, low, enemyLow, afterWrong, outcome);
  }
  applyAnswerMilestone(state, outcome);
}

function applyLimitedCorrectSkill(state, turn, low, enemyLow, afterWrong, outcome) {
  if (state.skill === "赤鬼ライム" && afterWrong && use(state, 1)) {
    strike(outcome, percent(turn.attack, low ? 65 : 45));
  } else if (state.skill === "まめまる" && periodic(state, 3)) {
    strike(outcome, percent(turn.attack, 12) * 3, 3);
  } else if (state.skill === "福鈴こま犬" && state.streak === 2 && use(state, 1)) {
    grantShield(state, percent(turn.maxHP, 10), outcome);
  } else if (state.skill === "恵方巻きパンダ" && state.streak === 4 && use(state, 1)) {
    heal(outcome, percent(turn.maxHP, 14), turn.maxHP);
  } else if (state.skill === "豆まきメカマウス" && (state.correctCount === 2 || state.correctCount === 4)) {
    strike(outcome, percent(turn.attack, 15) * 3, 3);
  } else if (state.skill === "雷鬼・雷神太郎" && chained(state, 3)) {
    state.immediateQuestion = state.questionCount + 1;
    outcome.prepared = true;
  } else if (state.skill === "鬼面クラゲ・ルミ" && state.correctCount === 3) {
    prepareGuard(state, 45, outcome);
  } else if (state.skill === "鬼門の青龍" && chained(state, 5)) {
    strike(outcome, percent(turn.attack, 65));
    prepareGuard(state, 35, outcome);
  } else if (state.skill === "金棒鬼ガルマ" && enemyLow && !state.usedOnEnemy) {
    state.usedOnEnemy = true;
    strike(outcome, percent(turn.attack, 85));
  } else if (state.skill === "鬼王・焔牙" && state.recoveryChain && state.streak === 2 && use(state, 1)) {
    strike(outcome, percent(turn.attack, 90));
    heal(outcome, percent(turn.maxHP, 6), turn.maxHP);
  } else if (state.skill === "新入生ライム" && afterWrong && use(state, 1)) {
    strike(outcome, percent(turn.attack, 35));
    state.immediateQuestion = state.questionCount + 1;
  } else if (state.skill === "桜の精さくらん" && periodic(state, 4)) {
    heal(outcome, percent(turn.maxHP, 6), turn.maxHP);
  } else if (state.skill === "花びらモモン" && state.streak === 3 && use(state, 1)) {
    prepareGuard(state, 20, outcome, 2);
  } else if (state.skill === "新入生メカマウス" && state.questionCount === 3 && state.firstQuestionCorrect) {
    strike(outcome, percent(turn.attack, 60));
  } else if (state.skill === "花灯りメンダコ・メロ" && state.previousDamage > 0 && use(state, 2)) {
    grantShield(state, percent(state.previousDamage, 35), outcome);
  } else if (state.skill === "花守獣フロラ" && chained(state, 3)) {
    if (turn.hp === turn.maxHP) {
      grantShield(state, percent(turn.maxHP, 8), outcome);
    } else { heal(outcome, percent(turn.maxHP, 4), turn.maxHP); }
  } else if (state.skill === "千年桜の主・桜姫" && state.correctCount === 6) {
    heal(outcome, percent(turn.maxHP, 12), turn.maxHP);
    prepareCharges(state, 2, outcome);
  } else if (state.skill === "金魚ライム" && afterWrong && use(state, 2)) {
    strike(outcome, percent(turn.attack, 30));
    heal(outcome, percent(turn.maxHP, 2), turn.maxHP);
  } else if (state.skill === "提灯ほたる" && state.streak === 3 && use(state, 1)) {
    prepareCharges(state, 2, outcome);
  } else if (state.skill === "屋台ねずみチュロ" && state.correctCount === 3) {
    state.armed = true;
    outcome.prepared = true;
  } else if (state.skill === "盆踊りコハク" && (state.correctCount === 2 || state.correctCount === 4 || state.correctCount === 6)) {
    strike(outcome, percent(turn.attack, Math.floor(state.correctCount / 2) * 15));
  } else if (state.skill === "祭りの雷神太郎" && periodic(state, 5)) {
    strike(outcome, percent(turn.attack, 25) * 3, 3);
  } else if (state.skill === "星祭りの織姫" && state.correctCount === 4) {
    grantShield(state, percent(turn.maxHP, 6), outcome);
  } else if (state.skill === "夜空獣ホシガルマ" && low && enemyLow && use(state, 2)) {
    strike(outcome, percent(turn.attack, 60));
  } else if (state.skill === "花火龍・天華" && periodic(state, 6)) {
    strike(outcome, percent(turn.attack, 100));
    if (outcome.followup > 0 || outcome.storesSkillCharge) {
      healOnSkillDefeat(outcome, percent(turn.maxHP, 5), turn.maxHP);
    }
  } else if (state.skill === "かぼちゃライム" && afterWrong && state.previousDamage > 0 && use(state, 2)) {
    strike(outcome, Math.min(percent(state.previousDamage, 50), percent(turn.attack, 50)));
  } else if (state.skill === "おばけピョン吉" && chained(state, 3)) {
    const hits = low ? 3 : 2;
    strike(outcome, percent(turn.attack, 20) * hits, hits);
  } else if (state.skill === "キャンディールイーカ") {
    if (state.correctCount === 1) { strike(outcome, percent(turn.attack, 35)); }
    if (enemyLow && use(state, 1)) { strike(outcome, percent(turn.attack, 35)); }
  } else if (state.skill === "黒猫うっさん" && periodic(state, 3)) {
    heal(outcome, percent(turn.maxHP, afterWrong ? 6 : 3), turn.maxHP);
  } else if (state.skill === "魔女ネッキー" && state.streak === 2 && use(state, 1)) {
    prepareGuard(state, 100, outcome);
  } else if (state.skill === "コウモリキリキリン" && state.correctCount <= 2 && atLeast(turn.enemyHP, turn.enemyMaxHP, 75)) {
    strike(outcome, percent(turn.attack, 35));
  } else if (state.skill === "狼男ライム兄" && low) {
    strike(outcome, percent(turn.attack, 30));
  } else if (state.skill === "悪夢の騎士デル" && chained(state, 4)) {
    strike(outcome, percent(turn.attack, 60));
    prepareGuard(state, 25, outcome);
  } else if (state.skill === "月影レインボードラゴン" && periodic(state, 3)) {
    if (low) {
      heal(outcome, percent(turn.maxHP, 8), turn.maxHP);
    } else if (enemyLow) {
      strike(outcome, percent(turn.attack, 70));
    } else { grantShield(state, percent(turn.maxHP, 9), outcome); }
  } else if (state.skill === "スノーライム" && afterWrong && use(state, 2)) {
    strike(outcome, percent(turn.attack, 30));
    prepareGuard(state, 20, outcome);
  } else if (state.skill === "雪だるまノエル" && state.questionCount === 1) {
    grantShield(state, percent(turn.maxHP, 8), outcome);
  } else if (state.skill === "星鈴ミニベル" && state.streak === 2 && use(state, 1)) {
    heal(outcome, percent(turn.maxHP, 3), turn.maxHP);
    state.immediateQuestion = state.questionCount + 1;
  } else if (state.skill === "お菓子職人クッキ" && periodic(state, 3) && !state.armed) {
    state.armed = true;
    outcome.prepared = true;
  } else if (state.skill === "雪原キツネ・フロスト" && state.enemyStreak === 2 && !state.usedOnEnemy && outcome.enemyHP > 0) {
    state.usedOnEnemy = true;
    prepareGuard(state, 40, outcome);
  } else if (state.skill === "聖夜の神龍子" && periodic(state, 4)) {
    strike(outcome, percent(turn.attack, 40));
    heal(outcome, percent(turn.maxHP, 3), turn.maxHP);
  } else if (state.skill === "贈り物の妖精リボン" && (state.correctCount === 3 || state.correctCount === 6)) {
    if (state.correctCount === 6 && state.shield > 0) { heal(outcome, percent(turn.maxHP, 6), turn.maxHP); }
    grantShield(state, percent(turn.maxHP, 6), outcome);
  } else if (state.skill === "星灯クラゲ・ルミ" && low && state.guardHits === 0 && use(state, 3)) {
    prepareGuard(state, 30, outcome);
  } else if (state.skill === "極光龍オーロリア" && chained(state, 3)) {
    // Count completed activations across separate answer chains.
    if (state.uses % 3 === 0) {
      strike(outcome, percent(turn.attack, 65));
    } else if (state.uses % 3 === 1) {
      heal(outcome, percent(turn.maxHP, 7), turn.maxHP);
    } else {
      prepareGuard(state, 50, outcome);
    }
    state.uses += 1;
  } else if (state.skill === "星詠みポラリ" && state.enemyCorrect === 2) {
    grantShield(state, percent(turn.maxHP, 5), outcome);
  } else if (state.skill === "星詠みポラリ" && state.enemyCorrect === 4) {
    strike(outcome, percent(turn.attack, 45));
  } else if (state.skill === "朝焼けのクオン" && state.correctCount === 1) {
    strike(outcome, percent(turn.attack, 45));
    if (atMost(turn.hp, turn.maxHP, 60)) { heal(outcome, percent(turn.maxHP, 5), turn.maxHP); }
  } else if (state.skill === "天輪のシエル" && periodic(state, 4)) {
    if (state.correctCount % 8 === 4) {
      prepareGuard(state, 40, outcome);
    } else { prepareCharges(state, 1, outcome); }
  } else if (state.skill === "虹環のミル" && state.correctCount === 2) {
    strike(outcome, percent(turn.attack, 35));
  } else if (state.skill === "虹環のミル" && state.correctCount === 4) {
    heal(outcome, percent(turn.maxHP, 6), turn.maxHP);
  } else if (state.skill === "虹環のミル" && state.correctCount === 6) {
    grantShield(state, percent(turn.maxHP, 9), outcome);
  } else if (state.skill === "黄昏のオルフェ" && atMost(turn.enemyHP, turn.enemyMaxHP, 25) && !state.usedOnEnemy) {
    state.usedOnEnemy = true;
    strike(outcome, percent(turn.attack, 55));
    healOnSkillDefeat(outcome, percent(turn.maxHP, 4), turn.maxHP);
  } else if (state.skill === "天秤のアストラ" && periodic(state, 4)) {
    if (turn.hp * turn.enemyMaxHP < turn.enemyHP * turn.maxHP) {
      heal(outcome, percent(turn.maxHP, 8), turn.maxHP);
    } else {
      strike(outcome, percent(turn.attack, 60));
    }
  } else if (state.skill === "万華鏡ヴェラ" && state.accumulatedDamage > 0 && use(state, 2)) {
    grantShield(state, Math.min(percent(state.accumulatedDamage, 35), percent(turn.maxHP, 12)), outcome);
    state.accumulatedDamage = 0;
  } else if (state.skill === "彗星のリュミナ" && chained(state, 4)) {
    strike(outcome, percent(turn.attack, 40));
    state.immediateQuestion = state.questionCount + 1;
  } else if (state.skill === "虚空のソラ" && state.questionCount === 2 && state.streak === 2) {
    strike(outcome, percent(turn.attack, 65));
  } else if (state.skill === "星海王アウレリオ" && state.correctCount === 3) {
    grantShield(state, percent(turn.maxHP, 10), outcome);
  } else if (state.skill === "星海王アウレリオ" && state.correctCount === 6) {
    strike(outcome, percent(turn.attack, 65));
    if (state.shield > 0) { heal(outcome, percent(turn.maxHP, 6), turn.maxHP); }
  } else if (state.skill === "創世の極煌竜エーテル" && chained(state, 5)) {
    strike(outcome, percent(turn.attack, 70));
    if (low) {
      heal(outcome, percent(turn.maxHP, 7), turn.maxHP);
    } else { grantShield(state, percent(turn.maxHP, 9), outcome); }
  }
}

function applyMilestones(state, turn, outcome, fromAnswer) {
  const defeated = turn.enemyHP > 0 && outcome.enemyHP === 0;
  const crossedHalf = outcome.enemyHP > 0 && !atMost(turn.enemyHP, turn.enemyMaxHP, 50) &&
    atMost(outcome.enemyHP, turn.enemyMaxHP, 50);
  if (crossedHalf) {
    if (state.skill === "朱雀") {
      prepareCharges(state, 1, outcome);
    } else if (state.skill === "夜空の朱雀") {
      prepareCharges(state, 2, outcome);
    } else if (state.skill === "節福うさぎ・こはる") {
      state.clearedWithoutMiss = 1;
      outcome.prepared = true;
    }
  }

  // Crossing half HP takes the place of defeating a wave in a single-enemy battle.
  if (crossedHalf) {
    if (state.skill === "ミッチー") {
      state.armed = true;
      outcome.prepared = true;
    } else if (state.skill === "仮面ミッチー") {
      prepareGuard(state, 45, outcome);
    } else if (state.skill === "チョウチン魚 ピカリ" && use(state, 1)) {
      prepareGuard(state, 55, outcome);
    } else if (state.skill === "桜風神次郎" || state.skill === "屋台パンダ") {
      state.lastMilestone = state.questionCount;
      outcome.prepared = true;
    } else if (state.skill === "配送メカマウス") {
      prepareCharges(state, 2, outcome);
    }
  }
  if (fromAnswer && state.skill === "屋台パンダ" && state.lastMilestone === state.questionCount - 1) {
    heal(outcome, percent(turn.maxHP, 5), turn.maxHP);
  }

  if (!defeated) return;
  if (state.skill === "幸福のパンダ" && use(state, 3)) {
    heal(outcome, percent(turn.maxHP, 4), turn.maxHP);
  } else if (state.skill === "七福神 金満徳" && state.correctCount >= 6 && use(state, 1)) {
    heal(outcome, percent(turn.maxHP, 15), turn.maxHP);
  } else if (state.skill === "節福うさぎ・こはる") {
    state.clearedWithoutMiss += 1;
    if (state.clearedWithoutMiss === 2) {
      state.clearedWithoutMiss = 0;
      heal(outcome, percent(turn.maxHP, 10), turn.maxHP);
    }
  } else if (state.skill === "花守りのキャット夫人" && atLeast(turn.hp, turn.maxHP, 90)) {
    grantShield(state, percent(turn.maxHP, 8), outcome);
  } else if (state.skill === "屋台ねずみチュロ" && state.armed) {
    state.armed = false;
    outcome.prepared = false;
    heal(outcome, percent(turn.maxHP, 9), turn.maxHP);
  } else if (state.skill === "星祭りの織姫" && state.shield > 0 && use(state, 1)) {
    heal(outcome, percent(turn.maxHP, 6), turn.maxHP);
  } else if (state.skill === "吸血鬼ラオン" && atMost(turn.enemyHP, turn.enemyMaxHP, 30) && use(state, 3)) {
    heal(outcome, percent(turn.maxHP, 7), turn.maxHP);
  } else if (state.skill === "雪遊びパンダ" && atMost(turn.hp, turn.maxHP, 50) && use(state, 2)) {
    heal(outcome, percent(turn.maxHP, 9), turn.maxHP);
  } else if (state.skill === "流星灯ナギ" && state.streak >= 3 && use(state, 2)) {
    heal(outcome, percent(turn.maxHP, 7), turn.maxHP);
  }
}

function applyIncomingSkill(state, turn, damage, priorStreak, outcome) {
  const low = atMost(turn.hp, turn.maxHP, 50);
  let reduction = state.guardHits > 0 ? state.guardPercent : 0;
  if (state.guardHits > 0) {
    state.guardHits -= 1;
    if (state.skill === "応龍" || state.skill === "鬼面クラゲ・ルミ") { state.charges = 1; }
  }
  if (state.skill === "ネッキー" && state.incomingHits === 1) {
    reduction = 50;
  } else if (state.skill === "ライム兄" && low) {
    reduction = 20;
  } else if (state.skill === "メカドック" && state.incomingHits <= 2) {
    reduction = 30;
  } else if (state.skill === "不動明王" && atMost(turn.hp, turn.maxHP, 30)) {
    reduction = 35;
  } else if (state.skill === "朱雀の雛 スザク丸" && priorStreak >= 2 && use(state, 2)) {
    reduction = 40;
  } else if (state.skill === "玄武の童 ゲンブ" && turn.hp === turn.maxHP) {
    reduction = 45;
  } else if (state.skill === "ヨロイエビ ガンゾ" && state.incomingHits <= 3) {
    reduction = 55 - state.incomingHits * 15;
  } else if (state.skill === "影鬼クロベ" && atMost(turn.hp, turn.maxHP, 40) && use(state, 1)) {
    reduction = 65;
  } else if (state.skill === "桜風神次郎" && state.lastMilestone === state.questionCount - 1 && use(state, 2)) {
    reduction = 70;
  } else if (state.skill === "提灯メカドック" && state.incomingHits === 1) {
    reduction = 35;
  } else if (state.skill === "水風船ぷくり" && atLeast(damage, turn.maxHP, 15) && use(state, 1)) {
    reduction = 50;
  } else if (state.skill === "呪術師キャット夫人" && turn.hp === turn.maxHP && use(state, 2)) {
    reduction = 55;
  } else if (state.skill === "雪だるまノエル" && state.questionCount === 1) {
    reduction = 30;
  } else if (state.skill === "聖夜守護獣グラン" && low && use(state, 2)) {
    reduction = 40;
  } else if (state.skill === "白銀のテトラ" && state.incomingHits <= 4) {
    reduction = 18;
  } else if (state.skill === "静寂のカナタ" && state.wrongStreak === 2 && use(state, 2)) {
    reduction = 65;
  } else if (state.skill === "虚空のソラ" && state.questionCount === 1) {
    reduction = 100;
  }

  let prevented = percent(damage, reduction);
  if (state.skill === "玄武" && reduction === 0 && state.armed) {
    prevented = Math.min(damage, percent(turn.maxHP, 10));
    state.armed = false;
  }
  const priorShield = state.shield;
  const absorbed = Math.min(state.shield, damage - prevented);
  state.shield -= absorbed;
  prevented += absorbed;
  let received = damage - prevented;
  if (received >= turn.hp && state.skill === "金魚すくいメロ" && use(state, 1)) {
    const halved = percent(received, 50);
    prevented += received - halved;
    received = halved;
    outcome.survived = true;
  }
  outcome.hp = Math.max(0, turn.hp - received);
  if (outcome.hp === 0) {
    applySurvivalSkill(state, turn, outcome);
  }
  outcome.prevented = prevented;
  outcome.incoming = outcome.survived && outcome.hp === 1 ? Math.min(received, Math.max(0, turn.hp - 1)) : Math.min(turn.hp, received);
  state.previousDamage = outcome.incoming;

  if (state.skill === "七福神 玉" && priorShield > 0 && state.shield === 0) { prepareCharges(state, 1, outcome); }
  if (outcome.hp <= 0) return;
  const nowLow = atMost(outcome.hp, turn.maxHP, 50);
  if (state.skill === "もりこう" && received > 0 && nowLow && use(state, 1)) {
    heal(outcome, percent(turn.maxHP, 10), turn.maxHP);
  } else if (state.skill === "ロボン" && received > 0 && use(state, 1)) {
    state.armed = true;
    outcome.prepared = true;
  } else if (state.skill === "ロボ長 バーグ" && state.armed && received > 0 && nowLow) {
    state.armed = false;
    grantShield(state, percent(turn.maxHP, 15), outcome);
  } else if (state.skill === "海皇鎧魚 ダンクル" && atLeast(outcome.incoming, turn.maxHP, 20) && !state.armed && use(state, 2)) {
    state.armed = true;
    outcome.prepared = true;
  } else if (state.skill === "白狐の福使い" && received > 0 && !low && nowLow && use(state, 1)) {
    grantShield(state, percent(turn.maxHP, 8), outcome);
    state.immediateQuestion = state.questionCount + 1;
  } else if (state.skill === "春風こもり" && nowLow && use(state, 2)) {
    heal(outcome, percent(turn.maxHP, 7), turn.maxHP);
  } else if (state.skill === "ミイラもりこう" && received > 0 && nowLow && use(state, 1)) {
    prepareCharges(state, 2, outcome);
  } else if (state.skill === "お菓子職人クッキ" && state.armed && received > 0) {
    state.armed = false;
    heal(outcome, percent(turn.maxHP, 5), turn.maxHP);
  } else if (state.skill === "万華鏡ヴェラ" && priorShield === 0 && received > 0 && state.uses < 2) {
    state.accumulatedDamage = Math.min(turn.maxHP, state.accumulatedDamage + outcome.incoming);
  }
}

function applySurvivalSkill(state, turn, outcome) {
  if (state.skill === "古代ロボ マーク" && use(state, 1)) {
    outcome.hp = 1;
    state.immediateQuestion = state.questionCount + 1;
  } else if (state.skill === "鳳凰" && use(state, 1)) {
    outcome.hp = Math.max(1, percent(turn.maxHP, 16));
  } else if (state.skill === "桜舞う鳳凰" && use(state, 1)) {
    outcome.hp = Math.max(1, percent(turn.maxHP, 10));
    state.immediateQuestion = state.questionCount + 1;
  } else if (state.skill === "聖夜の鳳凰" && use(state, 1)) {
    outcome.hp = 1;
    grantShield(state, percent(turn.maxHP, 18), outcome);
  } else if (state.skill === "時護神クロノア" && use(state, 1)) {
    outcome.hp = 1;
    state.storedHP = turn.hp;
    state.immediateQuestion = state.questionCount + 1;
  } else if (state.skill === "金魚すくいメロ" && outcome.survived) {
    outcome.hp = 1;
  } else {
    return;
  }
  outcome.survived = true;
  if (outcome.hp > 1) { outcome.recovered = outcome.hp; }
}

module.exports = {startSkill, skillView, resolveSkillTurn, useChargedSkill};
