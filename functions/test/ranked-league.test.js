/* global fetch */
const assert = require("node:assert/strict");
const test = require("node:test");
const {buildRankedLeague, rankFor, makeQuiz, resultFor, pickOpponent} = require("../ranked-league");
const {startSkill, skillView, resolveSkillTurn, useChargedSkill} = require("../ranked-league-skills");
const bank = require("../ranked-league-questions.json");

test("rank thresholds and all three outcomes preserve the LP floor", () => {
  assert.deepEqual([0, 199, 200, 599, 600, 1199, 1200, 1999, 2000].map(rankFor), [0, 0, 1, 1, 2, 2, 3, 3, 4]);
  assert.deepEqual(resultFor(3, 2, 280), {outcome: "won", correct: 3, opponentCorrect: 2, lpBefore: 280, lpAfter: 300});
  assert.deepEqual(resultFor(2, 3, 4), {outcome: "lost", correct: 2, opponentCorrect: 3, lpBefore: 4, lpAfter: 0});
  assert.deepEqual(resultFor(5, 5, 310), {outcome: "draw", correct: 5, opponentCorrect: 5, lpBefore: 310, lpAfter: 310});
});

test("both players can be given the same five distinct questions with correct shuffled answers", () => {
  const quiz = makeQuiz();
  assert.equal(quiz.length, 5);
  assert.equal(new Set(quiz.map(({prompt}) => prompt)).size, 5);
  for (const question of quiz) {
    const source = bank.find(({prompt}) => prompt === question.prompt);
    assert.equal(question.choices[question.correctAnswerIndex], source.choices[source.correctAnswerIndex]);
  }
});

test("the next battle skips the previous opponent unless nobody else is available", () => {
  const last = {uid: "last"};
  const other = {uid: "other"};
  assert.equal(pickOpponent([last, other], "last"), other);
  assert.equal(pickOpponent([other, last], "last"), other);
  assert.equal(pickOpponent([last], "last"), last);
  assert.equal(pickOpponent([last, other], undefined), last);
  assert.equal(pickOpponent([], "last"), null);
});

const projectId = process.env.LEAGUE_TEST_PROJECT;

test("league skills charge on answers, can be spent without answering, and preserve passive effects", () => {
  const battle = {player: {maxHP: 100, attack: 40}, opponent: {maxHP: 200, attack: 50}, playerHP: 100, opponentHP: 200};
  battle.skill = startSkill("ピョン吉", battle.player.maxHP);
  assert.equal(useChargedSkill(battle), null);
  Object.assign(battle, resolveSkillTurn(battle, true));
  assert.equal(skillView(battle.skill).attackGaugeProgress, 1 / 3);
  Object.assign(battle, resolveSkillTurn(battle, false));
  assert.equal(skillView(battle.skill).attackGaugeProgress, 0);
  for (let index = 0; index < 3; index++) Object.assign(battle, resolveSkillTurn(battle, true));
  assert.equal(battle.opponentHP, 40);
  assert.equal(skillView(battle.skill).canUseChargedAttack, true);
  Object.assign(battle, useChargedSkill(battle));
  assert.equal(battle.opponentHP, 22);
  assert.equal(battle.skill.activation.followup, 18);
  assert.equal(battle.skill.questionCount, 5);
  assert.equal(useChargedSkill(battle), null);

  battle.skill = startSkill("ネッキー", battle.player.maxHP);
  const reduced = resolveSkillTurn(battle, false);
  assert.equal(reduced.playerHP, 25);
  assert.equal(reduced.received, 25);
  assert.equal(reduced.skill.activation.prevented, 25);
  assert.equal(resolveSkillTurn({...battle, ...reduced}, false).playerHP, 0);

  battle.skill = startSkill("七福神 玉", battle.player.maxHP);
  assert.equal(skillView(battle.skill).shield, 12);
  assert.equal(resolveSkillTurn(battle, false).received, 38);

  battle.skill = startSkill("時護神クロノア", battle.player.maxHP);
  const survived = resolveSkillTurn(battle, false);
  assert.equal(survived.playerHP, 1);
  assert.equal(survived.skill.activation.survived, true);
  assert.equal(resolveSkillTurn({...battle, ...survived}, true).playerHP, 21);
});

test("league keeps total-answer charge through a miss and a full gauge until it is spent", () => {
  const battle = {player: {maxHP: 100, attack: 40}, opponent: {maxHP: 200, attack: 25}, playerHP: 100, opponentHP: 200};
  battle.skill = startSkill("メカマウス", battle.player.maxHP);
  Object.assign(battle, resolveSkillTurn(battle, true));
  assert.equal(skillView(battle.skill).attackGaugeProgress, 0.5);
  Object.assign(battle, resolveSkillTurn(battle, false));
  assert.equal(skillView(battle.skill).attackGaugeProgress, 0.5);
  Object.assign(battle, resolveSkillTurn(battle, true));
  Object.assign(battle, resolveSkillTurn(battle, false));
  assert.equal(skillView(battle.skill).attackGaugeProgress, 1);
  assert.equal(battle.opponentHP, 120);
  Object.assign(battle, useChargedSkill(battle));
  assert.equal(battle.opponentHP, 112);
  assert.equal(skillView(battle.skill).attackGaugeProgress, 0);
});

test("real accounts, offline defense, retries, cancellation, expiry, and private history", {skip: !projectId}, async () => {
  assert.match(projectId, /^demo-/);
  for (const name of ["FIREBASE_AUTH_EMULATOR_HOST", "FIREBASE_DATABASE_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST"]) {
    assert.match(process.env[name] || "", /^(127\.0\.0\.1|localhost):\d+$/, name);
  }
  const {initializeApp, deleteApp} = require("firebase-admin/app");
  const {getAuth} = require("firebase-admin/auth");
  const {getDatabase} = require("firebase-admin/database");
  const {getFirestore, Timestamp} = require("firebase-admin/firestore");
  const app = initializeApp({projectId, databaseURL: `https://${projectId}-default-rtdb.firebaseio.com`});
  const db = getDatabase(app);
  const store = getFirestore(app);
  const players = store.collection("rankedLeagueQuizPlayers");
  const defender = "offline-defender";
  const challenger = "challenger";
  const third = "third";
  let time = Date.now();
  const local = buildRankedLeague({db, firestore: () => store, auth: () => getAuth(app), now: () => time});
  const endpoint = `http://127.0.0.1:5001/${projectId}/us-central1/rankedLeagueQuiz`;
  const tokens = {};

  async function call(uid, action, data = {}, expected = 200) {
    const headers = {"Content-Type": "application/json"};
    if (uid) headers.Authorization = `Bearer ${tokens[uid]}`;
    const response = await fetch(endpoint, {method: "POST", headers, body: JSON.stringify({data: {action, ...data}})});
    const payload = await response.json();
    assert.equal(response.status, expected, JSON.stringify(payload));
    return expected === 200 ? payload.result : payload.error;
  }

  function answers(run, score) {
    return run.questions.map(({prompt, choices}, index) => {
      const source = bank.find((question) => question.prompt === prompt);
      const correct = choices.indexOf(source.choices[source.correctAnswerIndex]);
      assert.ok(correct >= 0);
      return index < score ? correct : (correct + 1) % choices.length;
    });
  }

  async function addUser(uid, avatar = "ネッキー", userName = "") {
    const email = `${uid}@league.test`;
    const password = "test-password-only";
    await getAuth(app).createUser({uid, email, password});
    await db.ref(`users/${uid}`).set({
      userName, userMoney: 100,
      usedAvatarName: avatar, avatars: {equipped: {name: avatar, usedFlag: 1}},
    });
    const response = await fetch(
        `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=test`,
        {method: "POST", headers: {"Content-Type": "application/json"},
          body: JSON.stringify({email, password, returnSecureToken: true})},
    );
    tokens[uid] = (await response.json()).idToken;
    assert.ok(tokens[uid]);
  }

  try {
    await Promise.all([
      addUser(defender, "ネッキー", "守り手"), addUser(challenger, "private name", "挑戦者"), addUser(third),
    ]);
    await call(null, "quizLobby", {}, 401);
    await call(null, "quizLeaderboard", {}, 401);
    assert.equal((await call(defender, "quizLobby", {}, 400)).message, "LEAGUE_NOT_OPEN");
    await store.doc("rankedLeagueRelease/current").set({active: true});
    await call(defender, "ranking", {}, 400);
    await players.doc(defender).set({lp: 202, rank: 1});
    await players.doc(challenger).set({lp: 190, rank: 0});

    const first = await call(defender, "beginQuiz");
    assert.equal(first.status, "answering");
    assert.equal(first.opponent, null);
    assert.equal(first.questions.length, 5);
    assert.deepEqual(Object.keys(first.questions[0]), ["prompt", "choices"]);
    assert.equal(first.profile.name, "守り手");
    const firstChoices = answers(first, 2);
    await call(challenger, "submitQuiz", {matchID: first.id, choices: firstChoices}, 400);
    assert.equal((await call(defender, "submitQuiz", {matchID: first.id, choices: firstChoices})).status, "waiting");

    const [second, retry] = await Promise.all([call(challenger, "beginQuiz"), call(challenger, "beginQuiz")]);
    assert.equal(second.id, retry.id);
    assert.equal(second.opponent.name, first.profile.name);
    assert.equal(second.profile.name, "挑戦者");
    assert.equal(second.profile.avatarName, "ネッキー");
    assert.deepEqual(second.questions, first.questions);
    assert.equal((await call(defender, "cancelQuiz", {matchID: first.id})).status, "waiting");
    const thirdRun = await call(third, "beginQuiz");
    assert.equal(thirdRun.opponent, null);
    assert.match(thirdRun.profile.name, /^対戦者 [0-9A-F]{6}$/);
    await call(third, "cancelQuiz", {matchID: thirdRun.id});

    const firestoreResponse = await fetch(
        `http://${process.env.FIRESTORE_EMULATOR_HOST}/v1/projects/${projectId}/databases/(default)/documents/rankedLeagueQuizPlayers/${defender}`,
        {headers: {Authorization: `Bearer ${tokens[defender]}`}},
    );
    assert.equal(firestoreResponse.status, 403);
    await call(challenger, "submitQuiz", {matchID: second.id, choices: [4, 0, 0, 0, 0]}, 400);

    // The defender makes no requests while the challenger submits the result.
    const submission = {matchID: second.id, choices: answers(second, 3)};
    const [winner, repeated] = await Promise.all([
      call(challenger, "submitQuiz", submission), call(challenger, "submitQuiz", submission),
    ]);
    assert.deepEqual(winner, repeated);
    assert.deepEqual(winner.result, resultFor(3, 2, 190));
    assert.equal(winner.questions.length, 0);
    assert.deepEqual(winner.review.map((question) => question.selected), submission.choices);
    const saved = await call(defender, "quizLobby");
    assert.deepEqual(saved.standings, {lp: 192, rank: 0, rankMinimum: 0, nextRankMinimum: 200});
    assert.deepEqual((await call(challenger, "quizLobby")).standings,
        {lp: 210, rank: 1, rankMinimum: 200, nextRankMinimum: 600});
    assert.equal(saved.run.status, "lost");
    assert.equal(saved.run.defense, true);
    assert.deepEqual(saved.latest.result, resultFor(2, 3, 202));
    assert.equal(saved.latest.defense, true);
    assert.equal(saved.latest.opponent.name, second.profile.name);
    assert.deepEqual(await call(defender, "quizHistory"), {rows: [saved.latest], nextCursor: null});
    const ownHistory = await call(challenger, "quizHistory");
    assert.equal(ownHistory.rows.length, 1);
    assert.equal(ownHistory.rows[0].defense, false);
    await call(challenger, "quizHistory", {cursor: first.id}, 404);
    await call(third, "quizHistory", {cursor: first.id}, 404);

    const initialRanking = await call(defender, "quizLeaderboard");
    assert.deepEqual(initialRanking.personal, {position: 2, lp: 192});
    assert.deepEqual(initialRanking.rows.map(({position, lp, isCurrentUser, name}) => [position, lp, isCurrentUser, name]),
        [[1, 210, false, "挑戦者"], [2, 192, true, "守り手"]]);
    for (const row of initialRanking.rows) {
      assert.deepEqual(Object.keys(row).sort(), ["avatarName", "id", "isCurrentUser", "lp", "name", "position"]);
      assert.match(row.id, /^[0-9a-f]{16}$/);
    }
    assert.equal((await call(third, "quizLeaderboard")).personal, null);

    const callLocal = (uid, action, data = {}) => local({auth: {uid}, data: {action, ...data}});
    const nextDefense = await callLocal(defender, "beginQuiz");
    await callLocal(defender, "submitQuiz", {matchID: nextDefense.id, choices: answers(nextDefense, 5)});
    const abandoned = await callLocal(challenger, "beginQuiz");
    await callLocal(challenger, "cancelQuiz", {matchID: abandoned.id});
    assert.equal((await callLocal(defender, "quizLobby")).run.canCancel, true);
    const expired = await callLocal(challenger, "beginQuiz");
    time = expired.expiresAtMillis;
    assert.equal((await callLocal(challenger, "submitQuiz", {matchID: expired.id, choices: answers(expired, 5)})).status, "expired");
    const draw = await callLocal(challenger, "beginQuiz");
    assert.equal((await callLocal(challenger, "submitQuiz", {matchID: draw.id, choices: answers(draw, 5)})).status, "draw");
    assert.equal((await callLocal(defender, "quizLobby")).standings.lp, 192);
    const afterRematch = await call(defender, "quizLeaderboard");
    assert.deepEqual(afterRematch, initialRanking);
    const challengerName = db.ref(`users/${challenger}/userName`);
    await challengerName.set("  新しい挑戦者  ");
    const renamed = (await call(defender, "quizLeaderboard")).rows[0];
    assert.deepEqual(renamed, {...initialRanking.rows[0], name: "新しい挑戦者"});

    // A bronze player can match a silver defender still indexed under the old gold rank.
    await players.doc(challenger).update({lp: 190, rank: 0});
    await players.doc(third).update({lp: 350, rank: 2});
    assert.equal((await callLocal(third, "quizLobby")).standings.rank, 1);
    const removedDefense = await callLocal(third, "beginQuiz");
    const waiting = await callLocal(third, "submitQuiz", {matchID: removedDefense.id, choices: answers(removedDefense, 1)});
    await players.doc(third).update({queueKey: 20_000_000_000_000 + waiting.expiresAtMillis});
    const reserved = await callLocal(challenger, "beginQuiz");
    assert.equal(reserved.opponent.name, removedDefense.profile.name);
    await getAuth(app).updateUser(third, {disabled: true});
    const unsettled = await callLocal(challenger, "submitQuiz", {matchID: reserved.id, choices: answers(reserved, 5)});
    assert.equal(unsettled.status, "expired");
    assert.equal((await callLocal(challenger, "quizLobby")).standings.lp, 190);

    for (let index = 0; index < 29; index++) {
      await players.doc(defender).collection("quizHistory").doc(`older-${index}`).set({
        defense: true, opponent: saved.latest.opponent, result: saved.latest.result,
        finishedAt: Timestamp.fromMillis(1_000 + index),
      });
    }
    const page = await call(defender, "quizHistory");
    assert.equal(page.rows.length, 30);
    assert.ok(page.nextCursor);
    assert.equal((await call(defender, "quizHistory", {cursor: page.nextCursor})).rows.length, 1);

    const batch = store.batch();
    for (let index = 0; index < 22; index++) {
      batch.set(players.doc(`ranking-test-${index}`), {lp: index < 20 ? 400 : 192});
    }
    await batch.commit();
    const fullRanking = await call(defender, "quizLeaderboard");
    assert.equal(fullRanking.rows.length, 10);
    assert.ok(fullRanking.rows.every((row) => row.position === 1 && row.lp === 400 && row.name === "対戦者"));
    assert.deepEqual(fullRanking.personal, {position: 22, lp: 192});

    // Keep the list bounded when scores differ, including a tie across the cutoff.
    const distinctScores = store.batch();
    for (let index = 0; index < 22; index++) {
      distinctScores.update(players.doc(`ranking-test-${index}`), {lp: 1_000 - Math.min(index, 9) * 10});
    }
    await distinctScores.commit();
    const topTen = await call(defender, "quizLeaderboard");
    assert.deepEqual(topTen.rows.map(({lp}) => lp), [1_000, 990, 980, 970, 960, 950, 940, 930, 920, 910]);
    assert.deepEqual(topTen.rows.map(({position}) => position), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    assert.deepEqual(topTen.personal, {position: 24, lp: 192});

    await db.ref(`leagueResults/${defender}/2026-W45`).set({rewardCoins: 300, finalizedAt: 1});
    assert.deepEqual(await call(defender, "pendingRewards"), {rewards: [{season: "2026-W45", coins: 300}]});
    await call(defender, "claimReward", {season: "2026-W45"});
    await call(defender, "claimReward", {season: "2026-W45"});
    assert.equal((await db.ref(`users/${defender}/userMoney`).get()).val(), 400);
    assert.deepEqual(await call(defender, "pendingRewards"), {rewards: []});
  } finally {
    await deleteApp(app);
  }
});

test("random matches use real study scores and settle both sides for league participants", {skip: !projectId}, async () => {
  const {initializeApp, deleteApp} = require("firebase-admin/app");
  const {getAuth} = require("firebase-admin/auth");
  const {getDatabase} = require("firebase-admin/database");
  const {getFirestore} = require("firebase-admin/firestore");
  const isolatedProject = `${projectId}-random`;
  assert.match(isolatedProject, /^demo-/);
  for (const name of ["FIREBASE_AUTH_EMULATOR_HOST", "FIREBASE_DATABASE_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST"]) {
    assert.match(process.env[name] || "", /^(127\.0\.0\.1|localhost):\d+$/, name);
  }
  const app = initializeApp({projectId: isolatedProject, databaseURL: `https://${isolatedProject}-default-rtdb.firebaseio.com`},
      "random-league");
  const db = getDatabase(app);
  const store = getFirestore(app);
  const auth = getAuth(app);
  let time = Date.now();
  const api = buildRankedLeague({db, firestore: () => store, auth: () => auth, now: () => time});
  const call = (uid, action, data = {}) => api({auth: {uid}, data: {action, ...data}});
  const attacker = "random-attacker";
  const student = "random-student";
  const players = store.collection("rankedLeagueQuizPlayers");
  const allCorrect = (run) => run.questions.map(({prompt, choices}) => {
    const source = bank.find((question) => question.prompt === prompt);
    return choices.indexOf(source.choices[source.correctAnswerIndex]);
  });

  try {
    await store.doc("rankedLeagueRelease/current").set({active: true});
    await Promise.all([attacker, student, "disabled-student"].map(async (uid) => {
      await auth.createUser({uid, disabled: uid === "disabled-student"});
      const userName = uid === student ? " まなび隊 " : "クイズ隊";
      await db.ref(`users/${uid}`).set({userName, featuredAvatar: {name: "ネッキー"}});
    }));
    await db.ref("rates/disabled-student").set({regular: {answer: 10, correct: 10}});
    await db.ref(`rates/${attacker}`).set({regular: {answer: 10, correct: 10}});
    await assert.rejects(call(attacker, "beginRandomQuiz"), {message: "NO_LEAGUE_OPPONENT"});
    assert.equal((await call(attacker, "quizLobby")).run, null);

    // A draft from the old queue is replaced once a real opponent is available.
    const legacyDraft = await call(attacker, "beginQuiz");
    await db.ref(`rates/${student}`).set({regular: {answer: 8, correct: 4},
      second: {answer: 2, correct: 2}, _analysisDays: {answer: 100, correct: 100}});
    const [match, retried] = await Promise.all([call(attacker, "beginRandomQuiz"), call(attacker, "beginRandomQuiz")]);
    assert.equal(retried.id, match.id);
    assert.notEqual(match.id, legacyDraft.id);
    assert.equal(match.usesLearningScore, true);
    assert.equal(match.opponent.name, "まなび隊");
    assert.equal(match.result, null);
    assert.deepEqual(Object.keys(match.questions[0]), ["prompt", "choices"]);
    const first = await call(attacker, "submitQuiz", {matchID: match.id, choices: allCorrect(match)});
    assert.deepEqual(first.result, resultFor(5, 3, 0));
    assert.equal((await players.doc(student).get()).exists, false);
    assert.deepEqual((await call(student, "quizHistory")).rows, []);

    // A completed league participant can be defended against while offline.
    const defense = await call(student, "beginRandomQuiz");
    await call(student, "submitQuiz", {matchID: defense.id, choices: allCorrect(defense)});
    const defenseRef = players.doc(student);
    await defenseRef.update({lp: 104, rank: 1});
    const pending = await call(student, "beginQuiz");
    const next = await call(attacker, "beginRandomQuiz");
    const submit = {matchID: next.id, choices: allCorrect(next)};
    const [winner, repeated] = await Promise.all([call(attacker, "submitQuiz", submit), call(attacker, "submitQuiz", submit)]);
    assert.deepEqual(repeated, winner);
    const saved = await call(student, "quizLobby");
    assert.equal(saved.run.id, pending.id);
    assert.equal(saved.standings.lp, 94);
    assert.equal(saved.latest.defense, true);
    assert.equal(saved.latest.usesLearningScore, true);
    assert.deepEqual(saved.latest.result, resultFor(3, 5, 104));
    assert.equal((await call(student, "quizHistory")).rows.filter((row) => row.defense).length, 1);
    // A new HP battle uses the real companion without requiring a submitted quiz.
    await db.ref(`users/${student}/level`).set(64);
    await db.ref(`users/${student}/featuredAvatar`).update({attack: 100, otomoExperience: 650});
    await db.ref(`rates/${student}`).remove();
    const open = {requestID: "hp-battle-request"};
    const [started, retry] = await Promise.all([call(attacker, "beginBattle", open), call(attacker, "beginBattle", open)]);
    assert.equal(started.battle.id, retry.battle.id);
    assert.deepEqual(started.battle.opponent, {name: "まなび隊", avatarName: "ネッキー", maxHP: 208, attack: 58});
    assert.equal(started.battle.opponentHP, 208);
    assert.deepEqual(Object.keys(started.battle.question), ["prompt", "choices"]);
    assert.equal(started.battle.opponentID, undefined);
    assert.equal(started.battle.status, "active");

    const play = (battle, correct) => {
      const [choice] = allCorrect({questions: [battle.question]});
      return call(attacker, "answerBattle", {matchID: battle.id, turn: battle.turn,
        choice: correct ? choice : (choice + 1) % battle.question.choices.length});
    };
    let battle = (await play(started.battle, false)).battle;
    assert.equal(battle.lastTurn.received, started.battle.opponent.attack);
    assert.equal(battle.playerHP, started.battle.playerHP - started.battle.opponent.attack);
    assert.equal(battle.opponentHP, started.battle.opponentHP);
    assert.deepEqual((await play(started.battle, false)).battle, battle);

    const prompts = new Set([started.battle.question.prompt]);
    for (let index = 0; index < 5; index++) {
      assert.equal(prompts.has(battle.question.prompt), false);
      prompts.add(battle.question.prompt);
      const previousHP = battle.opponentHP;
      battle = (await play(battle, true)).battle;
      assert.equal(battle.status, "active");
      assert.equal(battle.lastTurn.dealt, previousHP - battle.opponentHP);
      assert.equal(battle.lastTurn.received, 0);
    }
    while (battle.opponentHP > battle.player.attack) battle = (await play(battle, true)).battle;
    const [won, duplicate] = await Promise.all([play(battle, true), play(battle, true)]);
    assert.deepEqual(won, duplicate);
    assert.equal(won.battle.status, "won");
    assert.equal(won.battle.opponentHP, 0);
    assert.equal(won.battle.question, null);
    assert.equal(won.battle.result.lpAfter - won.battle.result.lpBefore, 30);
    const afterDefense = await call(student, "quizLobby");
    assert.equal(afterDefense.standings.lp, 84);
    assert.equal(afterDefense.latest.defense, true);
    assert.equal(afterDefense.latest.opponent.name, "クイズ隊");
    assert.equal(afterDefense.latest.result.outcome, "lost");
    assert.equal(afterDefense.latest.result.remainingHP, 0);
    assert.equal((await call(student, "quizHistory")).rows.filter((row) => row.id === battle.id).length, 1);
    const attackHistory = (await call(attacker, "quizHistory")).rows.filter((row) => row.id === battle.id);
    assert.equal(attackHistory.length, 1);
    assert.deepEqual(attackHistory[0].opponent, {name: "まなび隊", avatarName: "ネッキー"});

    let losingBattle = (await call(attacker, "beginBattle", {requestID: "hp-battle-loss"})).battle;
    while (losingBattle.status === "active") losingBattle = (await play(losingBattle, false)).battle;
    assert.equal(losingBattle.result.outcome, "lost");
    assert.equal(losingBattle.playerHP, 0);
    assert.equal(losingBattle.result.lpAfter - losingBattle.result.lpBefore, -10);
    assert.equal((await call(student, "quizLobby")).standings.lp, 87);

    // Backgrounding while an answer is in flight can send a forfeit with a stale turn.
    const lpBeforeLeaving = (await call(attacker, "quizLobby")).standings.lp;
    const forfeitRequest = {requestID: "hp-battle-forfeit"};
    const quit = (await call(attacker, "beginBattle", forfeitRequest)).battle;
    const advanced = (await play(quit, true)).battle;
    assert.equal(advanced.status, "active");
    const leave = {matchID: quit.id, turn: quit.turn};
    const [forfeited, duplicateForfeit] = await Promise.all([
      call(attacker, "forfeitBattle", leave), call(attacker, "forfeitBattle", leave),
    ]);
    assert.deepEqual(duplicateForfeit, forfeited);
    assert.equal(forfeited.battle.status, "lost");
    assert.equal(forfeited.battle.forfeited, true);
    assert.equal(forfeited.battle.question, null);
    assert.equal(forfeited.battle.lastTurn, null);
    assert.equal(forfeited.standings.lp, lpBeforeLeaving - 10);
    assert.deepEqual(await play(advanced, true), forfeited);
    assert.deepEqual(await call(attacker, "beginBattle", forfeitRequest), forfeited);
    const storedForfeit = (await players.doc(attacker).get()).get("battle");
    assert.equal(storedForfeit.usedQuestions, undefined);

    // A new start request cannot resume an unfinished match or bypass its LP penalty.
    const interrupted = (await call(attacker, "beginBattle", {requestID: "hp-battle-interrupted"})).battle;
    const replaced = await call(attacker, "beginBattle", {requestID: "hp-battle-new-session"});
    assert.equal(replaced.battle.id, interrupted.id);
    assert.equal(replaced.battle.forfeited, true);
    assert.equal(replaced.standings.lp, lpBeforeLeaving - 20);
    const closed = (await call(attacker, "beginBattle", {requestID: "hp-battle-closed"})).battle;
    assert.notEqual(closed.id, interrupted.id);
    const returned = await call(attacker, "quizLobby");
    assert.equal(returned.battle.id, closed.id);
    assert.equal(returned.battle.forfeited, true);
    assert.equal(returned.battle.question, null);
    assert.equal(returned.standings.lp, lpBeforeLeaving - 30);

    // Force-quit or no connection: lobby entry settles the match, even after the deadline.
    const abandoned = (await call(attacker, "beginBattle", {requestID: "hp-battle-abandoned"})).battle;
    time += 16 * 60 * 1000;
    const [reopened, duplicateLobby] = await Promise.all([call(attacker, "quizLobby"), call(attacker, "quizLobby")]);
    assert.deepEqual(duplicateLobby.battle, reopened.battle);
    assert.equal(reopened.battle.id, abandoned.id);
    assert.equal(reopened.battle.status, "lost");
    assert.equal(reopened.battle.forfeited, true);
    assert.equal(reopened.battle.question, null);
    assert.equal(reopened.latest.id, abandoned.id);
    assert.equal(reopened.latest.result.outcome, "lost");
    assert.equal(reopened.standings.lp, returned.standings.lp - 10);
    const {rows} = await call(attacker, "quizHistory");
    for (const id of [quit.id, interrupted.id, closed.id, abandoned.id]) {
      assert.equal(rows.filter((row) => row.id === id).length, 1);
    }
    assert.equal((await call(student, "quizLobby")).standings.lp, 87);

    // Consecutive correct answers fill the visible gauge, even across a response retry.
    await db.ref(`users/${attacker}/featuredAvatar/name`).set(" ピョン吉 ");
    let gaugeBattle = (await call(attacker, "beginBattle", {requestID: "hp-battle-gauge", supportsSkills: true})).battle;
    assert.equal(gaugeBattle.skill.skill, "ピョン吉");
    assert.equal(gaugeBattle.skill.attackGaugeProgress, 0);
    for (const progress of [1 / 3, 2 / 3, 1]) {
      const previous = gaugeBattle;
      gaugeBattle = (await play(previous, true)).battle;
      assert.equal(gaugeBattle.skill.attackGaugeProgress, progress);
      assert.equal(gaugeBattle.skill.canUseChargedAttack, progress === 1);
      assert.deepEqual((await play(previous, true)).battle, gaugeBattle);
    }
    await call(attacker, "forfeitBattle", {matchID: gaugeBattle.id});

    // A charged skill can finish a match on the same question and retries settle LP only once.
    await db.ref(`users/${attacker}/featuredAvatar/name`).set("ルイーカ");
    const skilled = (await call(attacker, "beginBattle", {requestID: "hp-battle-skill", supportsSkills: true})).battle;
    const activate = (battle) => call(attacker, "useBattleSkill", {matchID: battle.id, turn: battle.turn});
    await assert.rejects(activate(skilled), {message: "SKILL_NOT_READY"});
    assert.equal(skilled.skill.skill, "ルイーカ");
    assert.equal(skilled.skill.chargedAttack, undefined);
    let charged = (await play(skilled, true)).battle;
    const [strike, retryStrike] = await Promise.all([activate(charged), activate(charged)]);
    assert.deepEqual(retryStrike, strike);
    assert.equal(strike.battle.turn, charged.turn);
    assert.deepEqual(strike.battle.question, charged.question);
    assert.equal(strike.battle.expiresAtMillis, charged.expiresAtMillis);
    assert.equal(strike.battle.opponentHP, charged.opponentHP - strike.battle.skill.activation.followup);
    assert.equal(strike.battle.skill.canUseChargedAttack, false);
    await call(attacker, "forfeitBattle", {matchID: skilled.id});

    charged = (await call(attacker, "beginBattle", {requestID: "hp-battle-skill-win", supportsSkills: true})).battle;
    charged = (await play(charged, true)).battle;
    await players.doc(attacker).update({"battle.opponentHP": 1});
    const [skillWin, repeatedWin] = await Promise.all([activate(charged), activate(charged)]);
    assert.deepEqual(repeatedWin, skillWin);
    assert.equal(skillWin.battle.status, "won");
    assert.equal(skillWin.battle.turn, charged.turn);
    assert.equal(skillWin.battle.opponentHP, 0);
    assert.equal((await call(attacker, "quizHistory")).rows.filter((row) => row.id === charged.id).length, 1);
    assert.equal((await call(student, "quizHistory")).rows.filter((row) => row.id === charged.id).length, 1);

  } finally {
    await deleteApp(app);
  }
});
