// Read-only, aggregate output. Never prints Firebase UIDs, Apple tokens, or transaction IDs.
const {execFileSync} = require("node:child_process");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, Firestore} = require("firebase-admin/firestore");
const {OAuth2Client} = require("google-auth-library");

async function main() {
  const args = process.argv.slice(2);
  const option = (name, fallback) => args.includes(name) ? args[args.indexOf(name) + 1] : fallback;
  const projectId = option("--project", "itquiz-9b027");
  const since = Date.parse(option("--since", new Date(Date.now() - 30 * 86400000).toISOString()));
  if (!Number.isFinite(since)) throw new Error("Invalid --since ISO date");
  let db;
  if (args.includes("--use-gcloud-auth")) {
    const authClient = new OAuth2Client();
    authClient.setCredentials({access_token: execFileSync("gcloud", ["auth", "print-access-token"],
      {encoding: "utf8"}).trim(), expiry_date: Date.now() + 55 * 60000});
    db = new Firestore({projectId, authClient});
  } else {
    initializeApp({projectId});
    db = getFirestore();
  }
  const subscriptions = await db.collection("subscriptionLifecycle").where("environment", "==", "Production").limit(500).get();
  const result = {projectId, since: new Date(since).toISOString(), subscriptionLimitReached: subscriptions.size === 500,
    expiredContracts: 0, expiredFreeTrials: 0, matchedAccounts: 0, usageNotMeasured: 0, noLearningObserved: 0,
    learnedInPriorSevenDays: 0, premiumUsedInPriorSevenDays: 0, restoreErrorsInPriorSevenDays: 0,
    restoreCancellationsInPriorSevenDays: 0, usageQueryLimitReached: 0};
  for (const subscription of subscriptions.docs) {
    const summary = subscription.data();
    if (!/^(it_premium_|IT$)/.test(summary.productId || "")) continue;
    const notices = await subscription.ref.collection("events").where("notificationType", "==", "EXPIRED").get();
    const expiry = notices.docs.map((row) => row.data()).filter((e) => e.expiresDate >= since)
        .sort((a, b) => b.expiresDate - a.expiresDate)[0];
    if (!expiry) continue;
    result.expiredContracts++;
    if (expiry.offerDiscountType === "FREE_TRIAL") result.expiredFreeTrials++;
    const token = (summary.appAccountToken || "").toLowerCase();
    const mapping = token ? (await db.collection("subscriptionAccountTokens").doc(token).get()).data() : null;
    if (!mapping) { result.usageNotMeasured++; continue; }
    result.matchedAccounts++;
    const start = expiry.expiresDate - 7 * 86400000;
    const account = db.collection("subscriptionAnalyticsAccounts").doc(mapping.uid);
    const registration = (await account.get()).data();
    if (!registration || registration.createdAt > start) {
      // Partial instrumentation is never counted as seven days of inactivity.
      result.usageNotMeasured++; continue;
    }
    const usage = await account.collection("events").where("occurredAt", ">=", start)
        .where("occurredAt", "<", expiry.expiresDate).limit(1000).get();
    if (usage.size === 1000) result.usageQueryLimitReached++;
    const events = usage.docs.map((row) => row.data());
    if (events.some((e) => e.kind === "learning_complete")) result.learnedInPriorSevenDays++;
    else result.noLearningObserved++;
    if (events.some((e) => e.kind === "premium_use")) result.premiumUsedInPriorSevenDays++;
    if (events.some((e) => e.kind === "restore_result" && ["network", "authentication", "store", "unknown"].includes(e.outcome))) result.restoreErrorsInPriorSevenDays++;
    if (events.some((e) => e.kind === "restore_result" && e.outcome === "cancelled")) result.restoreCancellationsInPriorSevenDays++;
  }
  console.log(JSON.stringify(result, null, 2));
}
main().catch((error) => { console.error(error.message); process.exitCode = 1; });
