const {onValueCreated, onValueUpdated, onValueWritten} = require("firebase-functions/v2/database");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {onCall, onRequest} = require("firebase-functions/v2/https");
const {logger} = require("firebase-functions");
const {initializeApp} = require("firebase-admin/app");
const {getDatabase} = require("firebase-admin/database");
const {getFirestore} = require("firebase-admin/firestore");
const {getAuth} = require("firebase-admin/auth");
const {getMessaging} = require("firebase-admin/messaging");
const fs = require("fs");
const path = require("path");
const {createHash} = require("node:crypto");
const {sendLearningReminder} = require("./learning-reminders");
const {buildRankedLeague} = require("./ranked-league");
const {buildSubscriptionAnalytics} = require("./subscription-analytics");
const {buildLearningVideoAccess} = require("./learning-video-access");
const {buildLimeStreakActivities} = require("./lime-streak-activities");
const {weekEnd, rankedWeeklyMembers, weeklyPlacementLimits, weeklySeasonAt,
  scheduledWeeklySeason, finalizeWeeklySeason} = require("./weekly-league");
const {
  Environment,
  OfferDiscountType,
  SignedDataVerifier,
  VerificationStatus,
} = require("@apple/app-store-server-library");

initializeApp({
  databaseURL: process.env.FIREBASE_DATABASE_EMULATOR_HOST ?
    `https://${process.env.GCLOUD_PROJECT}-default-rtdb.firebaseio.com` :
    "https://itquiz-9b027-default-rtdb.firebaseio.com",
});

const {countQuestScreenUsers, pruneQuestScreenUsers} = require("./screen-audience");
exports.countQuestScreenUsers = countQuestScreenUsers;
exports.pruneQuestScreenUsers = pruneQuestScreenUsers;

const db = getDatabase();
const limeStreakActivities = buildLimeStreakActivities({db, firestore: getFirestore(), messaging: getMessaging(), log: logger.warn});
exports.registerLimeStreakActivity = onCall(
    {region: "us-central1", memory: "256MiB", maxInstances: 3}, limeStreakActivities.register,
);
exports.refreshLimeStreakActivities = onSchedule(
    {region: "us-central1", memory: "256MiB", maxInstances: 1, timeoutSeconds: 540,
      schedule: "*/15 * * * *", timeZone: "Asia/Tokyo", retryCount: 2, minBackoffSeconds: 30, maxBackoffSeconds: 120},
    limeStreakActivities.refreshAll,
);
exports.syncLimeStreakLogin = onValueWritten(
    {region: "us-central1", memory: "256MiB", maxInstances: 3, ref: "/users/{uid}/lastLoginDate"},
    limeStreakActivities.loginChanged,
);
exports.subscriptionAnalytics = onCall(
    {region: "us-central1", memory: "256MiB", maxInstances: 3, serviceAccount: "447895900839-compute@developer.gserviceaccount.com"},
    buildSubscriptionAnalytics({firestore: getFirestore}),
);

exports.rankedLeagueQuiz = onCall(
    {region: "us-central1", memory: "256MiB", maxInstances: 6},
    buildRankedLeague({db, firestore: getFirestore, auth: getAuth}),
);
const TIME_ZONE = "Asia/Tokyo";
const APP_BUNDLE_ID = "Swift-Beginners-app.it";
const APP_APPLE_ID = 6469339499;
const APPLE_ROOT_CERTIFICATES = [
  "AppleIncRootCertificate.cer",
  "AppleRootCA-G2.cer",
  "AppleRootCA-G3.cer",
].map((file) => fs.readFileSync(path.join(__dirname, "certs", file)));
const APP_STORE_VERIFIERS = [
  {
    environment: Environment.PRODUCTION,
    verifier: new SignedDataVerifier(
        APPLE_ROOT_CERTIFICATES,
        true,
        Environment.PRODUCTION,
        APP_BUNDLE_ID,
        APP_APPLE_ID,
    ),
  },
  {
    environment: Environment.SANDBOX,
    verifier: new SignedDataVerifier(
        APPLE_ROOT_CERTIFICATES,
        true,
        Environment.SANDBOX,
        APP_BUNDLE_ID,
    ),
  },
];
exports.learningVideoAccess = onCall(
    {region: "us-central1", memory: "256MiB", maxInstances: 3,
      serviceAccount: "447895900839-compute@developer.gserviceaccount.com"},
    buildLearningVideoAccess({
      catalog: require("./learning-video-catalog.json"),
      verifiers: APP_STORE_VERIFIERS,
      storage: () => require("firebase-admin/storage").getStorage(),
      firestore: getFirestore,
    }),
);
const DATABASE_EVENT_OPTIONS = {
  region: "us-central1",
  memory: "256MiB",
  maxInstances: 3,
};
const SCHEDULE_OPTIONS = {
  region: "us-central1",
  memory: "256MiB",
  maxInstances: 1,
};

const CATEGORY_SETTING = {
  review_due: "learning",
  friend_request: "friends",
  battle_invite: "battles",
  battle_result: "battles",
  weekly_league_warning: "weeklyLeague",
  weekly_league_result: "weeklyLeague",
  guild_reward: "guild",
  guild_raid_started: "guild",
  referral_reward: "friends",
};

const REFERRAL_REWARD_COINS = 5000;

function object(value) {
  return value && typeof value === "object" ? value : {};
}

function number(value) {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : 0;
}

function safeKey(value) {
  return String(value).replace(/[.#$\[\]/]/g, "_").slice(0, 180);
}

function withoutUndefined(value) {
  return Object.fromEntries(Object.entries(value).filter(([, item]) => item !== undefined));
}

async function verifyAppStoreNotification(signedPayload) {
  let lastError;
  let retryableError;
  for (const candidate of APP_STORE_VERIFIERS) {
    try {
      const payload = await candidate.verifier.verifyAndDecodeNotification(signedPayload);
      return {...candidate, payload};
    } catch (error) {
      lastError = error;
      if (error.status === VerificationStatus.RETRYABLE_VERIFICATION_FAILURE) retryableError = error;
    }
  }
  throw retryableError || lastError;
}

function appStoreLifecycleType(notificationType, subtype, transaction, previousSummary) {
  if (notificationType === "TEST") return "test";
  if (notificationType === "SUBSCRIBED") {
    return transaction.offerDiscountType === OfferDiscountType.FREE_TRIAL ?
      "trial_started" : "subscription_started";
  }
  if (notificationType === "DID_RENEW") {
    return previousSummary.startedAsTrial && !previousSummary.firstPaidAt ?
      "trial_converted" : "subscription_renewed";
  }
  if (notificationType === "DID_FAIL_TO_RENEW") return "billing_retry_started";
  if (notificationType === "GRACE_PERIOD_EXPIRED") return "grace_period_expired";
  if (notificationType === "EXPIRED") return "subscription_expired";
  if (notificationType === "REFUND") return "subscription_refunded";
  if (notificationType === "REVOKE") return "subscription_revoked";
  if (notificationType === "DID_CHANGE_RENEWAL_STATUS" && subtype === "AUTO_RENEW_DISABLED") {
    return "auto_renew_disabled";
  }
  if (notificationType === "DID_CHANGE_RENEWAL_STATUS" && subtype === "AUTO_RENEW_ENABLED") {
    return "auto_renew_enabled";
  }
  return "subscription_status_changed";
}

/**
 * App Store Server Notifications V2の署名をApple公式ライブラリで検証し、
 * 初回購入・無料体験開始・初回有料更新を別イベントとして保存する。
 */
exports.appStoreServerNotifications = onRequest(
    {region: "us-central1", memory: "256MiB", maxInstances: 3, serviceAccount: "447895900839-compute@developer.gserviceaccount.com"},
    async (request, response) => {
      if (request.method !== "POST") {
        response.set("Allow", "POST").status(405).send("Method Not Allowed");
        return;
      }

      const signedPayload = request.body?.signedPayload;
      if (typeof signedPayload !== "string" || signedPayload.length === 0) {
        response.status(400).send("signedPayload is required");
        return;
      }

      let verified, transaction, renewal;
      try {
        verified = await verifyAppStoreNotification(signedPayload);
        const payload = verified.payload;
        const data = object(payload.data);
        transaction = typeof data.signedTransactionInfo === "string" ?
          await verified.verifier.verifyAndDecodeTransaction(data.signedTransactionInfo) : {};
        renewal = typeof data.signedRenewalInfo === "string" ?
          await verified.verifier.verifyAndDecodeRenewalInfo(data.signedRenewalInfo) : {};
      } catch (error) {
        const retryable = error.status === VerificationStatus.RETRYABLE_VERIFICATION_FAILURE;
        if (retryable) logger.warn("App Store verification temporarily unavailable");
        response.status(retryable ? 503 : 400)
            .send(retryable ? "Verification temporarily unavailable" : "Invalid signedPayload");
        return;
      }

      try {
        const payload = verified.payload;
        const notificationType = payload.notificationType || "UNKNOWN";
        const subtype = payload.subtype || "NONE";
        const notificationID = payload.notificationUUID ||
          `${notificationType}-${payload.signedDate || Date.now()}`;
        const originalTransactionID = transaction.originalTransactionId ||
          renewal.originalTransactionId || transaction.transactionId || notificationID;
        const firestore = getFirestore();
        const subscriptionRef = firestore.collection("subscriptionLifecycle")
            .doc(`${verified.environment}-${safeKey(originalTransactionID)}`);
        const eventRef = subscriptionRef.collection("events").doc(safeKey(notificationID));

        await firestore.runTransaction(async (write) => {
          const savedEvent = await write.get(eventRef);
          if (savedEvent.exists) return;
          const previousSummary = object((await write.get(subscriptionRef)).data());
          const revocationRef = ["REFUND", "REVOKE", "REFUND_REVERSED"].includes(notificationType) &&
            /^\d{1,40}$/.test(transaction.transactionId || "") ? firestore.collection("learningVideoRevocations")
                .doc(`${verified.environment}-${transaction.transactionId}`) : null;
          const previousRevocation = revocationRef ? (await write.get(revocationRef)).data() : null;
          const lifecycleType = appStoreLifecycleType(
              notificationType,
              subtype,
              transaction,
              previousSummary,
          );
          const occurredAt = transaction.purchaseDate || payload.signedDate || Date.now();
          const isTrialStart = lifecycleType === "trial_started";
          const summary = withoutUndefined({
            ...previousSummary,
            originalTransactionId: originalTransactionID,
            productId: transaction.productId || renewal.productId || previousSummary.productId,
            appAccountToken: transaction.appAccountToken || renewal.appAccountToken ||
              previousSummary.appAccountToken,
            environment: transaction.environment || renewal.environment || verified.environment,
            startedAsTrial: previousSummary.startedAsTrial || isTrialStart,
            startedAt: previousSummary.startedAt ||
              ((lifecycleType === "trial_started" || lifecycleType === "subscription_started") ?
                occurredAt : undefined),
            firstPaidAt: lifecycleType === "trial_converted" ? occurredAt :
              previousSummary.firstPaidAt,
            lastEventType: lifecycleType,
            lastNotificationType: notificationType,
            lastUpdatedAt: Date.now(),
          });
          const event = withoutUndefined({
            lifecycleType,
            notificationType,
            subtype,
            notificationUUID: payload.notificationUUID,
            transactionId: transaction.transactionId,
            originalTransactionId: originalTransactionID,
            productId: transaction.productId || renewal.productId,
            appAccountToken: transaction.appAccountToken || renewal.appAccountToken,
            transactionReason: transaction.transactionReason,
            offerType: transaction.offerType,
            offerDiscountType: transaction.offerDiscountType,
            priceMilliunits: transaction.price,
            currency: transaction.currency,
            purchaseDate: transaction.purchaseDate,
            expiresDate: transaction.expiresDate,
            autoRenewStatus: renewal.autoRenewStatus,
            environment: transaction.environment || renewal.environment || verified.environment,
            signedDate: payload.signedDate,
            expirationIntent: renewal.expirationIntent,
            receivedAt: Date.now(),
          });

          write.set(subscriptionRef, summary);
          write.create(eventRef, event);
          if (revocationRef && (payload.signedDate || 0) >= (previousRevocation?.signedDate || 0)) {
            write.set(revocationRef, {revoked: notificationType !== "REFUND_REVERSED",
              signedDate: payload.signedDate || 0,
              revokedAt: transaction.revocationDate || payload.signedDate || Date.now()});
          }
        });
        response.status(200).send("OK");
      } catch (error) {
        logger.error("App Store notification could not be saved", {error});
        response.status(503).send("Storage temporarily unavailable");
      }
    },
);

async function notificationEnabled(uid, type) {
  const setting = CATEGORY_SETTING[type];
  if (!setting) return true;
  const snapshot = await db.ref(`notificationPreferences/${uid}/${setting}`).get();
  return snapshot.val() !== false;
}

async function claimDelivery(uid, type, deliveryKey) {
  const ref = db.ref(`notificationDeliveries/${type}/${uid}/${safeKey(deliveryKey)}`);
  const result = await ref.transaction((current) => {
    if (current !== null) return;
    return Date.now();
  }, undefined, false);
  return {claimed: result.committed, ref};
}

async function tokenRecords(uid) {
  const snapshot = await db.ref(`pushTokens/${uid}`).get();
  const records = [];
  snapshot.forEach((child) => {
    const value = object(child.val());
    if (typeof value.token === "string" && value.token.length > 0) {
      records.push({key: child.key, token: value.token});
    }
  });
  return records;
}

async function sendToUser({uid, type, deliveryKey, title, body, data = {}, expiresAt}) {
  if (!uid || !(await notificationEnabled(uid, type))) return false;

  const records = await tokenRecords(uid);
  if (records.length === 0) return false;

  const delivery = await claimDelivery(uid, type, deliveryKey);
  if (!delivery.claimed) return false;

  const stringData = Object.fromEntries(
      Object.entries({...data, type}).map(([key, value]) => [key, String(value)]),
  );

  try {
    const response = await getMessaging().sendEachForMulticast({
      tokens: records.map((record) => record.token),
      notification: {title, body},
      data: stringData,
      apns: {
        headers: {
          "apns-priority": "10",
          ...(expiresAt ? {"apns-expiration": String(Math.floor(expiresAt / 1000))} : {}),
        },
        payload: {
          aps: {
            sound: "default",
            badge: 1,
            "thread-id": type,
          },
        },
      },
    });

    const removals = {};
    response.responses.forEach((item, index) => {
      const code = item.error?.code;
      if (code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token") {
        removals[`pushTokens/${uid}/${records[index].key}`] = null;
      }
    });
    if (Object.keys(removals).length > 0) {
      try {
        await db.ref().update(removals);
      } catch (error) {
        logger.warn("Invalid push tokens could not be removed", {uid, error});
      }
    }

    if (response.successCount === 0) {
      await delivery.ref.remove();
      return false;
    }
    // 配信済みの通知がある時間帯は、学習へのお誘いを控える。
    // 記録の失敗で送信済み通知を再送しないよう、配信の成否とは分けて扱う。
    try {
      await db.ref(`notificationDeliveries/recent/${uid}`).transaction(
          (current) => Math.max(number(current), Date.now()), undefined, false,
      );
    } catch (error) {
      logger.warn("Recent push delivery could not be recorded", {uid, error});
    }
    return true;
  } catch (error) {
    await delivery.ref.remove();
    logger.error("Push delivery failed", {uid, type, deliveryKey, error});
    throw error;
  }
}

async function guildMemberIds(guildId) {
  const snapshot = await db.ref(`guilds/${guildId}/members`).get();
  return snapshot.exists() ? Object.keys(object(snapshot.val())) : [];
}

async function sendToGuild(guildId, message) {
  const members = await guildMemberIds(guildId);
  await Promise.all(members.map((uid) => sendToUser({...message, uid})));
}

exports.notifyFriendRequest = onValueCreated(
    {...DATABASE_EVENT_OPTIONS, ref: "/friendRequests/{toUid}/{fromUid}"},
    async (event) => {
      const value = object(event.data.val());
      const fromUid = event.params.fromUid;
      const name = value.name || "冒険者";
      await sendToUser({
        uid: event.params.toUid,
        type: "friend_request",
        deliveryKey: fromUid,
        title: "フレンド申請が届きました",
        body: `${name}さんからフレンド申請が届いています。`,
        data: {fromUid},
      });
    },
);

exports.notifyBattleStatus = onValueUpdated(
    {...DATABASE_EVENT_OPTIONS, ref: "/battles/{battleId}"},
    async (event) => {
      const before = object(event.data.before.val());
      const battle = object(event.data.after.val());
      if (!battle.status || battle.status === before.status) return;

      const {battleId} = event.params;
      if (battle.status === "waiting_opponent") {
        const categories = {itPassport: "ITパスポート", fundamentalInfo: "基本情報", appliedInfo: "応用情報",
          security: "情報セキュリティ"};
        await sendToUser({
          uid: battle.opponentUid, type: "battle_invite", deliveryKey: battleId,
          title: `${battle.challengerName || "冒険者"}さんから対戦！`,
          body: `${categories[battle.category] || "クイズ"}の5問クイズが届きました。`,
          data: {battleId},
        });
      } else if (battle.status === "finished") {
        const recipients = new Set([battle.challengerUid, battle.opponentUid].filter(Boolean));
        await Promise.all([...recipients].map((uid) => sendToUser({
          uid, type: "battle_result", deliveryKey: battleId,
          title: "対戦結果が確定しました",
          body: "勝敗と獲得したリーグポイントを確認しよう。",
          data: {battleId},
        })));
      }
    },
);

exports.notifyLeagueResult = onValueCreated(
    {...DATABASE_EVENT_OPTIONS, ref: "/leagueResults/{uid}/{seasonId}"},
    async (event) => {
      const result = object(event.data.val());
      if (!(number(result.finalizedAt) > 0) || !(number(result.rank) > 0)) return;
      const {uid, seasonId} = event.params;
      const tiers = {bronze: "ブロンズ", silver: "シルバー", gold: "ゴールド", master: "マスター"};
      const nextTier = tiers[result.nextTier] || "ブロンズ";
      let title = "週間リーグの結果が確定しました";
      if (result.movement === "promoted") title = `${nextTier}リーグへ昇格！`;
      if (result.movement === "relegated") title = `${nextTier}リーグから再挑戦`;
      const reward = number(result.rewardCoins);
      let message = "新しいリーグを確認しよう。";
      if (reward > 0) {
        message = result.rewardClaimed === true ?
          `${reward}コインは受取済みです。` : `${reward}コインを受け取れます。`;
      }
      await sendToUser({
        uid, type: "weekly_league_result", deliveryKey: seasonId,
        title, body: `最終${number(result.rank)}位。${message}`, data: {seasonId},
      });
    },
);

exports.awardReferralOnFriendship = onValueCreated(
    {
      ...DATABASE_EVENT_OPTIONS,
      instance: process.env.FIREBASE_DATABASE_EMULATOR_HOST ?
        `${process.env.GCLOUD_PROJECT}-default-rtdb` : "itquiz-9b027-default-rtdb",
      ref: "/friends/{inviteeUid}/{inviterUid}",
      retry: true,
    },
    async (event) => {
      const {inviteeUid, inviterUid} = event.params;
      const since = event.data.val()?.since;
      if (!inviteeUid || !inviterUid || inviteeUid === inviterUid || !Number.isFinite(since)) return;
      // Rules verify the sender and approver. Also check the actor when Eventarc includes it.
      if (event.authType !== "unknown" &&
          (event.authType !== "app_user" || ![inviteeUid, inviterUid].includes(event.authId))) return;

      const inviteRef = db.ref(`referralInvites/${inviteeUid}`);
      const [inviteSnapshot, policy] = await Promise.all([
        inviteRef.get(),
        db.ref("referralPolicyV1/cutoverAt").get(),
      ]);
      const cutoverAt = policy.val();
      const invite = object(inviteSnapshot.val());
      // Older rows were writable by anyone. Only records created after the rules took effect can qualify.
      if (!Number.isFinite(cutoverAt) || !Number.isFinite(invite.createdAt) ||
          since < cutoverAt || invite.createdAt < cutoverAt || invite.createdAt > since + 300000) return;
      if (invite.inviterUid !== inviterUid || invite.status === "rewarded") return;
      if (invite.status !== "pending" && invite.status !== "awarding") return;

      if (invite.status === "pending") {
        const [friendsSnapshot, reciprocal] = await Promise.all([
          db.ref(`friends/${inviteeUid}`).get(),
          db.ref(`friends/${inviterUid}/${inviteeUid}/since`).get(),
        ]);
        const friends = object(friendsSnapshot.val());
        if (Object.keys(friends).length !== 1 || friends[inviterUid]?.since !== since ||
            reciprocal.val() !== since) return;
      } else if (invite.eligibleAt !== since) {
        return;
      }

      const appleId = await referralAppleId(inviteeUid);
      if (!appleId) return;

      const reservation = await inviteRef.transaction((currentValue) => {
        if (currentValue === null) return null;
        const current = object(currentValue);
        if (current.inviterUid !== inviterUid || current.createdAt !== invite.createdAt) return;
        if (current.status === "pending" || (current.status === "awarding" && current.eligibleAt === since)) {
          return {...current, status: "awarding", eligibleAt: since};
        }
      }, undefined, false);
      if (!reservation.committed || reservation.snapshot.child("status").val() !== "awarding") return;

      if (!await reserveReferral(appleId, inviteeUid, inviterUid)) {
        await inviteRef.update({status: "ineligible"});
        return;
      }

      const rewardId = safeKey(`referral-${inviteeUid}`);
      await Promise.all([
        applyReferralCoins(inviterUid, rewardId),
        applyReferralCoins(inviteeUid, rewardId),
      ]);

      await sendReferralNotifications(inviteRef, inviteeUid, inviterUid, rewardId);
    },
);

async function sendReferralNotifications(inviteRef, inviteeUid, inviterUid, rewardId) {
  await inviteRef.update({
    status: "rewarded",
    rewardedAt: Date.now(),
    rewardCoins: REFERRAL_REWARD_COINS,
  });

  await Promise.all([
    sendToUser({
      uid: inviterUid,
      type: "referral_reward",
      deliveryKey: rewardId,
      title: "紹介特典 5,000コイン獲得！",
      body: "招待した友達とフレンドになりました。コインを受け取りました。",
      data: {inviteeUid, rewardCoins: REFERRAL_REWARD_COINS},
    }),
    sendToUser({
      uid: inviteeUid,
      type: "referral_reward",
      deliveryKey: rewardId,
      title: "紹介特典 5,000コイン獲得！",
      body: "招待コードでフレンドになりました。コインを受け取りました。",
      data: {inviterUid, rewardCoins: REFERRAL_REWARD_COINS},
    }),
  ]);
}

async function referralAppleId(uid) {
  try {
    const record = await getAuth().getUser(uid);
    return record.disabled ? null : record.providerData.find((provider) => provider.providerId === "apple.com")?.uid;
  } catch (error) {
    if (error.code !== "auth/user-not-found") throw error;
    return null;
  }
}

async function reserveReferral(appleId, inviteeUid, inviterUid) {
  const store = getFirestore();
  const recipientKey = createHash("sha256").update(appleId).digest("hex");
  const pairKey = createHash("sha256").update(JSON.stringify([inviteeUid, inviterUid].sort())).digest("hex");
  const recipientRef = store.collection("referralRecipientsV1").doc(recipientKey);
  const pairRef = store.collection("referralPairsV1").doc(pairKey);
  return store.runTransaction(async (transaction) => {
    const receipts = await transaction.getAll(recipientRef, pairRef);
    for (const receipt of receipts) {
      const existing = receipt.data();
      if (existing && (existing.inviteeUid !== inviteeUid || existing.inviterUid !== inviterUid)) return false;
    }
    const grant = {inviteeUid, inviterUid, createdAt: Date.now()};
    for (const receipt of receipts) {
      if (!receipt.exists) transaction.create(receipt.ref, grant);
    }
    return true;
  });
}

function referralReceiptKeys(user) {
  const keys = JSON.parse(user.referralReceiptKeysV1 ?? "[]");
  if (!Array.isArray(keys) || keys.some((key) => typeof key !== "string")) {
    throw new Error("Invalid referral receipt history");
  }
  return keys;
}

async function applyReferralCoins(uid, rewardId) {
  const userRef = db.ref(`users/${uid}`);
  const transaction = await userRef.transaction((rawUser) => {
    // The RTDB SDK may initially call this with an uncached null before retrying at the server.
    if (rawUser === null) return null;
    if (typeof rawUser !== "object" || Array.isArray(rawUser)) return;
    const keys = referralReceiptKeys(rawUser);
    if (keys.includes(rewardId)) return;
    return {
      ...rawUser,
      userMoney: number(rawUser.userMoney) + REFERRAL_REWARD_COINS,
      referralReceiptKeysV1: JSON.stringify([...keys, rewardId]),
    };
  }, undefined, false);

  const user = object(transaction.snapshot.val());
  if (!referralReceiptKeys(user).includes(rewardId)) {
    throw new Error("Failed to commit referral reward");
  }
}

exports.notifyGuildRaidStarted = onValueWritten(
    {...DATABASE_EVENT_OPTIONS, ref: "/guilds/{guildId}/guildBoss/current"},
    async (event) => {
      const before = object(event.data.before.val());
      const raid = object(event.data.after.val());
      if (raid.status !== "active") return;
      if (before.raidId === raid.raidId && before.status === "active") return;
      const guildId = event.params.guildId;
      const raidId = safeKey(raid.raidId || String(raid.createdAt || Date.now()));
      await sendToGuild(guildId, {
        type: "guild_raid_started",
        deliveryKey: `${guildId}-${raidId}`,
        title: "ギルドボス出現！",
        body: `ボス「${raid.bossName || "謎のボス"}」が現れました。仲間と討伐しよう！`,
        data: {guildId, raidId},
      });
    },
);

exports.notifyGuildRaidCompleted = onValueUpdated(
    {...DATABASE_EVENT_OPTIONS, ref: "/guilds/{guildId}/guildBoss/current"},
    async (event) => {
      const before = object(event.data.before.val());
      const after = object(event.data.after.val());
      if (before.status === "completed" || after.status !== "completed") return;
      const {guildId} = event.params;
      const raidId = safeKey(after.raidId || String(after.createdAt || Date.now()));
      await sendToGuild(guildId, {
        type: "guild_reward",
        deliveryKey: `raid-${raidId}`,
        title: "ギルドボス討伐！",
        body: "討伐完了！ギルド全体で100問正解すると、次のボスが出現します。",
        data: {guildId, raidId},
      });
    },
);

exports.notifyGuildMissionReward = onValueUpdated(
    {...DATABASE_EVENT_OPTIONS, ref: "/guilds/{guildId}/guildProgress"},
    async (event) => {
      const before = object(event.data.before.val());
      const after = object(event.data.after.val());
      const beforeAwards = flattenMissionAwards(object(before.missionAwards));
      const afterAwards = flattenMissionAwards(object(after.missionAwards));
      const newAwardKeys = afterAwards.filter((key) => !beforeAwards.includes(key));
      if (newAwardKeys.length === 0) return;

      const guildId = event.params.guildId;
      await sendToGuild(guildId, {
        type: "guild_reward",
        deliveryKey: `mission-${newAwardKeys.sort().join("+")}`,
        title: "ギルドミッション達成！",
        body: "達成報酬を受け取れます。ギルドを確認しよう。",
        data: {guildId, missionId: newAwardKeys[0]},
      });
    },
);

exports.notifyGuildRankReward = onValueUpdated(
    {...DATABASE_EVENT_OPTIONS, ref: "/guilds/{guildId}/guildProgress"},
    async (event) => {
      const before = object(object(event.data.before.val()).rankAchievements);
      const after = object(object(event.data.after.val()).rankAchievements);
      const newRanks = Object.keys(after).filter((rank) => before[rank] === undefined);
      if (newRanks.length === 0) return;

      const guildId = event.params.guildId;
      const rank = newRanks.sort((a, b) => guildRankOrder(a) - guildRankOrder(b)).at(-1);
      await sendToGuild(guildId, {
        type: "guild_reward",
        deliveryKey: `rank-${rank}`,
        title: `ギルドが${guildRankName(rank)}に到達！`,
        body: "到達報酬を受け取れます。ギルドを確認しよう。",
        data: {guildId, rank},
      });
    },
);

function flattenMissionAwards(awards) {
  const keys = [];
  const lifetime = object(awards.lifetime);
  Object.keys(lifetime).forEach((missionId) => keys.push(`lifetime/${missionId}`));
  const weekly = object(awards.weekly);
  Object.entries(weekly).forEach(([weekId, rawMissions]) => {
    Object.keys(object(rawMissions)).forEach((missionId) => keys.push(`weekly/${weekId}/${missionId}`));
  });
  return keys;
}

exports.sendReviewReminders = onSchedule(
    {...SCHEDULE_OPTIONS, schedule: "*/15 * * * *", timeZone: TIME_ZONE},
    async (event) => {
      const invokedAt = Date.now();
      const scheduledAt = Date.parse(event.scheduleTime);
      const now = Number.isFinite(scheduledAt) ? scheduledAt : invokedAt;
      // 起動が少し遅れても予定枠を使う。大幅に遅れたお誘いは送らない。
      if (invokedAt - now > 10 * 60 * 1000) return;
      const tokenUsers = object((await db.ref("pushTokens").get()).val());
      const uids = Object.keys(tokenUsers);
      await mapLimit(uids, 20, async (uid) => {
        await sendLearningReminder({uid, now, db, sendToUser});
      });
    },
);

exports.finalizeWeeklyLeagues = onSchedule(
    {...SCHEDULE_OPTIONS, schedule: "5 4 * * 1", timeZone: TIME_ZONE, timeoutSeconds: 540},
    async (event) => {
      const now = Date.now();
      const season = scheduledWeeklySeason(event.scheduleTime, now);
      const result = await finalizeWeeklySeason(db, season, {now});
      logger.info("Weekly league finalization", result);
      if (result.unresolved) throw new Error("Some weekly league results need review.");
    },
);

exports.sendWeeklyLeagueWarnings = onSchedule(
    {...SCHEDULE_OPTIONS, schedule: "0 20 * * 0", timeZone: TIME_ZONE},
    async () => {
      const seasonId = weeklySeasonAt(Date.now());
      const expiresAt = weekEnd(seasonId);
      const profiles = object((await db.ref("leagueProfiles").get()).val());
      const groupCache = new Map();

      await mapLimit(Object.entries(profiles), 15, async ([uid, rawProfile]) => {
        const profile = object(rawProfile);
        const groupId = profile.currentGroupId;
        if (profile.currentSeasonId !== seasonId || !groupId) return;
        if (!groupCache.has(groupId)) {
          const members = db.ref(`leagueGroups/${seasonId}/${groupId}/members`).get();
          groupCache.set(groupId, members.then((snapshot) => rankedWeeklyMembers(snapshot.val())));
        }
        const members = await groupCache.get(groupId);
        const rankIndex = members.findIndex(([memberUid]) => memberUid === uid);
        if (rankIndex < 0) return;

        const rank = rankIndex + 1;
        const {promotions, relegations} = weeklyPlacementLimits(members.length);
        const tier = profile.currentTier || "bronze";
        const score = number(members[rankIndex][1]?.score);
        const relegationStart = members.length - relegations + 1;
        let body;
        if (tier !== "master" && promotions > 0 && rank <= promotions + 2) {
          if (rank <= promotions) {
            body = `現在${rank}位、昇格圏です。月曜4時まで順位を守ろう！`;
          } else {
            const target = number(members[promotions - 1]?.[1]?.score);
            body = `現在${rank}位。あと${Math.max(1, target - score + 1)}ポイントで昇格圏です！`;
          }
        } else if (tier !== "bronze" && relegations > 0 && rank >= relegationStart - 2) {
          if (rank >= relegationStart) {
            const target = number(members[relegationStart - 2]?.[1]?.score);
            body = `現在${rank}位。あと${Math.max(1, target - score + 1)}ポイントで残留圏です。`;
          } else {
            body = `現在${rank}位。降格ラインが近づいています。月曜4時までに挑戦しよう。`;
          }
        }
        if (!body) return;
        await sendToUser({
          uid, type: "weekly_league_warning", deliveryKey: seasonId,
          title: "週間リーグ終了まであと8時間", body, data: {seasonId}, expiresAt,
        });
      });
    },
);

function guildRankName(rank) {
  return {bronze: "ブロンズ", silver: "シルバー", gold: "ゴールド", platinum: "プラチナ",
    diamond: "ダイヤモンド", master: "マスター", legend: "レジェンド"}[rank] || rank;
}

function guildRankOrder(rank) {
  return ["beginner", "bronze", "silver", "gold", "platinum", "diamond", "master", "legend"].indexOf(rank);
}

async function mapLimit(items, limit, operation) {
  for (let index = 0; index < items.length; index += limit) {
    await Promise.all(items.slice(index, index + limit).map(operation));
  }
}
