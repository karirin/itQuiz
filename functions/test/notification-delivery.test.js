const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {createRequire} = require("node:module");

// FCMへの実送信は行わない。DBはテストに応じてエミュレータかメモリ内の実装を使う。
function deliveryHarness({
  failRecentWrite = false, failTokenCleanup = false, responses, successCount = 1,
  learning = true, now = Date.now(), database,
} = {}) {
  const file = path.join(__dirname, "../index.js");
  const localRequire = createRequire(file);
  const values = new Map([
    ["notificationPreferences/learner", {learning}],
    ["notificationPreferences/learner/learning", learning],
    ["pushTokens", {learner: {phone: {token: "test-token"}}}],
    ["pushTokens/learner", {phone: {token: "test-token"}}],
  ]);
  const sent = [];
  const db = database ?? {ref: (location = "") => ({
    get: async () => ({
      val: () => values.get(location) ?? null,
      forEach: (visit) => Object.entries(values.get(location) ?? {})
          .forEach(([key, value]) => visit({key, val: () => value})),
    }),
    transaction: async (change, onComplete, applyLocally) => {
      assert.equal(onComplete, undefined);
      assert.equal(applyLocally, false);
      if (failRecentWrite && location.startsWith("notificationDeliveries/recent/")) {
        throw new Error("Test write failure");
      }
      const next = change(values.get(location) ?? null);
      if (next === undefined) return {committed: false};
      values.set(location, next);
      return {committed: true};
    },
    remove: async () => { values.delete(location); },
    update: async (updates) => {
      if (failTokenCleanup) throw new Error("Test token cleanup failure");
      for (const [key, value] of Object.entries(updates)) values.set(key, value);
    },
  })};
  const handler = (_options, callback) => callback;
  const modules = {
    "firebase-functions/v2/database": {onValueCreated: handler, onValueUpdated: handler, onValueWritten: handler},
    "firebase-functions/v2/scheduler": {onSchedule: handler},
    "firebase-functions/v2/https": {onCall: handler, onRequest: handler},
    "firebase-functions": {logger: {info() {}, warn() {}, error() {}}},
    "firebase-admin/app": {initializeApp() {}},
    "firebase-admin/database": {getDatabase: () => db},
    "firebase-admin/firestore": {getFirestore: () => ({})},
    "./lime-streak-activities": {buildLimeStreakActivities: () => ({})},
    "firebase-admin/messaging": {getMessaging: () => ({sendEachForMulticast: async (message) => {
      sent.push(message);
      const delivered = typeof successCount === "function" ? successCount(message) : successCount;
      return {successCount: delivered, responses: responses ?? [{success: delivered > 0}]};
    }})},
    "@apple/app-store-server-library": {
      Environment: {PRODUCTION: "production", SANDBOX: "sandbox"},
      OfferDiscountType: {}, SignedDataVerifier: class {},
    },
  };
  const context = {
    require: (name) => modules[name] ?? localRequire(name),
    __dirname: path.dirname(file), exports: {}, process,
    Date: class extends Date { static now() { return now; } },
  };
  vm.runInNewContext(fs.readFileSync(file, "utf8") + "\nexports.testSendToUser = sendToUser;", context);
  const send = () => context.exports.testSendToUser({
    uid: "learner", type: "review_due", deliveryKey: "20261009",
    title: "すきま時間に3問", body: "今日の知識を少し増やそう。",
    data: {dueCount: 0, reminderKind: "quick_quiz"}, expiresAt: 1791547200000,
  });
  return {
    send, sent, values, runSchedule: context.exports.sendReviewReminders,
    run: (name, event) => context.exports[name](event),
    setTime: (time) => { now = time; },
  };
}

test("concurrent/retried deliveries send once and preserve the compatible data and expiry", async () => {
  const mock = deliveryHarness();
  const outcomes = await Promise.all([mock.send(), mock.send()]);
  assert.equal(outcomes.filter(Boolean).length, 1);
  assert.equal(mock.sent.length, 1);
  assert.equal(mock.sent[0].data.type, "review_due");
  assert.equal(mock.sent[0].data.reminderKind, "quick_quiz");
  assert.equal(mock.sent[0].data.dueCount, "0");
  assert.equal(mock.sent[0].apns.headers["apns-expiration"], "1791547200");
  assert.ok(mock.values.get("notificationDeliveries/recent/learner") > 0);
  assert.equal(await mock.send(), false);
});

test("a failed recent-delivery write never retries an already sent notification", async () => {
  const mock = deliveryHarness({failRecentWrite: true});
  assert.equal(await mock.send(), true);
  assert.equal(await mock.send(), false);
  assert.equal(mock.sent.length, 1);
});

test("a failed stale-token cleanup keeps the receipt after successful delivery", async () => {
  const mock = deliveryHarness({failTokenCleanup: true, responses: [
    {success: true}, {error: {code: "messaging/registration-token-not-registered"}},
  ]});
  mock.values.set("pushTokens/learner", {phone: {token: "test-token"}, old: {token: "expired-token"}});
  assert.equal(await mock.send(), true);
  assert.equal(await mock.send(), false);
  assert.equal(mock.sent.length, 1);
  assert.ok(mock.values.get("notificationDeliveries/recent/learner") > 0);
});

test("a delivery that reaches no devices releases the receipt for a later retry", async () => {
  const mock = deliveryHarness({successCount: 0});
  assert.equal(await mock.send(), false);
  assert.equal(mock.values.has("notificationDeliveries/review_due/learner/20261009"), false);
  assert.equal(mock.values.has("notificationDeliveries/recent/learner"), false);
});

test("the final send checks opt-out again", async () => {
  const mock = deliveryHarness({learning: false});
  assert.equal(await mock.send(), false);
  assert.equal(mock.sent.length, 0);
});

test("a slightly delayed scheduler still sends the intended slot once", async () => {
  const scheduleTime = "2026-10-09T11:00:00Z";
  const mock = deliveryHarness({now: Date.parse(scheduleTime) + 2 * 60000});
  await mock.runSchedule({scheduleTime});
  await mock.runSchedule({scheduleTime});
  assert.equal(mock.sent.length, 1);
  assert.equal(mock.sent[0].data.reminderKind, "quick_quiz");
});

test("a stale scheduled job cannot send at an unexpected hour", async () => {
  const scheduleTime = "2026-10-09T11:00:00Z";
  const mock = deliveryHarness({now: Date.parse(scheduleTime) + 60 * 60000});
  await mock.runSchedule({scheduleTime});
  assert.equal(mock.sent.length, 0);
});

test("guild delivery suppresses only the receiving member's next reminder within three hours", {
  skip: !process.env.ITQUIZ_TEST_GUILD_REMINDERS,
}, async () => {
  const projectId = process.env.GCLOUD_PROJECT;
  assert.match(projectId ?? "", /^demo-/);
  assert.match(process.env.FIREBASE_DATABASE_EMULATOR_HOST ?? "", /^(127\.0\.0\.1|localhost):\d+$/);
  const {initializeApp, deleteApp} = require("firebase-admin/app");
  const {getDatabase} = require("firebase-admin/database");
  const app = initializeApp({projectId, databaseURL: `https://${projectId}-default-rtdb.firebaseio.com`}, "guild-reminders");
  const database = getDatabase(app);
  const scheduleTime = "2026-10-09T11:00:00Z";
  const slot = Date.parse(scheduleTime);
  const hours = 3600000;
  const cases = [
    ["notifyGuildRaidStarted", null, {raidId: "raid", status: "active"}],
    ["notifyGuildRaidCompleted", {status: "active"}, {raidId: "raid", status: "completed"}],
    ["notifyGuildMissionReward", {}, {missionAwards: {lifetime: {mission: true}}}],
    ["notifyGuildRankReward", {}, {rankAchievements: {gold: true}}],
  ];
  const event = (before, after) => ({
    params: {guildId: "sample"},
    data: {before: {val: () => before}, after: {val: () => after}},
  });
  async function prepare() {
    await database.ref().set({
      guilds: {sample: {members: {learner: true, unreachable: true}}},
      pushTokens: Object.fromEntries(["learner", "unreachable", "nonmember"].map((uid) => [uid, {phone: {token: uid}}])),
    });
  }
  try {
    for (const [name, before, after] of cases) {
      await prepare();
      const mock = deliveryHarness({
        database, now: slot - 2 * hours,
        successCount: (message) => message.data.type === "review_due" || message.tokens[0] !== "unreachable" ? 1 : 0,
      });
      await mock.run(name, event(before, after));
      const recent = await database.ref("notificationDeliveries/recent").get();
      assert.deepEqual(recent.val(), {learner: slot - 2 * hours}, name);
      mock.setTime(slot);
      await mock.runSchedule({scheduleTime});
      assert.deepEqual(mock.sent.filter((message) => message.data.type === "review_due")
          .flatMap((message) => message.tokens).sort(), ["nonmember", "unreachable"], name);
    }

    await prepare();
    const mock = deliveryHarness({database, now: slot - 3 * hours});
    await mock.run("notifyGuildRaidStarted", event(cases[0][1], cases[0][2]));
    mock.setTime(slot);
    await mock.runSchedule({scheduleTime});
    assert.ok(mock.sent.some((message) => message.data.type === "review_due" && message.tokens.includes("learner")));
  } finally {
    await deleteApp(app);
  }
});

test("friend and legacy league or battle notifications use RTDB receipts and respect opt-outs", {
  skip: !process.env.ITQUIZ_TEST_LEGACY_NOTIFICATIONS,
}, async () => {
  const projectId = process.env.GCLOUD_PROJECT;
  assert.match(projectId ?? "", /^demo-/);
  assert.match(process.env.FIREBASE_DATABASE_EMULATOR_HOST ?? "", /^(127\.0\.0\.1|localhost):\d+$/);
  const {initializeApp, deleteApp} = require("firebase-admin/app");
  const {getDatabase} = require("firebase-admin/database");
  const app = initializeApp({projectId, databaseURL: `https://${projectId}-default-rtdb.firebaseio.com`}, "legacy-notifications");
  const database = getDatabase(app);
  const now = Date.parse("2026-11-22T11:00:00Z");
  const seasonId = "2026-W47";
  const mock = deliveryHarness({database, now});
  const value = (params, data) => ({params, data: {val: () => data}});
  const changed = (battleId, before, after) => ({
    params: {battleId}, data: {before: {val: () => before}, after: {val: () => after}},
  });
  const recipients = (type) => mock.sent.filter((message) => message.data.type === type)
      .flatMap((message) => message.tokens).sort();
  try {
    const members = ["upper", "second", "leagueOff", "near", "fifth", "sixth", "seventh", "eighth", "ninth", "bottom"];
    const tokenUsers = ["friend", "friendOff", "battleA", "battleB", "battleOff", "paid", "unpaid",
      "upper", "near", "leagueOff", "bottom", "previousWeek"];
    await database.ref().set({
      pushTokens: Object.fromEntries(tokenUsers.map((uid) => [uid, {phone: {token: uid}}])),
      notificationPreferences: {friendOff: {friends: false}, battleOff: {battles: false}, leagueOff: {weeklyLeague: false}},
      leagueGroups: {[seasonId]: {group: {members: Object.fromEntries(members.map((uid, i) => [uid, {score: 100 - i}]))}}},
      leagueProfiles: {...Object.fromEntries(members.map((uid) => [uid,
        {currentGroupId: "group", currentSeasonId: seasonId, currentTier: "bronze"}])),
      previousWeek: {currentGroupId: "group", currentSeasonId: "2026-W46", currentTier: "bronze"}},
    });

    const request = (uid) => value({toUid: uid, fromUid: "sender"}, {name: "送信者"});
    await Promise.all([mock.run("notifyFriendRequest", request("friend")),
      mock.run("notifyFriendRequest", request("friend")), mock.run("notifyFriendRequest", request("friendOff"))]);
    assert.deepEqual(recipients("friend_request"), ["friend"]);
    assert.equal(mock.sent[0].data.fromUid, "sender");

    const finished = {status: "finished", challengerUid: "battleA", opponentUid: "battleB"};
    const battle = changed("fight", {status: "ongoing"}, finished);
    await mock.run("notifyBattleStatus", battle);
    await mock.run("notifyBattleStatus", battle);
    await mock.run("notifyBattleStatus", changed("ignored", finished, finished));
    await mock.run("notifyBattleStatus", changed("muted", {status: "ongoing"},
        {...finished, challengerUid: "battleOff", opponentUid: ""}));
    await mock.run("notifyBattleStatus", changed("invite", {status: "answering"},
        {status: "waiting_opponent", opponentUid: "battleB"}));
    assert.deepEqual(recipients("battle_result"), ["battleA", "battleB"]);
    assert.deepEqual(recipients("battle_invite"), ["battleB"]);

    const result = {rank: 1, nextTier: "silver", movement: "promoted", rewardCoins: 300, finalizedAt: now};
    for (const [uid, paid] of [["paid", true], ["unpaid", false], ["unpaid", false], ["leagueOff", false]]) {
      await mock.run("notifyLeagueResult", value({uid, seasonId}, {...result, rewardClaimed: paid}));
    }
    await mock.run("notifyLeagueResult", value({uid: "near", seasonId}, {...result, finalizedAt: 0}));
    assert.deepEqual(recipients("weekly_league_result"), ["paid", "unpaid"]);
    assert.match(mock.sent.find(({tokens}) => tokens.includes("paid")).notification.body, /受取済み/);
    assert.match(mock.sent.find(({tokens}) => tokens.includes("unpaid")).notification.body, /受け取れます/);

    await mock.run("sendWeeklyLeagueWarnings");
    await mock.run("sendWeeklyLeagueWarnings");
    assert.deepEqual(recipients("weekly_league_warning"), ["near", "upper"]);
    const warning = mock.sent.find(({tokens}) => tokens.includes("near"));
    assert.equal(warning.data.seasonId, seasonId);
    assert.match(warning.notification.body, /あと2ポイント/);
    assert.equal(warning.apns.headers["apns-expiration"], String(Date.parse("2026-11-22T19:00:00Z") / 1000));
    assert.equal((await database.ref("notificationDeliveries/recent/friend").get()).val(), now);
    assert.equal((await database.ref("notificationDeliveries/recent/friendOff").get()).exists(), false);
  } finally {
    await deleteApp(app);
  }
});
