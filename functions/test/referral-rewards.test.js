const assert = require("node:assert/strict");
const test = require("node:test");
const {createHash} = require("node:crypto");
const {setTimeout: pause} = require("node:timers/promises");
const {initializeApp, deleteApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getDatabase} = require("firebase-admin/database");
const {getFirestore} = require("firebase-admin/firestore");

const serverTime = {".sv": "timestamp"};
const projectId = process.env.ITQUIZ_TEST_REFERRALS && process.env.GCLOUD_PROJECT;

test("authenticated referrals award both accounts once and deny client forgery", {skip: !projectId}, async () => {
  assert.match(projectId, /^demo-/);
  for (const name of ["FIREBASE_AUTH_EMULATOR_HOST", "FIREBASE_DATABASE_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST"]) {
    assert.match(process.env[name] ?? "", /^(127\.0\.0\.1|localhost):\d+$/, name);
  }
  const namespace = `${projectId}-default-rtdb`;
  const app = initializeApp({projectId, databaseURL: `https://${namespace}.firebaseio.com`});
  const db = getDatabase(app);
  const auth = getAuth(app);
  const store = getFirestore(app);
  const tokens = new Map();

  async function signIn(uid, appleId) {
    await auth.createUser({uid});
    if (appleId) await auth.updateUser(uid, {providerToLink: {uid: appleId, providerId: "apple.com"}});
    const customToken = await auth.createCustomToken(uid);
    const host = process.env.FIREBASE_AUTH_EMULATOR_HOST;
    const response = await globalThis.fetch(`http://${host}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=demo`, {
      method: "POST",
      headers: {"Content-Type": "application/json"},
      body: JSON.stringify({token: customToken, returnSecureToken: true}),
    });
    assert.equal(response.status, 200);
    tokens.set(uid, (await response.json()).idToken);
    await db.ref(`users/${uid}`).set({userName: uid, userMoney: 100});
  }

  async function write(uid, path, body, allowed = true, method = "PUT") {
    const url = new globalThis.URL(`http://${process.env.FIREBASE_DATABASE_EMULATOR_HOST}/${path}.json`);
    url.searchParams.set("ns", namespace);
    if (uid) url.searchParams.set("auth", tokens.get(uid));
    const response = await globalThis.fetch(url, {method, body: JSON.stringify(body)});
    const result = await response.text();
    assert.equal(response.status === 200, allowed, `${uid} ${method} ${path}: ${response.status} ${result}`);
  }

  async function invite(invitee, inviter, allowed = true, createdAt = serverTime) {
    await write(invitee, `referralInvites/${invitee}`,
        {inviterUid: inviter, status: "pending", rewardCoins: 5000, createdAt}, allowed);
  }

  function requestPaths(sender, recipient) {
    return {
      [`friendRequests/${recipient}/${sender}`]: {name: sender, level: 1, sentAt: serverTime},
      [`sentFriendRequests/${sender}/${recipient}`]: {name: recipient, sentAt: serverTime},
    };
  }

  function approvalPaths(sender, recipient) {
    return {
      [`friends/${recipient}/${sender}/since`]: serverTime,
      [`friends/${sender}/${recipient}/since`]: serverTime,
      [`friendRequests/${recipient}/${sender}`]: null,
      [`sentFriendRequests/${sender}/${recipient}`]: null,
    };
  }

  async function coins(uid, amount) {
    assert.equal((await db.ref(`users/${uid}/userMoney`).get()).val(), amount, uid);
  }

  async function awaitStatus(uid, ...expected) {
    const ref = db.ref(`referralInvites/${uid}/status`);
    let status;
    for (let attempt = 0; attempt < 60; attempt++) {
      status = (await ref.get()).val();
      if (expected.includes(status)) return status;
      await pause(250);
    }
    assert.ok(expected.includes(status), `${uid}: expected ${expected.join(" or ")}, got ${status}`);
  }

  try {
    const cutoverAt = Date.now() - 60000;
    await db.ref("referralPolicyV1").set({cutoverAt});
    for (const [uid, appleId] of [
      ["inviter"], ["guest"], ["attacker"], ["invitee", "provider-1"], ["reverse", "provider-2"],
      ["duplicate", "provider-3"], ["legacy", "provider-4"], ["old-friend"], ["old-pending", "provider-5"],
      ["mutual-first", "provider-6"], ["mutual-second", "provider-7"],
    ]) await signIn(uid, appleId);

    await write(null, "referralInvites/invitee", {inviterUid: "attacker"}, false);
    await write("attacker", "referralInvites/invitee", {inviterUid: "attacker"}, false);
    await write("attacker", "", requestPaths("invitee", "inviter"), false, "PATCH");
    await write("attacker", "", approvalPaths("invitee", "inviter"), false, "PATCH");
    await write("attacker", "referralPolicyV1/cutoverAt", 0, false);
    await write("attacker", "friendCodes/123456", "attacker");
    await write("invitee", "friendCodes/123456", "invitee", false);
    await invite("invitee", "invitee", false);

    await invite("invitee", "inviter");
    await write("invitee", "", requestPaths("invitee", "inviter"), true, "PATCH");
    await write("invitee", "", approvalPaths("invitee", "inviter"), false, "PATCH");
    await write("inviter", "friends/inviter/invitee/since", serverTime, false);
    await write("inviter", "", approvalPaths("invitee", "inviter"), true, "PATCH");
    await awaitStatus("invitee", "rewarded");
    await coins("inviter", 5100);
    await coins("invitee", 5100);

    await write("invitee", "referralInvites/invitee", null, false);
    await write("invitee", "users/invitee/referralReceiptKeysV1", null, false);
    await write("attacker", "users/invitee", {userMoney: 0}, false);
    await write("invitee", "users/invitee/userName", "renamed");
    await write("invitee", "", {"friends/invitee/inviter": null, "friends/inviter/invitee": null}, true, "PATCH");
    await write("invitee", "", requestPaths("invitee", "inviter"), true, "PATCH");
    await write("inviter", "", approvalPaths("invitee", "inviter"), true, "PATCH");

    await write("inviter", "", requestPaths("inviter", "reverse"), true, "PATCH");
    await invite("reverse", "inviter");
    await write("reverse", "", approvalPaths("inviter", "reverse"), true, "PATCH");
    await awaitStatus("reverse", "rewarded");
    await coins("inviter", 10100);
    await coins("reverse", 5100);
    await coins("invitee", 5100);

    const duplicateHash = createHash("sha256").update("provider-3").digest("hex");
    await store.collection("referralRecipientsV1").doc(duplicateHash).set({inviteeUid: "previous-uid", inviterUid: "inviter"});
    await invite("duplicate", "inviter");
    await write("duplicate", "", requestPaths("duplicate", "inviter"), true, "PATCH");
    await write("inviter", "", approvalPaths("duplicate", "inviter"), true, "PATCH");
    await awaitStatus("duplicate", "ineligible");
    await coins("duplicate", 100);

    await invite("guest", "inviter");
    await write("guest", "", requestPaths("guest", "inviter"), true, "PATCH");
    await write("inviter", "", approvalPaths("guest", "inviter"), true, "PATCH");
    await db.ref("referralInvites/legacy").set({inviterUid: "inviter", status: "pending", rewardCoins: 5000, createdAt: cutoverAt - 1});
    await write("legacy", "", requestPaths("legacy", "inviter"), true, "PATCH");
    await write("inviter", "", approvalPaths("legacy", "inviter"), true, "PATCH");
    await db.ref("friendRequests/old-pending/inviter").set({sentAt: cutoverAt - 1});
    await invite("old-pending", "inviter");
    await write("old-pending", "", approvalPaths("inviter", "old-pending"), false, "PATCH");
    await db.ref("friendRequests/old-friend/inviter").set({sentAt: cutoverAt - 1});
    await write("old-friend", "", approvalPaths("inviter", "old-friend"), true, "PATCH");

    await invite("mutual-first", "mutual-second");
    await write("mutual-first", "", requestPaths("mutual-first", "mutual-second"), true, "PATCH");
    await invite("mutual-second", "mutual-first");
    await write("mutual-second", "", approvalPaths("mutual-first", "mutual-second"), true, "PATCH");
    const mutual = await Promise.all(["mutual-first", "mutual-second"].map((uid) => awaitStatus(uid, "rewarded", "ineligible")));
    assert.deepEqual(mutual.sort(), ["ineligible", "rewarded"]);
    await coins("mutual-first", 5100);
    await coins("mutual-second", 5100);

    await pause(500);
    await coins("inviter", 10100);
    await coins("guest", 100);
    await coins("legacy", 100);
    await coins("old-pending", 100);
  } finally {
    await deleteApp(app);
  }
});
