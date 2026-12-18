// Invoked by test-rules.sh only after starting a local RTDB emulator.
const assert = require("node:assert/strict");
const {createRequire} = require("node:module");
const fromFunctions = createRequire(require.resolve("../../../functions/package.json"));
const {initializeApp, deleteApp} = fromFunctions("firebase-admin/app");
const {getDatabaseWithUrl} = fromFunctions("firebase-admin/database");
const {countQuestScreenUsers, pruneQuestScreenUsers} = fromFunctions("./screen-audience");
assert.match(process.env.FIREBASE_DATABASE_EMULATOR_HOST || "", /^127\.0\.0\.1:\d+$/);
assert.equal(process.env.GCLOUD_PROJECT, "demo-itquest-presence");
const app = initializeApp({projectId: process.env.GCLOUD_PROJECT});
const db = getDatabaseWithUrl("https://itquiz-9b027-presence.firebaseio.com", app);
const ref = db.ref("screenAudienceV1");
const at = Date.now();

async function run() {
  const send = (uid, screen, timestamp = at) => countQuestScreenUsers.run({
    params: {uid}, data: {before: {val: () => null}, after: {val: () => ({screen, at: timestamp})}},
  });
  await Promise.all([send("alice", "home"), send("bob", "home"), send("alice", "video"), send("alice", "home")]);
  await send("alice", "home", at - 86400000);
  const summary = await ref.child("summary").get();
  assert.deepEqual(Object.values(summary.val().days), [{all: 2, home: 2, video: 1}]);
  assert.ok(!JSON.stringify((await ref.get()).val()).includes("alice"));
  await ref.update({"members/stale": "2000-01-01", "summary/days/2000-01-01": {all: 1}});
  await pruneQuestScreenUsers.run({});
  const result = (await ref.get()).val();
  assert.deepEqual(result.summary, summary.val());
  assert.equal(Object.keys(result.members).length, 5);
  await Promise.all([send("alice", "league"), send("alice", "leagueBattle"), send("bob", "leagueResult"),
    send("alice", "basicsQuestion:1"), send("alice", "basicsClear:1"), send("alice", "basicsBoss:2")]);
  const groups = (await ref.child("summary/groups").get()).val();
  assert.deepEqual(Object.values(groups), [{league: 2, basics: 1, lesson1: 1, cleared1: 1, questions: 1, lesson2: 1}]);
  console.log("PASS concurrent writes, repeat delivery, multiple screens, late events and scheduled cleanup");
}
run().finally(() => deleteApp(app)).catch((error) => { console.error(error); process.exitCode = 1; });
