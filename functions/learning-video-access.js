const {HttpsError} = require("firebase-functions/v2/https");

const products = new Set(["it_premium_monthly_980", "it_premium_yearly_9800", "it_premium_weekly_480"]);
const bucketName = "itquiz-9b027.firebasestorage.app";
const prefix = "learning-videos/premium-v1/";

function buildLearningVideoAccess({catalog, verifiers, storage, firestore, now = Date.now}) {
  const allowedFiles = new Set(catalog.topics.flatMap((topic) =>
    [topic.main, ...topic.shorts].filter((clip) => clip.access === "premium").map((clip) => clip.file)));
  const replacements = Object.fromEntries(Object.entries(catalog.replacements || {})
      .filter(([, target]) => allowedFiles.has(target)));
  Object.keys(replacements).forEach((file) => allowedFiles.add(file));
  async function signedVideo(file, timestamp, validUntil) {
    file = replacements[file] || file;
    const expiresAt = Math.min(timestamp + 15 * 60000, validUntil);
    const [url] = await storage().bucket(bucketName).file(prefix + file).getSignedUrl({
      version: "v4", action: "read", expires: expiresAt,
    });
    return {url, expiresAt};
  }
  return async (request) => {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "Sign in first.");
    const {file, signedTransaction, signedRenewalInfo, developerMode} = request.data || {};
    if (!allowedFiles.has(file)) throw new HttpsError("invalid-argument", "Invalid video request.");
    const timestamp = now();
    if (developerMode === true) {
      // Only administrators can write this collection. A client flag, a Debug
      // build or an anonymous Firebase login is never sufficient on its own.
      const grant = (await firestore().collection("learningVideoDevelopers").doc(request.auth.uid).get()).data();
      if (grant?.enabled !== true || !Number.isFinite(grant.expiresAt) || grant.expiresAt <= timestamp) {
        throw new HttpsError("permission-denied", "Developer video access is not enabled for this account.");
      }
      return signedVideo(file, timestamp, grant.expiresAt);
    }
    if (typeof signedTransaction !== "string" ||
        signedTransaction.length < 30 || signedTransaction.length > 24000) {
      throw new HttpsError("invalid-argument", "Invalid video request.");
    }
    let transaction;
    let environment;
    let verifier;
    for (const candidate of verifiers) {
      try {
        transaction = await candidate.verifier.verifyAndDecodeTransaction(signedTransaction);
        environment = candidate.environment;
        verifier = candidate.verifier;
        break;
      } catch {
        // Never accept a decoded JWT without Apple's signature verification.
      }
    }
    if (!transaction || !products.has(transaction.productId) || transaction.revocationDate ||
        transaction.isUpgraded || !Number.isFinite(transaction.expiresDate) ||
        !/^\d{1,40}$/.test(transaction.transactionId || "")) {
      throw new HttpsError("permission-denied", "An active premium purchase is required.");
    }
    let validUntil = transaction.expiresDate;
    if (validUntil <= timestamp && typeof signedRenewalInfo === "string" && signedRenewalInfo.length <= 24000) {
      try {
        const renewal = await verifier.verifyAndDecodeRenewalInfo(signedRenewalInfo);
        if (renewal.originalTransactionId === transaction.originalTransactionId &&
            Number.isFinite(renewal.gracePeriodExpiresDate)) validUntil = renewal.gracePeriodExpiresDate;
      } catch { /* An unverifiable renewal never extends video access. */ }
    }
    if (validUntil <= timestamp) throw new HttpsError("permission-denied", "Purchase expired.");
    const revocation = await firestore().collection("learningVideoRevocations")
        .doc(`${environment}-${transaction.transactionId}`).get();
    if (revocation.exists && revocation.data()?.revoked !== false) {
      throw new HttpsError("permission-denied", "Purchase revoked.");
    }
    if (!revocation.exists && /^\d{1,40}$/.test(transaction.originalTransactionId || "")) {
      // Include refunds received before this endpoint's revocation ledger existed.
      const lifecycle = (await firestore().collection("subscriptionLifecycle")
          .doc(`${environment}-${transaction.originalTransactionId}`).get()).data();
      if (["subscription_refunded", "subscription_revoked"].includes(lifecycle?.lastEventType) &&
          lifecycle.lastUpdatedAt >= (transaction.signedDate || transaction.purchaseDate || 0)) {
        throw new HttpsError("permission-denied", "Purchase revoked.");
      }
    }
    // A URL remains usable for no longer than the purchase's remaining lifetime.
    return signedVideo(file, timestamp, validUntil);
  };
}

module.exports = {buildLearningVideoAccess};
