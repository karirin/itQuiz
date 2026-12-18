const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {Buffer} = require("node:buffer");
const {createRequire} = require("node:module");
const {initializeApp, deleteApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const apple = require("@apple/app-store-server-library");

function loadReceiver(firestore, Verifier = apple.SignedDataVerifier) {
  const file = path.join(__dirname, "../index.js");
  const localRequire = createRequire(file);
  const handler = (_options, callback) => callback;
  const modules = {
    "firebase-functions/v2/database": {onValueCreated: handler, onValueUpdated: handler, onValueWritten: handler},
    "firebase-functions/v2/scheduler": {onSchedule: handler},
    "firebase-functions/v2/https": {onCall: handler, onRequest: handler},
    "firebase-functions": {logger: {warn() {}, error() {}}},
    "firebase-admin/app": {initializeApp() {}},
    "firebase-admin/database": {getDatabase: () => ({})},
    "firebase-admin/firestore": {getFirestore: () => firestore},
    "firebase-admin/messaging": {getMessaging: () => ({})},
    "./lime-streak-activities": {buildLimeStreakActivities: () => ({})},
    "@apple/app-store-server-library": {...apple, SignedDataVerifier: Verifier},
  };
  const handlers = {};
  const load = vm.compileFunction(fs.readFileSync(file, "utf8"), ["require", "__dirname", "exports"], {filename: file});
  load((name) => modules[name] ?? localRequire(name), path.dirname(file), handlers);
  return handlers.appStoreServerNotifications;
}

async function request(receive, body, method = "POST") {
  const result = {};
  const response = {
    set(name, value) { result[name] = value; return this; },
    status(code) { result.code = code; return this; },
    send(message) { result.message = message; },
  };
  await receive({method, body}, response);
  return result;
}

test("the receiver rejects malformed requests and unsigned notifications using Apple's real verifier", async () => {
  const receive = loadReceiver(undefined);
  assert.deepEqual(await request(receive, {}, "GET"), {Allow: "POST", code: 405, message: "Method Not Allowed"});
  assert.equal((await request(receive, {})).code, 400);
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const forged = `${encode({alg: "none"})}.${encode({notificationType: "TEST"})}.fake`;
  assert.equal((await request(receive, {signedPayload: forged})).code, 400);
});

class FixtureVerifier {
  constructor(_certificates, _checkOnline, environment) {
    this.environment = environment;
  }

  async verifyAndDecodeNotification(payload) {
    const {environment, ...notice} = JSON.parse(payload);
    if (environment !== this.environment) throw new apple.VerificationException(apple.VerificationStatus.INVALID_ENVIRONMENT);
    return notice;
  }

  async verifyAndDecodeTransaction(payload) {
    return JSON.parse(payload);
  }
}

function fixture(environment, notificationType, notificationUUID, transaction) {
  return {signedPayload: JSON.stringify({
    environment, notificationType, notificationUUID, signedDate: 1000,
    data: {signedTransactionInfo: JSON.stringify(transaction)},
  })};
}

test("a valid notification returns a retryable HTTP status on a storage failure", async () => {
  const receive = loadReceiver({collection: () => { throw new Error("offline"); }}, FixtureVerifier);
  const body = fixture(apple.Environment.PRODUCTION, "TEST", "test-event", {});
  assert.equal((await request(receive, body)).code, 503);
});

test("verified refunds revoke video access and refund reversals remove that revocation", async () => {
  const records = new Map();
  const doc = (key) => ({key, collection: (name) => ({doc: (id) => doc(`${key}/${name}/${id}`)})});
  const firestore = {
    collection: (name) => ({doc: (id) => doc(`${name}/${id}`)}),
    runTransaction: async (work) => work({
      get: async (ref) => ({exists: records.has(ref.key), data: () => records.get(ref.key)}),
      set: (ref, value) => records.set(ref.key, value),
      create: (ref, value) => records.set(ref.key, value),
      delete: (ref) => records.delete(ref.key),
    }),
  };
  const receive = loadReceiver(firestore, FixtureVerifier);
  const transaction = {transactionId: "123", originalTransactionId: "100", revocationDate: 2000};
  const refund = fixture(apple.Environment.PRODUCTION, "REFUND", "refund", transaction);
  assert.equal((await request(receive, refund)).code, 200);
  const key = "learningVideoRevocations/Production-123";
  assert.deepEqual(records.get(key), {revoked: true, signedDate: 1000, revokedAt: 2000});
  assert.equal((await request(receive, refund)).code, 200);
  assert.deepEqual(records.get(key), {revoked: true, signedDate: 1000, revokedAt: 2000});
  const reverse = fixture(apple.Environment.PRODUCTION, "REFUND_REVERSED", "reverse", transaction);
  reverse.signedPayload = JSON.stringify({...JSON.parse(reverse.signedPayload), signedDate: 3000});
  assert.equal((await request(receive, reverse)).code, 200);
  assert.equal(records.get(key).revoked, false);
  const delayed = fixture(apple.Environment.PRODUCTION, "REFUND", "delayed-refund", transaction);
  assert.equal((await request(receive, delayed)).code, 200);
  assert.equal(records.get(key).revoked, false);
});

test("emulator storage isolates environments, records conversion and deduplicates concurrent deliveries", {
  skip: !process.env.ITQUIZ_TEST_APP_STORE_STORAGE,
}, async () => {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  const projectId = process.env.GCLOUD_PROJECT;
  assert.match(host ?? "", /^(127\.0\.0\.1|localhost):\d+$/);
  assert.match(projectId ?? "", /^demo-/);
  const app = initializeApp({projectId}, "app-store-test");
  try {
    const db = getFirestore(app);
    const receive = loadReceiver(db, FixtureVerifier);
    const originalTransactionId = `sample-${Date.now()}`;
    const data = {originalTransactionId, productId: "monthly", purchaseDate: 1000};
    const prod = apple.Environment.PRODUCTION;
    const sandbox = apple.Environment.SANDBOX;
    const trial = fixture(prod, "SUBSCRIBED", "trial", {...data, offerDiscountType: apple.OfferDiscountType.FREE_TRIAL});
    const renewal = fixture(prod, "DID_RENEW", "renewal", {...data, purchaseDate: 2000});
    const sandboxOrder = fixture(sandbox, "SUBSCRIBED", "trial", data);

    assert.equal((await request(receive, trial)).code, 200);
    const responses = await Promise.all([request(receive, renewal), request(receive, renewal), request(receive, sandboxOrder)]);
    assert.deepEqual(responses.map(({code}) => code), [200, 200, 200]);
    const prodRef = db.collection("subscriptionLifecycle").doc(`${prod}-${originalTransactionId}`);
    const sandboxRef = db.collection("subscriptionLifecycle").doc(`${sandbox}-${originalTransactionId}`);
    const [production, events, sandboxRecord] = await Promise.all([
      prodRef.get(), prodRef.collection("events").get(), sandboxRef.get(),
    ]);
    assert.equal(production.data().startedAsTrial, true);
    assert.equal(production.data().firstPaidAt, 2000);
    assert.equal(production.data().lastEventType, "trial_converted");
    assert.deepEqual(events.docs.map((row) => row.id).sort(), ["renewal", "trial"]);
    assert.equal(sandboxRecord.data().lastEventType, "subscription_started");
    const base = `http://${host}/v1/projects/${projectId}/databases/(default)/documents/${prodRef.path}`;
    const clientResponses = await Promise.all([
      globalThis.fetch(base),
      globalThis.fetch(`${base}/events/renewal`, {method: "DELETE"}),
    ]);
    assert.deepEqual(clientResponses.map(({status}) => status), [403, 403]);
  } finally {
    await deleteApp(app);
  }
});
