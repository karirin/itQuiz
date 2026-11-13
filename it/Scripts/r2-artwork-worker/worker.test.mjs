import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import test from "node:test";

const require = createRequire(new URL("../../website/package.json", import.meta.url));
const { Miniflare } = require("miniflare");

test("the private R2 route warns and stops at the exact cap under concurrent requests", async () => {
  const notifications = [];
  let notificationAttempts = 0;
  const asset = `itquest-art-v1/${"a".repeat(64)}.png`;
  const url = `https://worker.test/${asset}`;
  const miniflare = new Miniflare({
    modules: true,

    scriptPath: fileURLToPath(new URL("./worker.mjs", import.meta.url)),
    compatibilityDate: "2026-04-01",
    bindings: { R2_DAILY_READ_LIMIT: "5", R2_ALERT_WEBHOOK_URL: "https://alerts.test/r2" },
    r2Buckets: { ARTWORK: "test-artwork" },
    durableObjects: { QUOTA: { className: "DailyQuota", useSQLite: true } },
    outboundService: async (request) => {
      assert.equal(request.method, "POST");
      assert.equal(request.url, "https://alerts.test/r2");
      if (++notificationAttempts === 1) return new Response(null, { status: 503 });
      notifications.push(await request.json());
      return new Response(null, { status: 204 });
    },
  });
  try {
    const bucket = await miniflare.getR2Bucket("ARTWORK");
    await bucket.put(asset, "example image", { httpMetadata: { contentType: "image/png" } });
    assert.equal((await miniflare.dispatchFetch(url, { method: "PUT" })).status, 405);
    assert.equal((await miniflare.dispatchFetch(`${url}?x=1`)).status, 404);

    const statuses = await Promise.all(Array.from({ length: 16 }, async () => {
      const response = await miniflare.dispatchFetch(url);
      if (response.status === 200) {
        assert.equal(response.headers.get("content-type"), "image/png");
        assert.equal(await response.text(), "example image");
      } else {
        assert.equal(response.status, 429);
        assert.ok(Number(response.headers.get("Retry-After")) > 0);
        assert.equal(response.headers.get("Cache-Control"), "no-store");
      }
      return response.status;
    }));
    assert.equal(statuses.filter((status) => status === 200).length, 5);
    assert.equal((await miniflare.dispatchFetch(url)).status, 429);

    const deadline = Date.now() + 8_000;
    while (notifications.length < 2 && Date.now() < deadline) await delay(50);
    assert.deepEqual(notifications.map(({ event, reads }) => [event, reads]), [
      ["near_limit", 4],
      ["limit_reached", 5],
    ]);
    assert.equal(notificationAttempts, 3);
    assert.equal((await miniflare.dispatchFetch(url)).status, 429);
  } finally {
    await miniflare.dispose();
  }
});
