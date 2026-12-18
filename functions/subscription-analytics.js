const {randomUUID} = require("node:crypto");
const {HttpsError} = require("firebase-functions/v2/https");
const {FieldValue} = require("firebase-admin/firestore");

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const kinds = new Set(["register", "learning_complete", "premium_use", "restore_result"]);
const outcomes = new Set(["restored", "not_found", "cancelled", "network", "authentication", "store", "unknown"]);
const label = (value) => typeof value === "string" && /^[A-Za-z0-9_.-]{1,100}$/.test(value) ? value : "unknown";

// Telemetry only. This endpoint never grants an entitlement, reward or access.
function buildSubscriptionAnalytics({firestore, now = Date.now, makeID = randomUUID}) {
  return async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError("unauthenticated", "Sign in first.");
    const data = request.data || {};
    if (!uuid.test(data.appAccountToken || "") || !kinds.has(data.kind)) {
      throw new HttpsError("invalid-argument", "Invalid telemetry request.");
    }
    if (data.kind !== "register" && !uuid.test(data.eventID || "")) {
      throw new HttpsError("invalid-argument", "Event ID required.");
    }
    if (data.kind === "restore_result" && !outcomes.has(data.outcome)) {
      throw new HttpsError("invalid-argument", "Invalid restore outcome.");
    }
    if (data.kind === "learning_complete" && (!Number.isInteger(data.answeredCount) ||
        data.answeredCount < 1 || data.answeredCount > 1000)) {
      throw new HttpsError("invalid-argument", "Invalid question count.");
    }
    const db = firestore();
    const account = db.collection("subscriptionAnalyticsAccounts").doc(uid);
    const token = db.collection("subscriptionAccountTokens").doc(data.appAccountToken.toLowerCase());
    const timestamp = now();
    // Offline usage keeps its original day, with bounded client clock tolerance.
    const occurredAt = Number.isSafeInteger(data.occurredAt) && data.occurredAt >= timestamp - 7 * 86400000 &&
      data.occurredAt <= timestamp + 5 * 60000 ? data.occurredAt : timestamp;
    const day = new Date(occurredAt + 9 * 3600000).toISOString().slice(0, 10);
    const daily = account.collection("days").doc(day);
    const event = data.kind === "register" ? null : account.collection("events").doc(data.eventID.toLowerCase());
    const proposedAnalyticsID = makeID();
    return db.runTransaction(async (tx) => {
      const accountData = (await tx.get(account)).data();
      const tokenData = (await tx.get(token)).data();
      const savedEvent = event ? await tx.get(event) : null;
      const priorDay = event ? (await tx.get(daily)).data() || {} : {};
      // An existing token can never be reassigned to another Firebase account.
      if (tokenData && tokenData.uid !== uid) throw new HttpsError("already-exists", "Token already registered.");
      const analyticsUserID = accountData?.analyticsUserID || proposedAnalyticsID;
      if (!accountData) tx.create(account, {analyticsUserID, createdAt: timestamp});
      if (!tokenData) tx.create(token, {uid, analyticsUserID, createdAt: timestamp});
      if (!event || savedEvent.exists) return {analyticsUserID};
      const telemetry = {kind: data.kind, occurredAt, receivedAt: timestamp, appVersion: label(data.appVersion)};
      const totals = {lastActivityAt: Math.max(priorDay.lastActivityAt || 0, occurredAt)};
      if (data.kind === "learning_complete") {
        telemetry.answeredCount = data.answeredCount;
        telemetry.activity = label(data.activity);
        totals.learningSessions = FieldValue.increment(1);
        totals.questionsAnswered = FieldValue.increment(data.answeredCount);
        totals.lastLearningAt = Math.max(priorDay.lastLearningAt || 0, occurredAt);
        if (["review", "scheduled_review"].includes(data.activity)) totals.reviewSessions = FieldValue.increment(1);
      } else if (data.kind === "premium_use") {
        telemetry.feature = label(data.feature);
        totals.premiumUses = FieldValue.increment(1);
        totals.lastPremiumUseAt = Math.max(priorDay.lastPremiumUseAt || 0, occurredAt);
      } else if (data.kind === "restore_result") {
        telemetry.outcome = data.outcome;
        telemetry.errorDomain = label(data.errorDomain);
        telemetry.errorCode = Number.isSafeInteger(data.errorCode) ? data.errorCode : 0;
        totals[`restore_${data.outcome}`] = FieldValue.increment(1);
      }
      tx.create(event, telemetry);
      tx.set(daily, totals, {merge: true});
      return {analyticsUserID};
    });
  };
}

module.exports = {buildSubscriptionAnalytics};
