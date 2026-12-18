const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {Buffer} = require("node:buffer");
const {SignedDataVerifier, Environment} = require("@apple/app-store-server-library");
const {buildLearningVideoAccess} = require("../learning-video-access");
const catalog = require("../learning-video-catalog.json");
const timestamp = 1800000000000;
const signedTransaction = "signed-purchase-proof-".repeat(3);
const transaction = {productId: "it_premium_monthly_980", expiresDate: timestamp + 3600000,
  transactionId: "123456", originalTransactionId: "123456"};

function fixture({purchase = transaction, revoked = false, verifier, developerGrant} = {}) {
  const calls = [];
  const handler = buildLearningVideoAccess({catalog, now: () => timestamp,
    verifiers: [{environment: "Production", verifier: verifier || {
      verifyAndDecodeTransaction: async () => purchase,
      verifyAndDecodeRenewalInfo: async () => ({originalTransactionId: "123456", gracePeriodExpiresDate: timestamp + 600000}),
    }}],
    firestore: () => ({collection(name) {
      assert.ok(["learningVideoRevocations", "subscriptionLifecycle", "learningVideoDevelopers"].includes(name));
      return {doc(id) {
        if (name === "learningVideoDevelopers") {
          assert.equal(id, "learner");
          return {get: async () => ({data: () => developerGrant})};
        }
        if (name === "learningVideoRevocations") calls.push(id);
        return {get: async () => ({exists: name === "learningVideoRevocations" && revoked, data: () => undefined})};
      }};
    }}),
    storage: () => ({bucket(name) {
      assert.equal(name, "itquiz-9b027.firebasestorage.app");
      return {file(name) { calls.push(name); return {getSignedUrl: async (options) => {
        calls.push(options); return ["https://storage.googleapis.com/private?signature=verified"];
      }}; }};
    }}),
  });
  return {handler, calls};
}
const request = (extra = {}) => ({auth: {uid: "learner"}, data: {file: "dns.mp4", signedTransaction, ...extra}});

test("requires Firebase authentication and an allowlisted premium lesson", async () => {
  const {handler, calls} = fixture();
  await assert.rejects(handler({...request(), auth: null}), {code: "unauthenticated"});
  for (const file of ["../dns.mp4", "dns_short1.mp4", "dns_preview.mp4", "not-published.mp4"]) {
    await assert.rejects(handler(request({file})), {code: "invalid-argument"});
  }
  await assert.rejects(handler(request({signedTransaction: undefined, isSubscribed: true})), {code: "invalid-argument"});
  assert.equal(calls.length, 0);
});

test("rejects forged signatures using Apple's actual verifier", async () => {
  const roots = ["AppleIncRootCertificate.cer", "AppleRootCA-G2.cer", "AppleRootCA-G3.cer"]
      .map((name) => fs.readFileSync(path.join(__dirname, "../certs", name)));
  const verifier = new SignedDataVerifier(roots, false, Environment.PRODUCTION, "Swift-Beginners-app.it", 6469339499);
  const {handler, calls} = fixture({verifier});
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
  await assert.rejects(handler(request({signedTransaction: `${encode({alg: "none"})}.${encode(transaction)}.forged`})),
      {code: "permission-denied"});
  assert.equal(calls.length, 0);
});

test("expired, revoked, upgraded and unrelated purchases never receive full-video URLs", async () => {
  for (const changes of [{expiresDate: timestamp}, {expiresDate: undefined}, {revocationDate: timestamp - 1},
    {isUpgraded: true}, {productId: "unrelated"}, {transactionId: "../../other"}]) {
    const {handler, calls} = fixture({purchase: {...transaction, ...changes}});
    await assert.rejects(handler(request()), {code: "permission-denied"});
    assert.equal(calls.length, 0);
  }
  const {handler, calls} = fixture({revoked: true});
  await assert.rejects(handler(request()), {code: "permission-denied"});
  assert.deepEqual(calls, ["Production-123456"]);
});

test("a verified active purchase signs only its requested private object", async () => {
  const {handler, calls} = fixture();
  const result = await handler(request());
  assert.equal(result.expiresAt, timestamp + 900000);
  assert.deepEqual(calls, ["Production-123456", "learning-videos/premium-v1/dns_r20261211.mp4",
    {version: "v4", action: "read", expires: timestamp + 900000}]);
});

test("developer mode requires an active administrator grant, never just a client flag", async () => {
  for (const developerGrant of [undefined, {}, {enabled: true}, {enabled: "true", expiresAt: timestamp + 1000},
    {enabled: false, expiresAt: timestamp + 1000}, {enabled: true, expiresAt: timestamp},
    {enabled: true, expiresAt: String(timestamp + 1000)}]) {
    const {handler, calls} = fixture({developerGrant});
    await assert.rejects(handler(request({signedTransaction: undefined, developerMode: true})), {code: "permission-denied"});
    assert.equal(calls.length, 0);
  }
});

test("registered developers can play full lessons and premium shorts without a purchase", async () => {
  const developerGrant = {enabled: true, expiresAt: timestamp + 3600000};
  for (const file of ["dns.mp4", "dns_short2.mp4", "dns_short3.mp4"]) {
    const {handler, calls} = fixture({developerGrant, verifier: {
      verifyAndDecodeTransaction: async () => assert.fail("Developer playback must not require StoreKit"),
    }});
    const result = await handler(request({file, signedTransaction: undefined, developerMode: true}));
    assert.equal(result.expiresAt, timestamp + 900000);
    assert.deepEqual(calls, ["learning-videos/premium-v1/" + (catalog.replacements[file] || file),
      {version: "v4", action: "read", expires: timestamp + 900000}]);
  }
  const {handler} = fixture({developerGrant: {enabled: true, expiresAt: timestamp + 1000}});
  assert.equal((await handler(request({developerMode: true}))).expiresAt, timestamp + 1000);
  for (const file of ["../dns.mp4", "dns_short1.mp4", "unpublished.mp4"]) {
    await assert.rejects(handler(request({file, developerMode: true})), {code: "invalid-argument"});
  }
  await assert.rejects(handler({...request({developerMode: true}), auth: null}), {code: "unauthenticated"});
  for (const developerMode of [false, "true", 1, undefined]) {
    await assert.rejects(handler(request({developerMode, signedTransaction: undefined})), {code: "invalid-argument"});
  }
});

test("all 199 themes preserve free previews and authorize only their premium clips", async () => {
  assert.equal(catalog.topics.length, 199);
  assert.equal(new Set(catalog.topics.map((topic) => topic.id)).size, 199);
  assert.equal(catalog.topics.filter((topic) => topic.id.startsWith("ap_")).length, 58);
  for (const topic of catalog.topics) {
    assert.equal(topic.shorts.length, 3);
    assert.equal(topic.main.access, "premium");
    assert.ok(topic.main.preview.seconds > 0 && topic.main.preview.seconds < topic.main.seconds);
    assert.equal(topic.shorts[0].access, "free");
    for (const file of [topic.main.preview.file, topic.shorts[0].file]) {
      const {handler, calls} = fixture();
      await assert.rejects(handler(request({file})), {code: "invalid-argument"});
      assert.equal(calls.length, 0);
    }
    for (const clip of [topic.main, ...topic.shorts.slice(1)]) {
      assert.equal(clip.access, "premium");
      const {handler, calls} = fixture();
      assert.equal((await handler(request({file: clip.file}))).expiresAt, timestamp + 900000);
      assert.ok(calls.includes("learning-videos/premium-v1/" + clip.file));
    }
  }
});

test("URL expiration is bounded by purchase validity, including verified billing grace", async () => {
  const nearExpiry = fixture({purchase: {...transaction, expiresDate: timestamp + 1000}});
  assert.equal((await nearExpiry.handler(request())).expiresAt, timestamp + 1000);
  const grace = fixture({purchase: {...transaction, expiresDate: timestamp - 1000}});
  assert.equal((await grace.handler(request({signedRenewalInfo: "signed-renewal"}))).expiresAt, timestamp + 600000);
  const wrongRenewal = fixture({purchase: {...transaction, expiresDate: timestamp - 1000}, verifier: {
    verifyAndDecodeTransaction: async () => ({...transaction, expiresDate: timestamp - 1000}),
    verifyAndDecodeRenewalInfo: async () => ({originalTransactionId: "999", gracePeriodExpiresDate: timestamp + 600000}),
  }});
  await assert.rejects(wrongRenewal.handler(request({signedRenewalInfo: "signed-renewal"})), {code: "permission-denied"});
});


test("all legacy main names resolve to the revised private files", async () => {
  assert.equal(Object.keys(catalog.replacements).length, 55);
  for (const [old, revised] of Object.entries(catalog.replacements)) {
    const {handler, calls} = fixture();
    await handler(request({file: old}));
    assert.ok(calls.includes("learning-videos/premium-v1/" + revised));
    assert.ok(!calls.includes("learning-videos/premium-v1/" + old));
  }
});
