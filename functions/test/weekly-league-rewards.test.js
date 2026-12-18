const assert = require("node:assert/strict");
const test = require("node:test");
const {initializeApp, deleteApp} = require("firebase-admin/app");
const {getDatabase} = require("firebase-admin/database");
const {weeklyResults} = require("../weekly-league");
const {databaseRequest, repairWeeklyLeagueRewards} = require("../ops/weekly-league-rewards");

test("correction credits and marks its notice once, even if recovery jobs overlap", {
  skip: !process.env.ITQUIZ_TEST_WEEKLY_RECOVERY,
}, async () => {
  const project = process.env.GCLOUD_PROJECT;
  const host = process.env.FIREBASE_DATABASE_EMULATOR_HOST;
  assert.match(project ?? "", /^demo-/);
  assert.match(host ?? "", /^(127\.0\.0\.1|localhost):\d+$/);
  const namespace = `${project}-default-rtdb`;
  const app = initializeApp({projectId: project, databaseURL: `https://${namespace}.firebaseio.com`}, "weekly-recovery");
  const db = getDatabase(app);
  const request = databaseRequest(`http://${host}`, "owner", namespace);
  const season = "2026-W46";
  const field = "weeklyLeagueW46RecoveryCoins";
  const groups = {group: {tier: "bronze", members: {pending: {score: 20}, paid: {score: 10}}}};
  const plans = weeklyResults(groups);
  const row = (uid, rewardClaimed) => ({...plans.get(uid), rewardClaimed, finalizedAt: 1});
  try {
    await db.ref().set({
      leagueGroups: {[season]: groups},
      leagueResults: {pending: {[season]: row("pending", false)}, paid: {[season]: row("paid", true)}},
      users: {
        pending: {userMoney: 58, userName: "player", referralReceiptKeysV1: "[]"},
        paid: {userMoney: 155, leagueRewardClaims: {[season]: true}},
        outsider: {userMoney: 7},
      },
    });
    const preview = await repairWeeklyLeagueRewards(request, {participantCount: 2});
    assert.equal(preview.payableCoins, 300);
    assert.equal(preview.notices, 0);
    assert.equal((await request("users/pending/userMoney")).value, 58);
    await assert.rejects(repairWeeklyLeagueRewards(request, {apply: true, participantCount: 3}), /count has changed/);
    const [first, second] = await Promise.all([
      repairWeeklyLeagueRewards(request, {apply: true, participantCount: 2}),
      repairWeeklyLeagueRewards(request, {apply: true, participantCount: 2}),
    ]);
    assert.equal(first.credited + second.credited, 1);
    assert.equal(first.creditedCoins + second.creditedCoins, 300);
    assert.equal(first.notices, 1);
    assert.equal(second.notices, 1);
    assert.deepEqual((await request("users/pending")).value, {
      userMoney: 358, userName: "player", referralReceiptKeysV1: "[]",
      leagueRewardClaims: {[season]: true}, [field]: 300,
    });
    assert.equal((await request(`leagueResults/pending/${season}/rewardClaimed`)).value, true);
    assert.equal((await request(`users/paid/${field}`)).value, null);
    assert.equal((await request(`users/outsider/${field}`)).value, null);
    assert.equal((await request("users/paid/userMoney")).value, 155);
    assert.equal((await repairWeeklyLeagueRewards(request, {participantCount: 2})).payable, 0);

    const clientWrite = (leaf, value) => globalThis.fetch(`http://${host}/users/${leaf}.json?ns=${namespace}`, {
      method: "PUT", body: JSON.stringify(value),
    });
    assert.equal((await clientWrite(`pending/${field}`, 500)).status, 401);
    assert.equal((await clientWrite(`outsider/${field}`, 300)).status, 401);
    assert.equal((await clientWrite("pending/userName", "renamed")).status, 200);
  } finally {
    await deleteApp(app);
  }
});

test("the notice reservation accepts only one installation for the credited account", {
  skip: !process.env.ITQUIZ_TEST_WEEKLY_RECOVERY_NOTICE,
}, async () => {
  const project = process.env.GCLOUD_PROJECT;
  const host = process.env.FIREBASE_DATABASE_EMULATOR_HOST;
  const auth = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  assert.match(project ?? "", /^demo-/);
  for (const emulator of [host, auth]) assert.match(emulator ?? "", /^(127\.0\.0\.1|localhost):\d+$/);
  const namespace = `${project}-default-rtdb`;
  const request = databaseRequest(`http://${host}`, "owner", namespace);
  const field = "weeklyLeagueW46RecoveryCoins";
  const storage = "weeklyLeagueW46NoticePresentations";
  const tokens = await Promise.all([1, 2, 3].map(async () => {
    const response = await fetch(`http://${auth}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo`, {
      method: "POST",
      headers: {"Content-Type": "application/json"},
      body: JSON.stringify({returnSecureToken: true}),
    });
    assert.equal(response.status, 200);
    return response.json();
  }));
  const [recipient, outsider, invalid] = tokens;
  const path = `${storage}/${recipient.localId}`;
  for (const [uid, amount] of [[recipient.localId, 300], [invalid.localId, 49]]) {
    const user = `users/${uid}`;
    const {etag} = await request(user);
    assert.equal((await request(user, {etag, body: {[field]: amount, userMoney: 358}})).conflict, false);
  }
  const first = "269fc860-8e78-4b88-9447-71260bed263d";
  const second = "99942d33-bbad-4f04-9791-237289fe09b5";
  const put = async (leaf, value, idToken) => {
    const url = new URL(`http://${host}/${leaf}.json`);
    url.searchParams.set("ns", namespace);
    if (idToken) url.searchParams.set("auth", idToken);
    return (await fetch(url, {method: "PUT", body: JSON.stringify(value)})).status;
  };

  assert.equal(await put(path, first), 401);
  assert.equal(await put(path, first, outsider.idToken), 401);
  assert.equal(await put(`${storage}/${outsider.localId}`, first, outsider.idToken), 401);
  assert.equal(await put(`${storage}/${invalid.localId}`, first, invalid.idToken), 401);
  assert.equal(await put(path, "invalid", recipient.idToken), 401);
  assert.equal(await put(storage, {[recipient.localId]: first}, recipient.idToken), 401);
  const statuses = await Promise.all([first, second].map(token => put(path, token, recipient.idToken)));
  assert.deepEqual([...statuses].sort(), [200, 401]);
  const winner = statuses[0] === 200 ? first : second;
  assert.equal((await request(path)).value, winner);
  assert.equal(await put(path, winner, recipient.idToken), 200);
  assert.equal(await put(path, null, recipient.idToken), 401);
  assert.equal((await request(`users/${recipient.localId}/userMoney`)).value, 358);
});
