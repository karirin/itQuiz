const {createHash, randomBytes, randomInt, randomUUID} = require("node:crypto");
const {HttpsError} = require("firebase-functions/v2/https");
const {FieldPath, FieldValue} = require("firebase-admin/firestore");
const questions = require("./ranked-league-questions.json");
const companions = new Map(require("./ranked-league-companions.json").map((name) => [name.normalize(), name]));
const {startSkill, skillView, resolveSkillTurn, useChargedSkill} = require("./ranked-league-skills");
const distinctQuestions = [...new Map(questions.map((question) => [question.prompt, question])).values()];

const ranks = [0, 200, 600, 1200, 2000];
const winLP = 20;
const lossLP = 10;
const defenseWinLP = 3;
const questionCount = 5;
const answerWindow = 15 * 60 * 1000;
const defenseWindow = 24 * 60 * 60 * 1000;
const minimumAnswerWindow = 2 * 60 * 1000;
const randomOpponentPoolSize = 24;
// Keep the stored queue bands stable when promotion thresholds change.
const queueBandMinimums = [0, 100, 300, 600, 1000];
const queueBandStride = 10_000_000_000_000;
const historyPageSize = 30;
const leaderboardSize = 10;
const legacyRewards = new Set([50, 100, 300, 500]);
const seasonKey = /^\d{4}-W(?:0[1-9]|[1-4]\d|5[0-3])$/;
const identifier = /^[A-Za-z0-9_-]{1,128}$/;

function rankFor(lp) {
  return ranks.findLastIndex((minimum) => lp >= minimum);
}

function standings(lp) {
  const rank = rankFor(lp);
  return {lp, rank, rankMinimum: ranks[rank], nextRankMinimum: ranks[rank + 1] ?? null};
}

function queueBandFor(lp) {
  return queueBandMinimums.findLastIndex((minimum) => lp >= minimum);
}

function queueKey(band, expiresAt) {
  return band * queueBandStride + expiresAt;
}

function waitingQueueKey(lp, expiresAt) {
  return queueKey(queueBandFor(lp), expiresAt);
}

function shuffle(values) {
  const shuffled = [...values];
  for (let end = shuffled.length - 1; end > 0; end--) {
    const index = randomInt(end + 1);
    [shuffled[index], shuffled[end]] = [shuffled[end], shuffled[index]];
  }
  return shuffled;
}

// Prefer anyone other than the last battle's opponent; fall back when they are the only one available.
function pickOpponent(opponents, previousOpponentID) {
  return opponents.find((opponent) => opponent.uid !== previousOpponentID) ?? opponents[0] ?? null;
}

function makeQuiz() {
  return shuffle(distinctQuestions).slice(0, questionCount).map(shuffleChoices);
}

function shuffleChoices({prompt, choices, correctAnswerIndex, explanation}) {
  const order = shuffle(choices.map((_, index) => index));
  return {prompt, choices: order.map((index) => choices[index]), correctAnswerIndex: order.indexOf(correctAnswerIndex), explanation};
}

function equippedCompanion(user) {
  const owned = Object.values(user?.avatars || {});
  return owned.find((item) => item?.name && item.name === user?.usedAvatarName) ??
    owned.find((item) => item?.name && Number(item.usedFlag) === 1) ?? user?.featuredAvatar;
}

function profileFor(user, id) {
  const avatar = equippedCompanion(user);
  const avatarName = typeof avatar?.name === "string" ? avatar.name.trim().normalize() : "";
  if (!avatarName) return null;
  const userName = typeof user.userName === "string" ? user.userName.trim() : "";
  return {name: userName || `対戦者 ${id.slice(0, 6).toUpperCase()}`,
    avatarName: companions.get(avatarName) ?? "ネッキー"};
}

function boundedInt(value, min, max, fallback) {
  const number = Number(value);
  return value != null && Number.isFinite(number) ? Math.min(max, Math.max(min, Math.trunc(number))) : fallback;
}

function combatant(user, id) {
  const profile = profileFor(user, id);
  if (!profile) return null;
  const avatar = equippedCompanion(user);
  // The app stores companion growth separately from the player's level.
  let experience = boundedInt(avatar.otomoExperience, 0, 34_300, 0);
  let companionLevel = 1;
  for (let cost = 100; companionLevel < 50 && experience >= cost; cost += 25) {
    experience -= cost;
    companionLevel++;
  }
  const trainedAttack = Math.round(boundedInt(avatar.attack, 1, 2_000, 20) * (1 + (companionLevel - 1) * 0.02));
  return {...profile, maxHP: 100 + 18 * Math.floor(Math.log2(boundedInt(user.level, 1, 9_999, 1))),
    attack: Math.round(16 + 4 * Math.sqrt(trainedAttack))};
}

function nextBattleQuestion(usedQuestions = []) {
  const eligible = distinctQuestions.filter(({id}) => !usedQuestions.includes(id));
  const pool = eligible.length ? eligible : distinctQuestions;
  const source = pool[randomInt(pool.length)];
  return {usedQuestions: [...(eligible.length ? usedQuestions : []), source.id], question: shuffleChoices(source)};
}

function activeBattle(battle, time) {
  return battle?.status === "active" && battle.expiresAt > time;
}

function battleView(battle, time) {
  if (!battle) return null;
  const {id, turn, player, opponent, playerHP, opponentHP, startingRank, victoryLP, lastTurn, result, forfeited} = battle;
  const status = battle.status === "active" && !activeBattle(battle, time) ? "expired" : battle.status;
  return {id, turn, player, opponent, playerHP, opponentHP, startingRank, victoryLP, status,
    lastTurn: lastTurn ?? null, result: result ?? null, forfeited: forfeited === true,
    skill: skillView(battle.skill), lastSkillTurn: battle.lastSkillTurn ?? null,
    expiresAtMillis: status === "active" ? battle.expiresAt : null,
    question: status === "active" ? {prompt: battle.question.prompt, choices: battle.question.choices} : null};
}

function battleResult(outcome, lp, change, remainingHP, opponentRemainingHP) {
  return {outcome, lpBefore: lp, lpAfter: Math.max(0, lp + change), remainingHP, opponentRemainingHP};
}

function learningScore(rates) {
  let answers = 0;
  let correct = 0;
  for (const [key, totals] of Object.entries(rates || {})) {
    if (key.startsWith("_") || !Number.isSafeInteger(totals?.answer) || totals.answer <= 0 ||
      !Number.isSafeInteger(totals.correct) || totals.correct < 0 || totals.correct > totals.answer) continue;
    answers += totals.answer;
    correct += totals.correct;
  }
  return answers >= questionCount ? Math.round(correct / answers * questionCount) : null;
}

function runStatus(run, now) {
  if ((run.status === "answering" || run.status === "waiting") && run.expiresAt <= now) return "expired";
  return run.status;
}

function runView(run, now) {
  if (!run) return null;
  const status = runStatus(run, now);
  return {
    id: run.id, status, expiresAtMillis: run.expiresAt, profile: run.profile,
    opponent: run.opponent ?? null, result: run.result ?? null, defense: run.wasDefense === true,
    usesLearningScore: run.usesLearningScore === true,
    review: run.review ?? [],
    canCancel: status === "answering" || (status === "waiting" && !(run.reservation?.until > now)),
    questions: status === "answering" ?
      run.questions.map(({prompt, choices}) => ({prompt, choices})) : [],
  };
}

function resultFor(points, otherPoints, lp) {
  const outcome = points === otherPoints ? "draw" : points > otherPoints ? "won" : "lost";
  const lpAfter = Math.max(0, lp + (outcome === "won" ? winLP : outcome === "lost" ? -lossLP : 0));
  return {outcome, correct: points, opponentCorrect: otherPoints, lpBefore: lp, lpAfter};
}

function buildRankedLeague({db, firestore, auth, now = Date.now}) {
  const players = () => firestore().collection("rankedLeagueQuizPlayers");
  const history = (uid) => players().doc(uid).collection("quizHistory");
  const userRef = (uid) => db.ref(`users/${uid}`);
  const legacyRef = (uid) => db.ref(`leagueResults/${uid}`);
  const readUser = async (uid) => (await userRef(uid).get()).val();

  async function canDefend(uid) {
    const [user, account] = await Promise.all([
      readUser(uid), auth().getUser(uid).catch((error) => {
        if (error.code === "auth/user-not-found") return null;
        throw error;
      }),
    ]);
    return user !== null && account !== null && !account.disabled;
  }

  function lobbyView(player, user, latest) {
    return {
      standings: standings(player?.lp ?? 0),
      hasCompanion: profileFor(user, "") !== null,
      run: runView(player?.quizRun, now()), latest,
      battle: player?.battle?.status === "active" ? null : battleView(player?.battle, now()),
    };
  }

  function historyView(doc, supportsHP) {
    const {result, opponent, defense, usesLearningScore, finishedAt} = doc.data();
    // Existing app builds require two integer scores when decoding history.
    const visibleResult = !supportsHP && result.remainingHP !== undefined ?
      {...result, correct: result.remainingHP, opponentCorrect: result.opponentRemainingHP} : result;
    return {id: doc.id, result: visibleResult, opponent, defense, usesLearningScore: usesLearningScore === true,
      finishedAtMillis: finishedAt.toMillis()};
  }

  function orderedHistory(uid) {
    return history(uid).orderBy("finishedAt", "desc").orderBy(FieldPath.documentId(), "desc");
  }

  async function lobby(uid, supportsHP) {
    const ref = players().doc(uid);
    const [snapshot, user, historySnapshot] = await Promise.all([
      ref.get(), readUser(uid), orderedHistory(uid).limit(1).get(),
    ]);
    let player = snapshot.data();
    let latest = historySnapshot;
    const battle = player?.battle;
    if (battle?.status === "active") {
      // Re-entering the lobby abandons the previous match, even after its answer window.
      player = await firestore().runTransaction(async (transaction) => {
        const saved = (await transaction.get(ref)).data();
        return saved?.battle?.id === battle.id && saved.battle.status === "active" ?
          finishBattle(transaction, ref, saved, abandonedBattle(saved.battle)) : saved;
      });
      latest = await orderedHistory(uid).limit(1).get();
    }
    // A concurrent new match belongs to its start request, never to the lobby.
    return lobbyView(player, user, latest.empty ? null : historyView(latest.docs[0], supportsHP));
  }

  async function matchHistory(uid, cursor, supportsHP) {
    let query = orderedHistory(uid);
    if (cursor !== undefined) {
      if (typeof cursor !== "string" || !identifier.test(cursor)) {
        throw new HttpsError("invalid-argument", "Invalid history cursor.");
      }
      const previous = await history(uid).doc(cursor).get();
      if (!previous.exists) throw new HttpsError("not-found", "History cursor not found.");
      query = query.startAfter(previous);
    }
    const page = await query.limit(historyPageSize + 1).get();
    const rows = page.docs.slice(0, historyPageSize).map((doc) => historyView(doc, supportsHP));
    return {rows, nextCursor: page.size > historyPageSize ? rows.at(-1).id : null};
  }

  async function leaderboard(uid) {
    const ordered = players().where("lp", ">", 0).orderBy("lp", "desc");
    const {rows, personal} = await firestore().runTransaction(async (transaction) => {
      const [leaders, player] = await Promise.all([
        transaction.get(ordered.limit(leaderboardSize).select("lp", "leaderboardAlias", "quizRun.id",
            "quizRun.profile.avatarName", "battle.player.avatarName", "leagueAvatar")),
        transaction.get(players().doc(uid)),
      ]);
      let position = 0;
      let previousLP;
      const rows = leaders.docs.map((entry, index) => {
        const lp = entry.get("lp");
        if (lp !== previousLP) position = index + 1;
        previousLP = lp;
        // Existing players can use their saved random run ID until a new run persists it.
        const aliasSource = entry.get("leaderboardAlias") ?? entry.get("quizRun.id");
        const alias = typeof aliasSource === "string" ?
          createHash("sha256").update(aliasSource).digest("hex").slice(0, 16) : `unavailable-${index}`;
        const avatar = entry.get("battle.player.avatarName") ?? entry.get("quizRun.profile.avatarName") ?? entry.get("leagueAvatar");
        return {
          playerID: entry.id, id: alias, position, lp,
          avatarName: typeof avatar === "string" ? companions.get(avatar.normalize()) ?? null : null,
          isCurrentUser: entry.id === uid,
        };
      });
      const lp = player.get("lp") ?? 0;
      const own = rows.find((entry) => entry.isCurrentUser);
      if (own) return {rows, personal: {position: own.position, lp}};
      if (lp <= 0) return {rows, personal: null};

      // Count strictly higher scores so a tie keeps its rank beyond the displayed rows.
      const above = await transaction.get(players().where("lp", ">", lp).count());
      return {rows, personal: {position: above.data().count + 1, lp}};
    }, {readOnly: true});

    // Keep profile reads outside the Firestore ranking transaction.
    const namedRows = await Promise.all(rows.map(async ({playerID, ...row}) => {
      const userName = (await userRef(playerID).child("userName").get()).val();
      const name = (typeof userName === "string" && userName.trim()) || "対戦者";
      return {...row, name};
    }));
    return {rows: namedRows, personal};
  }

  async function beginQuiz(uid) {
    const id = randomUUID();
    const ref = players().doc(uid);
    const [user, snapshot] = await Promise.all([readUser(uid), ref.get()]);
    const profile = profileFor(user, id);
    if (!profile) throw new HttpsError("failed-precondition", "SELECT_COMPANION");
    const before = snapshot.data();
    if (before?.quizRun && ["answering", "waiting"].includes(runStatus(before.quizRun, now()))) {
      return runView(before.quizRun, now());
    }

    const rank = rankFor(before?.lp ?? 0);
    const firstBand = queueBandFor(ranks[Math.max(0, rank - 1)]);
    const nextRankMinimum = ranks[rank + 2];
    const lastBand = nextRankMinimum === undefined ? queueBandMinimums.length - 1 : queueBandFor(nextRankMinimum - 1);
    const bands = Array.from({length: lastBand - firstBand + 1}, (_, offset) => firstBand + offset);
    const pools = await Promise.all(bands.map((band) => players()
        .where("queueKey", ">", queueKey(band, now() + minimumAnswerWindow))
        .where("queueKey", "<", queueKey(band + 1, 0)).limit(40).get()));
    const available = pools.flatMap((pool) => pool.docs).filter((doc) =>
      doc.id !== uid && !(doc.get("quizRun.reservation")?.until > now()));
    const candidates = [rank, rank - 1, rank + 1].flatMap((candidateRank) =>
      shuffle(available.filter((doc) => rankFor(doc.get("lp")) === candidateRank)));

    for (const candidate of [...candidates, null]) {
      if (candidate && !await canDefend(candidate.id)) continue;
      const run = await firestore().runTransaction(async (transaction) => {
        const player = (await transaction.get(ref)).data();
        const time = now();
        if (player?.quizRun && ["answering", "waiting"].includes(runStatus(player.quizRun, time))) {
          return player.quizRun;
        }
        const other = candidate ? (await transaction.get(candidate.ref)).data() : null;
        const defense = other?.quizRun;
        if (candidate && (defense?.status !== "waiting" || defense.expiresAt <= time + minimumAnswerWindow ||
          defense.reservation?.until > time || Math.abs(rankFor(player?.lp ?? 0) - rankFor(other.lp)) > 1)) return null;

        const next = {
          id, status: "answering", profile, expiresAt: time + answerWindow, questions: defense?.questions ?? makeQuiz(),
        };
        if (candidate) {
          next.expiresAt = Math.min(next.expiresAt, defense.expiresAt);
          next.opponent = defense.profile;
          next.defense = {uid: candidate.id, id: defense.id};
          transaction.update(candidate.ref, {"quizRun.reservation": {uid, id, until: next.expiresAt}});
        }
        storeRun(transaction, ref, player, next);
        return next;
      });
      if (run) return runView(run, now());
    }
  }

  function storeRun(transaction, ref, player, run) {
    transaction.set(ref, {
      lp: player?.lp ?? 0, quizRun: run, queueKey: null,
      leaderboardAlias: player?.leaderboardAlias ?? player?.quizRun?.id ?? run.id,
    }, {mergeFields: ["lp", "quizRun", "queueKey", "leaderboardAlias"]});
  }

  function resumableRandomRun(run, time) {
    const status = runStatus(run, time);
    return (status === "waiting" && run.reservation?.until > time) ||
      (status === "answering" && !!run.opponent);
  }

  async function randomOpponents(uid) {
    const source = db.ref("users").orderByKey();
    const pivot = randomBytes(16).toString("base64url");
    const after = await source.startAt(pivot).limitToFirst(randomOpponentPoolSize).get();
    const remaining = randomOpponentPoolSize - after.numChildren();
    const before = remaining ? await source.endBefore(pivot).limitToFirst(remaining).get() : null;
    const candidates = new Map();
    for (const snapshot of [after, before].filter(Boolean)) {
      snapshot.forEach((child) => {
        if (child.key === uid || !identifier.test(child.key)) return;
        const profile = combatant(child.val(), randomUUID());
        if (profile) candidates.set(child.key, profile);
      });
    }
    if (candidates.size === 0) return [];
    const accounts = await auth().getUsers([...candidates.keys()].map((uid) => ({uid})));
    return shuffle(accounts.users.filter((account) => !account.disabled))
        .map((account) => ({uid: account.uid, profile: candidates.get(account.uid)}));
  }

  async function beginRandomQuiz(uid) {
    const id = randomUUID();
    const ref = players().doc(uid);
    const [user, snapshot] = await Promise.all([readUser(uid), ref.get()]);
    const profile = profileFor(user, id);
    if (!profile) throw new HttpsError("failed-precondition", "SELECT_COMPANION");
    const before = snapshot.get("quizRun");
    if (before && resumableRandomRun(before, now())) return runView(before, now());

    for (const opponent of await randomOpponents(uid)) {
      const correct = learningScore((await db.ref(`rates/${opponent.uid}`).get()).val());
      if (correct === null) continue;
      const run = await firestore().runTransaction(async (transaction) => {
        const player = (await transaction.get(ref)).data();
        const time = now();
        if (player?.quizRun && resumableRandomRun(player.quizRun, time)) return player.quizRun;
        const next = {
          id, status: "answering", profile, expiresAt: time + answerWindow, questions: makeQuiz(),
          opponent: {name: opponent.profile.name, avatarName: opponent.profile.avatarName},
          learningDefense: {uid: opponent.uid, correct}, usesLearningScore: true,
        };
        storeRun(transaction, ref, player, next);
        return next;
      });
      return runView(run, now());
    }

    const latest = (await ref.get()).get("quizRun");
    if (latest && resumableRandomRun(latest, now())) return runView(latest, now());
    throw new HttpsError("failed-precondition", "NO_LEAGUE_OPPONENT");
  }

  function battleUpdate(player) {
    return {battle: battleView(player.battle, now()), standings: standings(player.lp)};
  }

  function existingBattle(transaction, ref, player, requestID) {
    const battle = player?.battle;
    if (!battle) return null;
    if (battle.status === "active" && (battle.requestID !== requestID || !activeBattle(battle, now()))) {
      return finishBattle(transaction, ref, player, abandonedBattle(battle));
    }
    return battle.requestID === requestID ? player : null;
  }

  async function beginBattle(uid, requestID, supportsSkills) {
    if (typeof requestID !== "string" || !identifier.test(requestID)) {
      throw new HttpsError("invalid-argument", "Invalid match identifier.");
    }
    const ref = players().doc(uid);
    const [user, snapshot] = await Promise.all([readUser(uid), ref.get()]);
    const previous = snapshot.data();
    if (previous?.battle?.requestID === requestID || previous?.battle?.status === "active") {
      const existing = await firestore().runTransaction(async (transaction) =>
        existingBattle(transaction, ref, (await transaction.get(ref)).data(), requestID));
      if (existing) return battleUpdate(existing);
    }
    const matchID = randomUUID();
    const player = combatant(user, matchID);
    if (!player) throw new HttpsError("failed-precondition", "SELECT_COMPANION");
    const opponent = pickOpponent(await randomOpponents(uid), previous?.battle?.opponentID);
    if (!opponent) throw new HttpsError("failed-precondition", "NO_LEAGUE_OPPONENT");
    return firestore().runTransaction(async (transaction) => {
      const saved = (await transaction.get(ref)).data();
      const existing = existingBattle(transaction, ref, saved, requestID);
      if (existing) return battleUpdate(existing);
      const lp = saved?.lp ?? 0;
      const defense = opponent.profile;
      const powerRatio = Math.sqrt(defense.maxHP * defense.attack / (player.maxHP * player.attack));
      const victoryLP = powerRatio < 0.85 ? 10 : powerRatio < 1.15 ? 20 : 30;
      const battle = {id: matchID, requestID, turn: 1, status: "active", expiresAt: now() + answerWindow,
        player, opponent: defense, opponentID: opponent.uid,
        playerHP: player.maxHP, opponentHP: defense.maxHP, startingRank: rankFor(lp), victoryLP, ...nextBattleQuestion()};
      if (supportsSkills) {
        const skill = startSkill(player.avatarName, player.maxHP);
        if (skill) battle.skill = skill;
      }
      transaction.set(ref, {lp, battle, leaderboardAlias: saved?.leaderboardAlias ?? saved?.quizRun?.id ?? matchID},
          {mergeFields: ["lp", "battle", "leaderboardAlias"]});
      return battleUpdate({lp, battle});
    });
  }

  function writeBattleHistory(transaction, uid, matchID, result, opponent, defense) {
    transaction.create(history(uid).doc(matchID), {result, opponent: {name: opponent.name, avatarName: opponent.avatarName},
      defense, finishedAt: FieldValue.serverTimestamp()});
  }

  function abandonedBattle(battle) {
    return {...battle, turn: battle.turn + 1, status: "lost", lastTurn: null, forfeited: true};
  }

  function finishBattle(transaction, ref, player, next, defender) {
    const {id, status, playerHP, opponentHP, victoryLP, opponent, opponentID} = next;
    next.question = null;
    delete next.usedQuestions;
    next.result = battleResult(status, player.lp, status === "won" ? victoryLP : -lossLP, playerHP, opponentHP);
    const lp = next.result.lpAfter;
    transaction.update(ref, {battle: next, lp, rank: rankFor(lp),
      queueKey: player.quizRun?.status === "waiting" ? waitingQueueKey(lp, player.quizRun.expiresAt) : null});
    writeBattleHistory(transaction, ref.id, id, next.result, opponent, false);
    if (defender?.battle || defender?.quizRun) {
      const result = battleResult(status === "won" ? "lost" : "won", defender.lp,
          status === "won" ? -lossLP : defenseWinLP, opponentHP, playerHP);
      transaction.update(players().doc(opponentID), {lp: result.lpAfter, rank: rankFor(result.lpAfter),
        queueKey: defender.quizRun?.status === "waiting" ? waitingQueueKey(result.lpAfter, defender.quizRun.expiresAt) : null});
      writeBattleHistory(transaction, opponentID, id, result, next.player, true);
    }
    return {lp, battle: next};
  }

  async function forfeitBattle(uid, matchID) {
    if (typeof matchID !== "string" || !identifier.test(matchID)) {
      throw new HttpsError("invalid-argument", "Invalid match identifier.");
    }
    const ref = players().doc(uid);
    const player = await firestore().runTransaction(async (transaction) => {
      const saved = (await transaction.get(ref)).data();
      if (saved?.battle?.id !== matchID) throw new HttpsError("failed-precondition", "MATCH_CHANGED");
      // A submitted answer may have advanced the turn before the app left.
      return saved.battle.status === "active" ?
        finishBattle(transaction, ref, saved, abandonedBattle(saved.battle)) : saved;
    });
    return battleUpdate(player);
  }

  async function playBattleTurn(uid, {matchID, turn, choice}, usesSkill = false) {
    if (typeof matchID !== "string" || !identifier.test(matchID) || !Number.isInteger(turn) || turn < 1 ||
      (!usesSkill && (!Number.isInteger(choice) || choice < 0))) {
      throw new HttpsError("invalid-argument", "Invalid battle turn.");
    }
    const ref = players().doc(uid);
    return firestore().runTransaction(async (transaction) => {
      const player = (await transaction.get(ref)).data();
      const battle = player?.battle;
      if (!battle || battle.id !== matchID) throw new HttpsError("failed-precondition", "MATCH_CHANGED");
      if (battle.status !== "active") return battleUpdate(player);
      if (!activeBattle(battle, now())) return battleUpdate(finishBattle(transaction, ref, player, abandonedBattle(battle)));
      if (turn < battle.turn) return battleUpdate(player);
      if (turn !== battle.turn || (!usesSkill && choice >= battle.question.choices.length)) {
        throw new HttpsError("failed-precondition", "MATCH_CHANGED");
      }

      let next;
      if (usesSkill) {
        if (battle.lastSkillTurn === turn) return battleUpdate(player);
        const skillAttack = useChargedSkill(battle);
        if (!skillAttack) throw new HttpsError("failed-precondition", "SKILL_NOT_READY");
        next = {...battle, ...skillAttack, lastSkillTurn: turn};
      } else {
        const correct = choice === battle.question.correctAnswerIndex;
        const {playerHP, opponentHP, dealt, received, skill} = resolveSkillTurn(battle, correct);
        next = {...battle, turn: turn + 1, playerHP, opponentHP, forfeited: false, lastSkillTurn: null,
          lastTurn: {...battle.question, selected: choice, correct, dealt, received}};
        if (skill) next.skill = skill;
      }

      if (next.playerHP === 0 || next.opponentHP === 0) {
        next.status = next.playerHP === 0 ? "lost" : "won";
        const defender = await canDefend(battle.opponentID) ?
          (await transaction.get(players().doc(battle.opponentID))).data() : null;
        return battleUpdate(finishBattle(transaction, ref, player, next, defender));
      }

      if (!usesSkill) Object.assign(next, nextBattleQuestion(battle.usedQuestions), {expiresAt: now() + answerWindow});
      transaction.update(ref, {battle: next});
      return battleUpdate({lp: player.lp, battle: next});
    });
  }

  function scoreChange(transaction, ref, run, opponent, result, defense) {
    const review = run.questions.map((question, index) => ({...question, selected: run.choices[index]}));
    const finished = {...run, status: result.outcome, opponent, result, wasDefense: defense, review};
    delete finished.questions;
    delete finished.reservation;
    delete finished.defense;
    delete finished.learningDefense;
    delete finished.correct;
    delete finished.choices;
    transaction.update(ref, {lp: result.lpAfter, rank: rankFor(result.lpAfter), quizRun: finished, queueKey: null});
    transaction.create(history(ref.id).doc(run.id), {result, opponent, defense,
      usesLearningScore: run.usesLearningScore === true, finishedAt: FieldValue.serverTimestamp()});
    return finished;
  }

  async function settleLearningMatch(transaction, ref, player, quiz, choices, points, time, canSettleDefense) {
    const {uid, correct} = quiz.learningDefense;
    if (!canSettleDefense) {
      const expired = {...quiz, expiresAt: time};
      transaction.update(ref, {quizRun: expired});
      return expired;
    }

    const defenderRef = players().doc(uid);
    const defender = (await transaction.get(defenderRef)).data();
    if (defender?.quizRun) {
      const result = resultFor(correct, points, defender.lp);
      transaction.update(defenderRef, {lp: result.lpAfter, rank: rankFor(result.lpAfter),
        queueKey: defender.quizRun.status === "waiting" ? waitingQueueKey(result.lpAfter, defender.quizRun.expiresAt) : null});
      transaction.create(history(uid).doc(quiz.id), {
        result, opponent: quiz.profile, defense: true, usesLearningScore: true, finishedAt: FieldValue.serverTimestamp(),
      });
    }
    return scoreChange(transaction, ref, {...quiz, choices}, quiz.opponent, resultFor(points, correct, player.lp), false);
  }

  async function submitQuiz(uid, {matchID, choices}) {
    if (typeof matchID !== "string" || !identifier.test(matchID) || !Array.isArray(choices) ||
      choices.length !== questionCount || !choices.every(Number.isInteger)) {
      throw new HttpsError("invalid-argument", "Invalid quiz answers.");
    }
    const ref = players().doc(uid);
    const before = (await ref.get()).get("quizRun");
    const defender = before?.id === matchID && (before.learningDefense ?? before.defense);
    const canSettleDefense = !defender || await canDefend(defender.uid);
    const run = await firestore().runTransaction(async (transaction) => {
      const player = (await transaction.get(ref)).data();
      const quiz = player?.quizRun;
      if (quiz?.id !== matchID) throw new HttpsError("failed-precondition", "MATCH_CHANGED");
      const time = now();
      if (runStatus(quiz, time) !== "answering") return quiz;
      if (!choices.every((choice, index) => choice >= 0 && choice < quiz.questions[index].choices.length)) {
        throw new HttpsError("invalid-argument", "Invalid choice.");
      }
      const points = choices.filter((choice, index) => choice === quiz.questions[index].correctAnswerIndex).length;
      if (quiz.learningDefense) {
        return settleLearningMatch(transaction, ref, player, quiz, choices, points, time, canSettleDefense);
      }
      if (!quiz.defense) {
        const waiting = {...quiz, status: "waiting", correct: points, choices, expiresAt: time + defenseWindow};
        transaction.update(ref, {quizRun: waiting, queueKey: waitingQueueKey(player.lp, waiting.expiresAt)});
        return waiting;
      }
      const defenseRef = players().doc(quiz.defense.uid);
      const defender = (await transaction.get(defenseRef)).data();
      const saved = defender?.quizRun;
      if (!canSettleDefense || saved?.id !== quiz.defense.id || saved.status !== "waiting" ||
        saved.reservation?.id !== quiz.id || saved.reservation.uid !== uid || saved.reservation.until <= time) {
        const expired = {...quiz, expiresAt: time};
        transaction.update(ref, {quizRun: expired});
        return expired;
      }
      const result = resultFor(points, saved.correct, player.lp);
      const defenseResult = resultFor(saved.correct, points, defender.lp);
      scoreChange(transaction, defenseRef, saved, quiz.profile, defenseResult, true);
      return scoreChange(transaction, ref, {...quiz, choices}, saved.profile, result, false);
    });
    return runView(run, now());
  }

  async function cancelQuiz(uid, matchID) {
    if (typeof matchID !== "string" || !identifier.test(matchID)) {
      throw new HttpsError("invalid-argument", "Invalid match identifier.");
    }
    const ref = players().doc(uid);
    const run = await firestore().runTransaction(async (transaction) => {
      const quiz = (await transaction.get(ref)).get("quizRun");
      if (quiz?.id !== matchID) throw new HttpsError("failed-precondition", "MATCH_CHANGED");
      const time = now();
      if (!["answering", "waiting"].includes(runStatus(quiz, time)) || quiz.reservation?.until > time) return quiz;
      if (quiz.defense) {
        const defenseRef = players().doc(quiz.defense.uid);
        const defense = (await transaction.get(defenseRef)).get("quizRun");
        if (defense?.reservation?.id === quiz.id) {
          transaction.update(defenseRef, {"quizRun.reservation": FieldValue.delete()});
        }
      }
      const cancelled = {id: quiz.id, status: "cancelled", profile: quiz.profile, expiresAt: time};
      transaction.update(ref, {quizRun: cancelled, queueKey: null});
      return cancelled;
    });
    return runView(run, now());
  }

  async function pendingRewards(uid) {
    const entries = Object.entries((await legacyRef(uid).get()).val() || {});
    return entries.filter(([season, result]) => seasonKey.test(season) &&
      result?.finalizedAt > 0 && result.rewardClaimed !== true && legacyRewards.has(result.rewardCoins))
        .map(([season, result]) => ({season, coins: result.rewardCoins}))
        .sort((a, b) => b.season.localeCompare(a.season));
  }

  async function claimReward(uid, season) {
    if (typeof season !== "string" || !seasonKey.test(season)) {
      throw new HttpsError("invalid-argument", "Invalid season.");
    }
    const resultRef = legacyRef(uid).child(season);
    const result = (await resultRef.get()).val();
    if (!result?.finalizedAt || !legacyRewards.has(result.rewardCoins)) {
      throw new HttpsError("not-found", "REWARD_NOT_FOUND");
    }
    if (result.rewardClaimed === true) return {claimed: true};
    const claim = await userRef(uid).transaction((user) => {
      // An uncached RTDB transaction can first receive null before retrying with server data.
      if (user === null) return null;
      if (user.leagueRewardClaims?.[season] === true) return user;
      user.userMoney = (Number(user.userMoney) || 0) + result.rewardCoins;
      user.leagueRewardClaims = {...user.leagueRewardClaims, [season]: true};
      return user;
    });
    if (claim.snapshot.child(`leagueRewardClaims/${season}`).val() !== true) {
      throw new HttpsError("failed-precondition", "REWARD_NOT_FOUND");
    }
    await resultRef.child("rewardClaimed").set(true);
    return {claimed: true};
  }

  return async ({auth: caller, data}) => {
    if (!caller?.uid) throw new HttpsError("unauthenticated", "Sign in required.");
    const action = data?.action;
    if (action === "pendingRewards") return {rewards: await pendingRewards(caller.uid)};
    if (action === "claimReward") return claimReward(caller.uid, data.season);
    const release = (await firestore().doc("rankedLeagueRelease/current").get()).data();
    if (release?.active !== true) throw new HttpsError("failed-precondition", "LEAGUE_NOT_OPEN");
    switch (action) {
      case "quizLobby": return lobby(caller.uid, data.supportsHP === true);
      case "beginQuiz": return beginQuiz(caller.uid);
      case "beginRandomQuiz": return beginRandomQuiz(caller.uid);
      case "beginBattle": return beginBattle(caller.uid, data.requestID, data.supportsSkills === true);
      case "answerBattle": return playBattleTurn(caller.uid, data);
      case "useBattleSkill": return playBattleTurn(caller.uid, data, true);
      case "forfeitBattle": return forfeitBattle(caller.uid, data.matchID);
      case "submitQuiz": return submitQuiz(caller.uid, data);
      case "cancelQuiz": return cancelQuiz(caller.uid, data.matchID);
      case "quizHistory": return matchHistory(caller.uid, data.cursor, data.supportsHP === true);
      case "quizLeaderboard": return leaderboard(caller.uid);
      default: throw new HttpsError("invalid-argument", "Unknown league action.");
    }
  };
}

module.exports = {buildRankedLeague, rankFor, makeQuiz, resultFor, pickOpponent};
