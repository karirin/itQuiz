"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {buildLimeStreakActivities, streakPresentation, midnightAfter, validateRegistration, firestoreDevices} = require("../lime-streak-activities");

const ID = "00000000-0000-4000-8000-000000000001";
const TOKEN = "a".repeat(64);
const START = "b".repeat(64);
const FCM = "a-private-device-fcm-token-for-testing";
const NOW = Date.parse("2026-12-06T13:00:00Z"); // 22:00 JST
const PROFILE = {loginCount: 7, lastLoginDate: Date.parse("2026-12-05T03:00:00Z") / 1000};
const registration = (extra = {}) => ({installationID: ID, enabled: true, clientRevision: 1, fcmToken: FCM,
  timeZone: "Asia/Tokyo", costume: "wizard", pushToStartToken: START, ...extra});

function fixture({at = NOW, profile = PROFILE, record, failure} = {}) {
  const rows = new Map();
  if (record) rows.set(`u/${ID}`, {...registration(), updatedAt: at, ...record});
  const sent = [], reads = [];
  const devices = {
    ref(uid, id) {
      const key = `${uid}/${id}`;
      return {
        get: async () => ({val: () => rows.get(key) || null}),
        remove: async () => { rows.delete(key); },
        update: async (patch) => { if (!rows.has(key)) throw new Error("missing"); rows.set(key, {...rows.get(key), ...patch}); },
        upsert: async (patch) => {
          if ((rows.get(key)?.clientRevision || 0) > patch.clientRevision) return false;
          rows.set(key, {...rows.get(key), ...patch, uid, installationID: id}); return true;
        },
        transaction: async (change) => {
          const current = rows.get(key) || null;
          const next = change(current);
          if (next === undefined) return {committed: false};
          rows.set(key, next); return {committed: true, snapshot: {val: () => next}};
        },
      };
    },
    forUser: async (uid) => Object.fromEntries([...rows.entries()].filter(([key]) => key.startsWith(uid + "/")).map(([key, value]) => [key.split("/")[1], value])),
    all: async () => {
      const result = {};
      for (const [key, value] of rows) { const [uid, id] = key.split("/"); (result[uid] ||= {})[id] = value; }
      return result;
    },
  };
  const db = {ref(path) { reads.push(path); assert.match(path, /^users\/[^/]+\/(loginCount|lastLoginDate)$/);
    return {get: async () => ({val: () => profile[path.split("/")[2]]})}; }};
  let fails = failure;
  const messaging = {send: async (message) => { if (fails) { const error = fails; fails = null; throw error; } sent.push(message); return "accepted"; }};
  const functions = buildLimeStreakActivities({db, devices, messaging, now: () => at});
  return {functions, rows, sent, reads};
}

test("calendar phases, reset, cap, future timestamps and achievement use confirmed records", () => {
  assert.equal(streakPresentation(PROFILE, "Asia/Tokyo", NOW - 3600000).phase, "evening");
  assert.equal(streakPresentation(PROFILE, "Asia/Tokyo", NOW).phase, "night");
  assert.equal(streakPresentation(PROFILE, "Asia/Tokyo", Date.parse("2026-12-06T14:45:00Z")).phase, "urgent");
  assert.equal(streakPresentation(PROFILE, "Asia/Tokyo", Date.parse("2026-12-06T15:00:00Z")).streakCount, 0);
  const done = streakPresentation({loginCount: 999, lastLoginDate: NOW / 1000}, "Asia/Tokyo", NOW);
  assert.equal(done.phase, "done"); assert.equal(done.streakCount, 500);
  assert.equal(streakPresentation({...PROFILE, lastLoginDate: (NOW + 3600000) / 1000}, "Asia/Tokyo", NOW).phase, "expired");
  assert.equal(streakPresentation({loginCount: 7, lastLoginDate: "bad"}, "Asia/Tokyo", NOW).streakCount, 0);
});

test("midnight follows the device zone across DST and half-hour offsets", () => {
  assert.equal(midnightAfter(Date.parse("2026-03-08T07:00:00Z"), "America/New_York"), Date.parse("2026-03-09T04:00:00Z"));
  assert.equal(midnightAfter(Date.parse("2026-11-01T07:00:00Z"), "America/New_York"), Date.parse("2026-11-02T05:00:00Z"));
  assert.equal(midnightAfter(NOW, "Asia/Kathmandu"), Date.parse("2026-12-06T18:15:00Z"));
});

test("registration requires auth, validates inputs and never accepts claimed counts", async () => {
  const {functions, rows} = fixture();
  await assert.rejects(functions.register({data: registration()}), {code: "unauthenticated"});
  for (const patch of [{installationID: "../other"}, {timeZone: "invalid"}, {costume: "other"}, {activityToken: "bad"}, {fcmToken: "short"}]) {
    assert.throws(() => validateRegistration(registration(patch)), {code: "invalid-argument"});
  }
  await functions.register({auth: {uid: "u"}, data: registration({streakCount: 900})});
  assert.equal(rows.get(`u/${ID}`).streakCount, undefined);
  assert.equal(rows.get(`u/${ID}`).uid, "u");
});

test("start uses the opted-in device, fixed app attributes, and server streak", async () => {
  const {functions, sent, reads} = fixture({record: {osMajor: 18}});
  assert.deepEqual(await functions.refreshAll(), {sent: 1});
  const message = sent[0];
  assert.equal(message.token, FCM);
  assert.equal(message.apns.liveActivityToken, START);
  assert.equal(message.apns.headers["apns-topic"], "Swift-Beginners-app.it.push-type.liveactivity");
  assert.equal(message.apns.payload.aps["attributes-type"], "LimeStreakAttributes");
  assert.equal(message.apns.payload.aps["content-state"].streakCount, 7);
  assert.equal(message.apns.payload.aps["content-state"].phase, "night");
  assert.equal(message.apns.payload.aps["input-push-token"], 1);
  assert.equal(reads.length, 2);
  assert.deepEqual(await functions.refreshAll(), {sent: 0});
});

test("closed-app urgent update and achievement retain costume and correct count", async () => {
  const urgent = fixture({at: Date.parse("2026-12-06T14:45:00Z"), record: {activityToken: TOKEN, costume: "ninja"}});
  await urgent.functions.refreshAll();
  assert.equal(urgent.sent[0].apns.payload.aps.event, "update");
  assert.equal(urgent.sent[0].apns.payload.aps["content-state"].phase, "urgent");
  assert.equal(urgent.sent[0].apns.payload.aps["content-state"].costume, "ninja");
  const done = fixture({profile: {loginCount: 8, lastLoginDate: NOW / 1000}, record: {activityToken: TOKEN}});
  await done.functions.loginChanged({params: {uid: "u"}, data: {after: {exists: () => true}}});
  assert.equal(done.sent[0].apns.payload.aps.event, "end");
  assert.equal(done.sent[0].apns.payload.aps["content-state"].streakCount, 8);
  assert.equal(done.sent[0].apns.payload.aps["content-state"].phase, "done");
  assert.equal(done.sent[0].apns.payload.aps["dismissal-date"], NOW / 1000 + 1800);
});

test("opt-out, dismissal, old devices, early hours and completed days do not start reminders", async () => {
  for (const options of [
    {record: {enabled: false}}, {record: {dismissedUntil: NOW / 1000 + 100}},
    {record: {updatedAt: NOW - 31 * 86400000}}, {at: NOW - 6 * 3600000, record: {}},
    {profile: {loginCount: 8, lastLoginDate: NOW / 1000}, record: {}},
    {record: {pushToStartToken: null}},
  ]) {
    const f = fixture(options); await f.functions.refreshAll(); assert.equal(f.sent.length, 0);
  }
  const f = fixture({record: {activityToken: TOKEN}});
  await f.functions.register({auth: {uid: "u"}, data: {installationID: ID, enabled: false, clientRevision: 2}});
  assert.equal(f.rows.get(`u/${ID}`).enabled, false);
  assert.equal(f.rows.get(`u/${ID}`).fcmToken, null);
  assert.equal(f.sent[0].apns.payload.aps.event, "end");
  await f.functions.register({auth: {uid: "u"}, data: registration()});
  assert.equal(f.rows.get(`u/${ID}`).enabled, false, "An older in-flight opt-in must not undo opt-out");
});

test("retries release the lease; concurrent scheduler invocations deliver once", async () => {
  const f = fixture({record: {activityToken: TOKEN}, failure: Object.assign(new Error("retry"), {code: "messaging/server-unavailable"})});
  await assert.rejects(f.functions.refreshAll());
  assert.equal(f.rows.get(`u/${ID}`).deliveryLease, null);
  await Promise.all([f.functions.refreshAll(), f.functions.refreshAll()]);
  assert.equal(f.sent.length, 1);
});

test("midnight ends an expired record, but a pre-midnight claim still celebrates", async () => {
  const deadline = Date.parse("2026-12-06T15:00:00Z") / 1000;
  const late = fixture({at: deadline * 1000 + 60000, record: {activityToken: TOKEN, deadlineEpoch: deadline}});
  await late.functions.refreshAll();
  assert.equal(late.sent[0].apns.payload.aps["content-state"].phase, "expired");
  assert.equal(late.sent[0].apns.payload.aps["content-state"].streakCount, 0);
  const claimed = fixture({at: deadline * 1000 + 60000, profile: {loginCount: 8, lastLoginDate: deadline - 10}, record: {activityToken: TOKEN, deadlineEpoch: deadline}});
  await claimed.functions.refreshAll();
  assert.equal(claimed.sent[0].apns.payload.aps["content-state"].phase, "done");
  assert.equal(claimed.sent[0].apns.payload.aps["content-state"].streakCount, 8);
});


test("a failed delivery does not suppress another device on the same account", async () => {
  const f = fixture({record: {activityToken: TOKEN}, failure: new Error("temporary failure")});
  const second = "00000000-0000-4000-8000-000000000002";
  f.rows.set(`u/${second}`, {...registration(), installationID: second, updatedAt: NOW, activityToken: TOKEN});
  await assert.rejects(f.functions.refreshAll());
  assert.equal(f.sent.length, 1);
  assert.equal(f.rows.get(`u/${second}`).lastDeliveryKey != null, true);
});


test("an installation switches owners without inheriting tokens or accepting an old account update", async () => {
  const documents = new Map();
  const document = (id) => ({id, get: async () => ({data: () => documents.get(id)})});
  const store = {
    collection: () => ({doc: document}),
    runTransaction: async (change) => change({
      get: async (ref) => ({data: () => documents.get(ref.id)}),
      set: (ref, value, options) => documents.set(ref.id, options?.merge ? {...documents.get(ref.id), ...value} : value),
      update: (ref, value) => documents.set(ref.id, {...documents.get(ref.id), ...value}),
      delete: (ref) => documents.delete(ref.id),
    }),
  };
  const devices = firestoreDevices(store);
  const old = devices.ref("old-account", ID), current = devices.ref("current-account", ID);
  await old.upsert({enabled: true, clientRevision: 1, activityToken: TOKEN, fcmToken: FCM});
  await current.upsert({enabled: true, clientRevision: 2, fcmToken: "new-device-fcm-token"});
  assert.equal(documents.size, 1);
  assert.equal((await old.get()).val(), null);
  assert.equal((await current.get()).val().activityToken, undefined);
  assert.equal(await old.upsert({enabled: true, clientRevision: 1}), false);
  assert.equal(await old.upsert({enabled: false, clientRevision: 1}), false);
  assert.equal((await old.transaction((value) => ({...value, deliveryLease: NOW}))).committed, false);
  await old.update({activityToken: TOKEN});
  await old.remove();
  assert.equal((await current.get()).val().enabled, true);
  assert.equal((await current.get()).val().activityToken, undefined);
  // The device preference is global: switching accounts while off must also
  // retire a previous owner's remotely registered reminder, including offline retries.
  const next = devices.ref("next-account", ID);
  assert.equal(await next.upsert({enabled: false, clientRevision: 3, activityToken: null, fcmToken: null}), true);
  assert.equal((await current.get()).val(), null);
  assert.equal((await next.get()).val().enabled, false);
  assert.equal((await next.get()).val().fcmToken, null);
  assert.equal(await current.upsert({enabled: true, clientRevision: 2, fcmToken: FCM}), false);
});
