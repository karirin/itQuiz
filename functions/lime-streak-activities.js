"use strict";

const {createHash} = require("node:crypto");
const {HttpsError} = require("firebase-functions/v2/https");

const COSTUMES = new Set(["wizard", "ninja", "pirate", "chef", "detective", "scientist", "artist", "musician", "gardener", "samurai",
  "dragon", "raincoat", "santa", "cheer", "party", "hero", "study", "space", "sleepy", "classic"]);
const ROOT = "limeStreakActivityDevices";
const BUNDLE = "Swift-Beginners-app.it";
const DAY = 86400000;

function localParts(date, timeZone) {
  const parts = new Intl.DateTimeFormat("en-CA", {timeZone, year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23"}).formatToParts(date);
  return Object.fromEntries(parts.filter((x) => x.type !== "literal").map((x) => [x.type, Number(x.value)]));
}

function dayKey(date, timeZone) {
  const p = localParts(date, timeZone);
  return `${p.year}-${String(p.month).padStart(2, "0")}-${String(p.day).padStart(2, "0")}`;
}

function midnightAfter(now, timeZone) {
  const p = localParts(now, timeZone);
  const target = new Date(Date.UTC(p.year, p.month - 1, p.day + 1));
  const localUTC = target.getTime();
  let result = localUTC;
  for (let i = 0; i < 4; i++) {
    const part = localParts(new Date(result), timeZone);
    const offset = Date.UTC(part.year, part.month - 1, part.day, part.hour, part.minute, part.second) - result;
    result = localUTC - offset;
  }
  return result;
}

function streakPresentation(profile, timeZone, now) {
  const count = Math.min(Math.max(Math.trunc(Number(profile.loginCount) || 0), 0), 500);
  const stamp = Number(profile.lastLoginDate) * 1000;
  const deadline = midnightAfter(now, timeZone);
  const today = dayKey(now, timeZone);
  const valid = count > 0 && Number.isFinite(stamp) && stamp > 0 && stamp <= now + 300000;
  if (!valid) return {streakCount: 0, phase: "expired", deadlineEpoch: deadline / 1000, today};
  const last = dayKey(new Date(stamp), timeZone);
  if (last === today) return {streakCount: count, phase: "done", deadlineEpoch: deadline / 1000, today};
  // Noon avoids DST changes when obtaining the previous local calendar date.
  const p = localParts(now, timeZone);
  const previous = new Date(Date.UTC(p.year, p.month - 1, p.day - 1, 12));
  const previousKey = `${previous.getUTCFullYear()}-${String(previous.getUTCMonth() + 1).padStart(2, "0")}-${String(previous.getUTCDate()).padStart(2, "0")}`;
  if (last !== previousKey) return {streakCount: 0, phase: "expired", deadlineEpoch: deadline / 1000, today};
  const phase = deadline - now <= 900000 ? "urgent" : p.hour >= 22 ? "night" : "evening";
  return {streakCount: count, phase, deadlineEpoch: deadline / 1000, today};
}

function activityMessage({uid, record, state, event, now}) {
  const content = {streakCount: state.streakCount, deadlineEpoch: state.deadlineEpoch,
    phase: state.phase, costume: record.costume};
  const aps = {timestamp: Math.floor(now / 1000), event, "content-state": content};
  if (event === "start") {
    aps["attributes-type"] = "LimeStreakAttributes";
    aps.attributes = {accountKey: createHash("sha256").update(uid).digest("hex").slice(0, 24)};
    aps.alert = {title: "ライムと、今日の記録をつなごう", body: `${state.streakCount}日連続。今日のログインを忘れずに。`};
    if (record.osMajor >= 18) aps["input-push-token"] = 1;
  }
  if (event === "end") aps["dismissal-date"] = Math.floor(now / 1000) + (state.phase === "done" ? 1800 : 0);
  else aps["stale-date"] = Math.max(Math.floor(now / 1000), Math.floor(state.deadlineEpoch - 900));
  return {
    token: record.fcmToken,
    apns: {
      liveActivityToken: event === "start" ? record.pushToStartToken : record.activityToken,
      headers: {"apns-push-type": "liveactivity", "apns-topic": `${BUNDLE}.push-type.liveactivity`,
        "apns-priority": event === "start" || state.phase === "urgent" || event === "end" ? "10" : "5",
        "apns-expiration": String(Math.floor(Math.min(now + 600000, state.deadlineEpoch * 1000) / 1000))},
      payload: {aps},
    },
  };
}

function validateRegistration(data) {
  if (!data || typeof data !== "object" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(data.installationID || "") ||
      typeof data.enabled !== "boolean") throw new HttpsError("invalid-argument", "Invalid installation.");
  if (!Number.isSafeInteger(data.clientRevision) || data.clientRevision < 1) throw new HttpsError("invalid-argument", "Invalid configuration revision.");
  if (!data.enabled) return {installationID: data.installationID, enabled: false, clientRevision: data.clientRevision};
  if (!COSTUMES.has(data.costume) || typeof data.fcmToken !== "string" || data.fcmToken.length < 20 || data.fcmToken.length > 4096) {
    throw new HttpsError("invalid-argument", "Invalid device configuration.");
  }
  if (typeof data.timeZone !== "string" || data.timeZone.length > 80) throw new HttpsError("invalid-argument", "Invalid time zone.");
  try { localParts(new Date(), data.timeZone); } catch { throw new HttpsError("invalid-argument", "Invalid time zone."); }
  for (const key of ["activityToken", "pushToStartToken"]) {
    if (data[key] != null && (typeof data[key] !== "string" || !/^[a-f0-9]{32,4096}$/.test(data[key]))) {
      throw new HttpsError("invalid-argument", "Invalid activity token.");
    }
  }
  return data;
}

// Tokens live in Firestore, whose client rules deny this collection. Never put them in public profile data.
function firestoreDevices(firestore) {
  const collection = firestore.collection(ROOT);
  return {
    ref(uid, installationID) {
      // One private record per installation prevents an old account from scheduling
      // reminders on a device after that device has switched accounts.
      const id = createHash("sha256").update(installationID).digest("hex");
      const ref = collection.doc(id);
      const owned = (value) => value?.uid === uid ? value : null;
      const mutateOwned = (change) => firestore.runTransaction(async (transaction) => {
        const current = owned((await transaction.get(ref)).data());
        if (!current) return false;
        return change(transaction, current);
      });
      return {
        get: async () => { const value = owned((await ref.get()).data()); return {val: () => value}; },
        remove: () => mutateOwned((transaction) => { transaction.delete(ref); return true; }),
        update: (patch) => mutateOwned((transaction) => { transaction.update(ref, patch); return true; }),
        upsert: (patch) => firestore.runTransaction(async (transaction) => {
          const old = (await transaction.get(ref)).data();
          if (old && (old.clientRevision || 0) > patch.clientRevision) return false;
          transaction.set(ref, {...patch, uid, installationID}, {merge: old?.uid === uid});
          return true;
        }),
        transaction: async (change) => firestore.runTransaction(async (transaction) => {
          const current = owned((await transaction.get(ref)).data());
          const next = current ? change(current) : undefined;
          if (next === undefined) return {committed: false, snapshot: {val: () => current}};
          transaction.set(ref, next);
          return {committed: true, snapshot: {val: () => next}};
        }),
      };
    },
    forUser: async (uid) => {
      const result = {};
      for (const document of (await collection.where("uid", "==", uid).get()).docs) {
        const value = document.data(); result[value.installationID] = value;
      }
      return result;
    },
    all: async () => {
      const result = {};
      for (const document of (await collection.where("enabled", "==", true).get()).docs) {
        const value = document.data();
        (result[value.uid] ||= {})[value.installationID] = value;
      }
      return result;
    },
  };
}

function buildLimeStreakActivities({db, firestore, devices = firestoreDevices(firestore), messaging, now = Date.now, log = () => {}}) {
  async function readProfile(uid) {
    const [count, last] = await Promise.all([
      db.ref(`users/${uid}/loginCount`).get(), db.ref(`users/${uid}/lastLoginDate`).get(),
    ]);
    return {loginCount: count.val(), lastLoginDate: last.val()};
  }

  async function deliver(uid, id, record, profile, timestamp) {
    const ref = devices.ref(uid, id);
    if (!record.enabled || typeof record.fcmToken !== "string") return false;
    if (timestamp - record.updatedAt > 30 * DAY) { await ref.remove(); return false; }
    const state = streakPresentation(profile, record.timeZone || "Asia/Tokyo", timestamp);
    const hasToken = Boolean(record.activityToken);
    const oldDeadlinePassed = record.deadlineEpoch && timestamp >= record.deadlineEpoch * 1000;
    let event;
    if (hasToken && oldDeadlinePassed) {
      const completedPreviousDay = Number(profile.lastLoginDate) > 0 &&
        dayKey(new Date(Number(profile.lastLoginDate) * 1000), record.timeZone) ===
        dayKey(new Date(record.deadlineEpoch * 1000 - 1), record.timeZone);
      state.phase = completedPreviousDay ? "done" : "expired";
      if (!completedPreviousDay) state.streakCount = 0;
      event = "end";
    } else if (hasToken) {
      event = state.phase === "done" || state.phase === "expired" ? "end" : "update";
    } else {
      const hour = localParts(timestamp, record.timeZone).hour;
      if (state.phase === "done" || state.phase === "expired" || hour < 18 || !record.pushToStartToken ||
          record.startedDay === state.today || record.dismissedUntil * 1000 > timestamp ||
          (record.activityExists && timestamp - record.updatedAt < 120000)) return false;
      event = "start";
    }
    const key = [state.today, state.phase, state.streakCount, record.costume, event].join(":");
    const claim = await ref.transaction((current) => {
      if (!current || !current.enabled || current.lastDeliveryKey === key || current.deliveryLease > timestamp) return;
      return {...current, deliveryLease: timestamp + 120000};
    }, undefined, false);
    if (!claim.committed) return false;
    try {
      // Use the just-claimed tokens and preferences, rather than a stale scheduler snapshot.
      const claimed = claim.snapshot.val();
      if (!claimed.enabled) { await ref.update({deliveryLease: null}); return false; }
      const effective = {...claimed, costume: claimed.costume || "wizard"};
      if (event !== "start" && !effective.activityToken) { await ref.update({deliveryLease: null}); return false; }
      await messaging.send(activityMessage({uid, record: effective, state, event, now: timestamp}));
      const updates = {lastDeliveryKey: key, deliveryLease: null, deadlineEpoch: state.deadlineEpoch};
      if (event === "start") updates.startedDay = state.today;
      if (event === "end") { updates.activityToken = null; updates.activityExists = false; }
      await ref.update(updates);
      return true;
    } catch (error) {
      await ref.update({deliveryLease: null});
      const code = error?.code || "unknown";
      if (["messaging/registration-token-not-registered", "messaging/invalid-registration-token"].includes(code)) {
        await ref.remove();
      } else if (code === "messaging/invalid-argument") {
        // A rejected ActivityKit token must not be retried forever; a rotated token can be registered again.
        await ref.update({activityToken: null, activityExists: false, lastDeliveryKey: key});
      }
      log("Lime streak delivery failed", {code});
      throw error;
    }
  }

  async function refreshUser(uid, rawRecords) {
    const records = rawRecords || await devices.forUser(uid);
    if (!Object.keys(records).length) return 0;
    const profile = await readProfile(uid);
    let sent = 0;
    const failures = [];
    for (const [id, record] of Object.entries(records)) {
      try { if (await deliver(uid, id, record, profile, now())) sent++; } catch (error) { failures.push(error); }
    }
    if (failures.length) throw new Error(`${failures.length} device deliveries require retry.`);
    return sent;
  }

  return {
    register: async (request) => {
      const uid = request.auth?.uid;
      if (!uid) throw new HttpsError("unauthenticated", "Sign in to manage your activity.");
      const data = validateRegistration(request.data);
      const ref = devices.ref(uid, data.installationID);
      if (!data.enabled) {
        const old = (await ref.get()).val();
        const accepted = await ref.upsert({enabled: false, clientRevision: data.clientRevision, updatedAt: now(),
          fcmToken: null, activityToken: null, pushToStartToken: null, activityExists: false});
        if (accepted && old?.activityToken && old?.fcmToken) {
          const state = {streakCount: 0, phase: "expired", deadlineEpoch: now() / 1000 + 60};
          try { await messaging.send(activityMessage({uid, record: old, state, event: "end", now: now()})); } catch { /* Registration is already removed; never resume reminders. */ }
        }
        return {registered: false};
      }
      const owned = await devices.forUser(uid);
      if (!owned[data.installationID]?.enabled && Object.values(owned).filter((record) => record.enabled).length >= 8) throw new HttpsError("resource-exhausted", "Too many registered devices.");
      const patch = {enabled: true, clientRevision: data.clientRevision, fcmToken: data.fcmToken, costume: data.costume, timeZone: data.timeZone,
        activityExists: data.activityExists === true, updatedAt: now(), osMajor: Math.min(Math.max(Number(data.osMajor) || 16, 16), 99),
        dismissedUntil: Math.min(Math.max(Number(data.dismissedUntil) || 0, 0), now() / 1000 + 2 * DAY / 1000)};
      for (const key of ["activityToken", "pushToStartToken"]) {
        if (Object.hasOwn(data, key)) patch[key] = data[key];
      }
      if (owned[data.installationID] && owned[data.installationID].timeZone !== data.timeZone) {
        patch.deadlineEpoch = null; patch.lastDeliveryKey = null; patch.startedDay = null;
      }
      await ref.upsert(patch);
      return {registered: true};
    },
    refreshAll: async () => {
      const users = await devices.all();
      let sent = 0;
      const failures = [];
      for (const [uid, records] of Object.entries(users)) {
        try { sent += await refreshUser(uid, records); } catch (error) { failures.push(error); }
      }
      if (failures.length) throw new Error(`${failures.length} streak deliveries require retry.`);
      return {sent};
    },
    loginChanged: async (event) => {
      if (!event.data.after.exists()) return;
      await refreshUser(event.params.uid);
    },
  };
}

module.exports = {buildLimeStreakActivities, streakPresentation, activityMessage, validateRegistration, midnightAfter, dayKey, firestoreDevices};
