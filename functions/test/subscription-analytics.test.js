const test = require("node:test");
const assert = require("node:assert/strict");
const {buildSubscriptionAnalytics} = require("../subscription-analytics");

const token = "10000000-0000-4000-8000-000000000001";
const eventID = "20000000-0000-4000-8000-000000000001";
const identity = "30000000-0000-4000-8000-000000000001";
function fixture() {
  const rows = new Map();
  const ref = (path) => ({path, collection: (key) => collection(`${path}/${key}`)});
  const collection = (path) => ({doc: (key) => ref(`${path}/${key}`)});
  const db = {collection, runTransaction: async (callback) => {
    const writes = [];
    const result = await callback({
      get: async (r) => ({exists: rows.has(r.path), data: () => rows.get(r.path)}),
      create: (r, data) => writes.push([r.path, data, false]),
      set: (r, data) => writes.push([r.path, data, true]),
    });
    for (const [path, data, merge] of writes) {
      if (!merge) assert.ok(!rows.has(path), "create cannot overwrite another owner/event");
      rows.set(path, {...(merge ? rows.get(path) : {}), ...data});
    }
    return result;
  }};
  const receive = buildSubscriptionAnalytics({firestore: () => db,
    now: () => Date.parse("2026-12-02T16:00:00Z"), makeID: () => identity});
  const request = (data = {}, uid = "account-A") => receive({auth: uid ? {uid} : undefined,
    data: {kind: "register", appAccountToken: token, ...data}});
  return {rows, request};
}

test("anonymous Firebase auth is required; unauthenticated and malformed telemetry never writes", async () => {
  const {rows, request} = fixture();
  await assert.rejects(request({}, null), {code: "unauthenticated"});
  await assert.rejects(request({appAccountToken: "not-a-uuid"}), {code: "invalid-argument"});
  await assert.rejects(request({kind: "restore_result", eventID, outcome: "arbitrary"}), {code: "invalid-argument"});
  await assert.rejects(request({kind: "learning_complete", eventID, answeredCount: 0}), {code: "invalid-argument"});
  assert.equal(rows.size, 0);
});

test("registering is idempotent, normalizes Apple token case, and refuses reassignment", async () => {
  const {rows, request} = fixture();
  assert.deepEqual(await request(), {analyticsUserID: identity});
  assert.deepEqual(await request({appAccountToken: token.toUpperCase()}), {analyticsUserID: identity});
  assert.equal(rows.size, 2);
  await assert.rejects(request({}, "account-B"), {code: "already-exists"});
  assert.equal(rows.get(`subscriptionAccountTokens/${token}`).uid, "account-A");
});

test("a second device token keeps the account's existing Analytics identity", async () => {
  const {rows, request} = fixture();
  await request();
  const alias = "a0000000-0000-4000-8000-000000000001";
  assert.deepEqual(await request({appAccountToken: alias.toUpperCase()}), {analyticsUserID: identity});
  assert.equal(rows.get(`subscriptionAccountTokens/${alias}`).uid, "account-A");
});

test("learning events use the server's JST date; retries never double-write usage", async () => {
  const {rows, request} = fixture();
  const data = {kind: "learning_complete", eventID, answeredCount: 5, activity: "review", receivedAt: 1};
  await request(data);
  const before = rows.size;
  await request(data);
  assert.equal(rows.size, before);
  const day = rows.get("subscriptionAnalyticsAccounts/account-A/days/2026-12-03");
  assert.equal(day.lastLearningAt, Date.parse("2026-12-02T16:00:00Z"));
  assert.ok(day.learningSessions && day.questionsAnswered && day.reviewSessions);
  const saved = rows.get(`subscriptionAnalyticsAccounts/account-A/events/${eventID}`);
  assert.equal(saved.answeredCount, 5);
  assert.equal(saved.receivedAt, Date.parse("2026-12-02T16:00:00Z"));
});

test("restore classification is preserved without arbitrary error messages or account details", async () => {
  const {rows, request} = fixture();
  await request({kind: "restore_result", eventID, outcome: "cancelled", errorDomain: "NSURLErrorDomain",
    errorCode: -1012, description: "private account information", uid: "someone-else"});
  const saved = rows.get(`subscriptionAnalyticsAccounts/account-A/events/${eventID}`);
  assert.equal(saved.outcome, "cancelled");
  assert.equal(saved.errorCode, -1012);
  assert.equal(saved.description, undefined);
  assert.equal(saved.uid, undefined);
  assert.ok(rows.get("subscriptionAnalyticsAccounts/account-A/days/2026-12-03").restore_cancelled);
});

test("offline learning stays on its original day and future clock forgery falls back to receipt time", async () => {
  const {rows, request} = fixture();
  const offline = Date.parse("2026-12-01T12:00:00Z");
  await request({kind: "learning_complete", eventID, answeredCount: 3, occurredAt: offline});
  assert.equal(rows.get(`subscriptionAnalyticsAccounts/account-A/events/${eventID}`).occurredAt, offline);
  assert.equal(rows.get("subscriptionAnalyticsAccounts/account-A/days/2026-12-01").lastLearningAt, offline);
  const next = "20000000-0000-4000-8000-000000000002";
  await request({kind: "learning_complete", eventID: next, answeredCount: 1, occurredAt: offline + 100 * 86400000});
  assert.equal(rows.get(`subscriptionAnalyticsAccounts/account-A/events/${next}`).occurredAt, Date.parse("2026-12-02T16:00:00Z"));
});
