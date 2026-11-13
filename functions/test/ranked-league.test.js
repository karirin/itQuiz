/* global fetch */
const assert = require("node:assert/strict");
const test = require("node:test");
const {buildRankedLeague, rankFor, makeQuiz, resultFor, pickOpponent} = require("../ranked-league");
const bank = require("../ranked-league-questions.json");

test("rank thresholds and all three outcomes preserve the LP floor", () => {
  assert.deepEqual([0, 99, 100, 299, 300, 599, 600, 999, 1000].map(rankFor), [0, 0, 1, 1, 2, 2, 3, 3, 4]);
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

  async function addUser(uid, avatar = "ネッキー") {
    const email = `${uid}@league.test`;
    const password = "test-password-only";
    await getAuth(app).createUser({uid, email, password});
    await db.ref(`users/${uid}`).set({
      userName: "Private player name", userMoney: 100,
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
    await Promise.all([addUser(defender), addUser(challenger, "private name"), addUser(third)]);
    await call(null, "quizLobby", {}, 401);
    await call(null, "quizLeaderboard", {}, 401);
    assert.equal((await call(defender, "quizLobby", {}, 400)).message, "LEAGUE_NOT_OPEN");
    await store.doc("rankedLeagueRelease/current").set({active: true});
    await call(defender, "ranking", {}, 400);
    await players.doc(defender).set({lp: 102, rank: 1});
    await players.doc(challenger).set({lp: 90, rank: 0});

    const first = await call(defender, "beginQuiz");
    assert.equal(first.status, "answering");
    assert.equal(first.opponent, null);
    assert.equal(first.questions.length, 5);
    assert.deepEqual(Object.keys(first.questions[0]), ["prompt", "choices"]);
    assert.equal(first.profile.name.includes("Private player name"), false);
    const firstChoices = answers(first, 2);
    await call(challenger, "submitQuiz", {matchID: first.id, choices: firstChoices}, 400);
    assert.equal((await call(defender, "submitQuiz", {matchID: first.id, choices: firstChoices})).status, "waiting");

    const [second, retry] = await Promise.all([call(challenger, "beginQuiz"), call(challenger, "beginQuiz")]);
    assert.equal(second.id, retry.id);
    assert.equal(second.opponent.name, first.profile.name);
    assert.equal(second.profile.avatarName, "ネッキー");
    assert.deepEqual(second.questions, first.questions);
    assert.equal((await call(defender, "cancelQuiz", {matchID: first.id})).status, "waiting");
    const thirdRun = await call(third, "beginQuiz");
    assert.equal(thirdRun.opponent, null);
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
    assert.deepEqual(winner.result, resultFor(3, 2, 90));
    assert.equal(winner.questions.length, 0);
    assert.deepEqual(winner.review.map((question) => question.selected), submission.choices);
    const saved = await call(defender, "quizLobby");
    assert.equal(saved.standings.lp, 92);
    assert.equal(saved.standings.rank, 0);
    assert.equal(saved.run.status, "lost");
    assert.equal(saved.run.defense, true);
    assert.deepEqual(saved.latest.result, resultFor(2, 3, 102));
    assert.equal(saved.latest.defense, true);
    assert.equal(saved.latest.opponent.name, second.profile.name);
    assert.deepEqual(await call(defender, "quizHistory"), {rows: [saved.latest], nextCursor: null});
    const ownHistory = await call(challenger, "quizHistory");
    assert.equal(ownHistory.rows.length, 1);
    assert.equal(ownHistory.rows[0].defense, false);
    await call(challenger, "quizHistory", {cursor: first.id}, 404);
    await call(third, "quizHistory", {cursor: first.id}, 404);

    const initialRanking = await call(defender, "quizLeaderboard");
    assert.deepEqual(initialRanking.personal, {position: 2, lp: 92});
    assert.deepEqual(initialRanking.rows.map(({position, lp, isCurrentUser}) => [position, lp, isCurrentUser]),
        [[1, 110, false], [2, 92, true]]);
    for (const row of initialRanking.rows) {
      assert.deepEqual(Object.keys(row).sort(), ["avatarName", "id", "isCurrentUser", "lp", "name", "position"]);
      assert.match(row.id, /^[0-9a-f]{16}$/);
      assert.match(row.name, /^対戦者 [0-9A-F]{8}$/);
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
    assert.equal((await callLocal(defender, "quizLobby")).standings.lp, 92);
    const afterRematch = await call(defender, "quizLeaderboard");
    assert.deepEqual(afterRematch, initialRanking);

    const removedDefense = await callLocal(third, "beginQuiz");
    await callLocal(third, "submitQuiz", {matchID: removedDefense.id, choices: answers(removedDefense, 1)});
    const reserved = await callLocal(challenger, "beginQuiz");
    assert.equal(reserved.opponent.name, removedDefense.profile.name);
    await getAuth(app).updateUser(third, {disabled: true});
    const unsettled = await callLocal(challenger, "submitQuiz", {matchID: reserved.id, choices: answers(reserved, 5)});
    assert.equal(unsettled.status, "expired");
    assert.equal((await callLocal(challenger, "quizLobby")).standings.lp, 110);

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
      batch.set(players.doc(`ranking-test-${index}`), {lp: index < 20 ? 200 : 92});
    }
    await batch.commit();
    const fullRanking = await call(defender, "quizLeaderboard");
    assert.equal(fullRanking.rows.length, 20);
    assert.ok(fullRanking.rows.every((row) => row.position === 1 && row.lp === 200));
    assert.deepEqual(fullRanking.personal, {position: 22, lp: 92});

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
  const api = buildRankedLeague({db, firestore: () => store, auth: () => auth});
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
      await db.ref(`users/${uid}`).set({userName: "非公開", featuredAvatar: {name: "ネッキー"}});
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
    assert.match(match.opponent.name, /^対戦者 [0-9A-F]{6}$/);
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
    assert.equal(started.battle.opponent.maxHP, 208);
    assert.equal(started.battle.opponent.attack, 58);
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
    assert.deepEqual((await call(attacker, "quizLobby")).battle, battle);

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
    assert.equal(afterDefense.latest.result.outcome, "lost");
    assert.equal(afterDefense.latest.result.remainingHP, 0);
    assert.equal((await call(student, "quizHistory")).rows.filter((row) => row.id === battle.id).length, 1);
    assert.equal((await call(attacker, "quizHistory")).rows.filter((row) => row.id === battle.id).length, 1);

    let losingBattle = (await call(attacker, "beginBattle", {requestID: "hp-battle-loss"})).battle;
    while (losingBattle.status === "active") losingBattle = (await play(losingBattle, false)).battle;
    assert.equal(losingBattle.result.outcome, "lost");
    assert.equal(losingBattle.playerHP, 0);
    assert.equal(losingBattle.result.lpAfter - losingBattle.result.lpBefore, -10);
    assert.equal((await call(student, "quizLobby")).standings.lp, 87);

  } finally {
    await deleteApp(app);
  }
});
