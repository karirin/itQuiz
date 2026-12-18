const assert = require("node:assert/strict");
const test = require("node:test");
const {initializeApp, deleteApp} = require("firebase-admin/app");
const {getDatabase} = require("firebase-admin/database");
const {previousWeeklySeason, scheduledWeeklySeason, finalizeWeeklySeason, weekEnd} = require("../weekly-league");
const {buildRankedLeague} = require("../ranked-league");

test("Monday 04:00 Japan time closes the previous ISO week, including at the year boundary", () => {
  const boundary = weekEnd("2026-W46");
  assert.equal(boundary, Date.parse("2026-11-15T19:00:00Z"));
  assert.equal(previousWeeklySeason(boundary - 1), "2026-W45");
  assert.equal(previousWeeklySeason(boundary), "2026-W46");
  assert.equal(previousWeeklySeason(weekEnd("2026-W53")), "2026-W53");
});

test("manual runs ignore a future schedule timestamp and retries retain their original week", () => {
  const last = "2026-11-15T19:05:00Z";
  const next = "2026-11-22T19:05:00Z";
  assert.equal(scheduledWeeklySeason(next, Date.parse("2026-11-16T10:00:00Z")), "2026-W46");
  assert.equal(scheduledWeeklySeason(last, Date.parse(next)), "2026-W46");
});

test("RTDB finalization repairs the closed week and lets each participant claim once", {
  skip: !process.env.ITQUIZ_TEST_WEEKLY_LEAGUE,
}, async () => {
  const projectId = process.env.GCLOUD_PROJECT;
  assert.match(projectId ?? "", /^demo-/);
  assert.match(process.env.FIREBASE_DATABASE_EMULATOR_HOST ?? "", /^(127\.0\.0\.1|localhost):\d+$/);
  const app = initializeApp({projectId, databaseURL: `https://${projectId}-default-rtdb.firebaseio.com`}, "weekly-league");
  const db = getDatabase(app);
  const season = "2026-W46";
  const now = weekEnd(season) + 5 * 60000;
  const existing = {tier: "bronze", nextTier: "silver", rank: 2, score: 50, rewardCoins: 300, finalizedAt: now - 1};
  const claim = buildRankedLeague({db});
  try {
    await db.ref().set({
      leagueGroups: {[season]: {group: {tier: "bronze", members: {
        first: {score: 50, scoreReachedAt: now - 30000},
        existing: {score: 50, scoreReachedAt: now - 20000},
        paid: {score: 30},
      }}}},
      leagueProfiles: {
        first: {currentSeasonId: "2026-W47", currentTier: "gold", currentGroupId: "new"},
        existing: {currentSeasonId: season, currentTier: "bronze", currentGroupId: "group"},
      },
      leagueResults: {existing: {[season]: existing}},
      users: {
        first: {userMoney: 10},
        existing: {userMoney: 10},
        paid: {userMoney: 110, leagueRewardClaims: {[season]: true}},
        outsider: {userMoney: 10},
      },
    });
    await assert.rejects(finalizeWeeklySeason(db, "2026-W47", {now}), /has not ended/);
    assert.equal((await finalizeWeeklySeason(db, season, {now, apply: false})).created, 2);
    const ref = (uid) => db.ref(`leagueResults/${uid}/${season}`);
    assert.equal((await ref("first").get()).exists(), false);
    const runs = await Promise.all([
      finalizeWeeklySeason(db, season, {now}),
      finalizeWeeklySeason(db, season, {now}),
    ]);
    assert.equal(runs.reduce((sum, run) => sum + run.created, 0), 2);
    assert.equal(runs.reduce((sum, run) => sum + run.unresolved, 0), 0);
    assert.deepEqual((await ref("existing").get()).val(), existing);
    assert.equal((await ref("first").get()).child("rank").val(), 1);
    assert.equal((await ref("paid").get()).child("rewardClaimed").val(), true);
    assert.equal((await db.ref("leagueProfiles/first/currentTier").get()).val(), "gold");
    assert.equal((await db.ref("leagueProfiles/existing/currentTier").get()).val(), "silver");
    assert.equal((await finalizeWeeklySeason(db, season, {now})).created, 0);
    const request = (uid, action) => claim({auth: {uid}, data: {action, season}});
    assert.deepEqual(await request("first", "pendingRewards"), {rewards: [{season, coins: 300}]});
    await assert.rejects(request("outsider", "claimReward"), {code: "not-found"});
    await Promise.all([request("first", "claimReward"), request("first", "claimReward")]);
    assert.equal((await db.ref("users/first/userMoney").get()).val(), 310);
    assert.equal((await ref("first").get()).child("rewardClaimed").val(), true);
    assert.deepEqual(await request("first", "pendingRewards"), {rewards: []});
    await request("paid", "claimReward");
    assert.equal((await db.ref("users/paid/userMoney").get()).val(), 110);
  } finally {
    await deleteApp(app);
  }
});
