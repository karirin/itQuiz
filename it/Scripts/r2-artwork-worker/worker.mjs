import { DurableObject } from "cloudflare:workers";

const maxReadsPerDay = 10_000;
const dayMilliseconds = 86_400_000;
const artworkPath = /^\/itquest-art-v1\/[a-f0-9]{64}\.(png|jpe?g|heic)$/;
const retrySeconds = (now) => Math.ceil((dayMilliseconds - now % dayMilliseconds) / 1_000);

function unavailable(status, retryAfter) {
  const headers = { "Cache-Control": "no-store" };
  if (retryAfter) headers["Retry-After"] = String(retryAfter);
  return new Response(null, { status, headers });
}

export default {
  async fetch(request, env) {
    if (request.method !== "GET") {
      return new Response(null, { status: 405, headers: { Allow: "GET", "Cache-Control": "no-store" } });
    }
    const { pathname, search } = new URL(request.url);
    if (search || !artworkPath.test(pathname)) return unavailable(404);

    try {
      const quota = await env.QUOTA.getByName("itquest-r2-artwork").reserve();
      if (!quota.allowed) return unavailable(429, quota.retryAfter);
      const object = await env.ARTWORK.get(pathname.slice(1));
      if (!object) return unavailable(404);

      const headers = new Headers();
      object.writeHttpMetadata(headers);
      headers.set("Cache-Control", "public, max-age=3600, immutable");
      headers.set("Content-Length", String(object.size));
      headers.set("ETag", object.httpEtag);
      headers.set("X-Content-Type-Options", "nosniff");
      return new Response(object.body, { headers });
    } catch {
      return unavailable(503, 60);
    }
  },
};

export class DailyQuota extends DurableObject {
  async reserve() {
    // The optional override only permits smaller budgets, including in local tests.
    const configured = Number(this.env.R2_DAILY_READ_LIMIT);
    const limit = Number.isSafeInteger(configured) && configured > 0
      ? Math.min(configured, maxReadsPerDay)
      : maxReadsPerDay;

    return this.ctx.storage.transaction(async (tx) => {
      const now = Date.now();
      const day = new Date(now).toISOString().slice(0, 10);
      const previous = await tx.get("daily-reads");
      const reads = previous?.day === day ? previous.reads : 0;
      if (reads >= limit) return { allowed: false, retryAfter: retrySeconds(now) };

      const next = reads + 1;
      await tx.put("daily-reads", { day, reads: next });
      if (next === Math.max(1, Math.floor(limit * 0.8)) || next === limit) {
        const pending = await tx.get("alerts") ?? [];
        const event = next === limit ? "limit_reached" : "near_limit";
        pending.push({ id: `${day}:${event}`, event, day, reads: next, limit });
        // Bound retained failures if the webhook is unreachable for several days.
        await tx.put("alerts", pending.slice(-8));
        if (await tx.getAlarm() === null) await tx.setAlarm(now);
      }
      return { allowed: true };
    });
  }

  async alarm() {
    const pending = await this.ctx.storage.get("alerts") ?? [];
    for (const alert of pending) {
      if (this.env.R2_ALERT_WEBHOOK_URL) {
        const url = new URL(this.env.R2_ALERT_WEBHOOK_URL);
        if (url.protocol !== "https:" || url.username || url.password) {
          throw new Error("R2 alert webhook must use an HTTPS endpoint");
        }
        const response = await fetch(url, {
          method: "POST",
          redirect: "manual",
          signal: AbortSignal.timeout(5_000),
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            ...alert,
            text: `IT Quest R2: ${alert.reads}/${alert.limit} reads on ${alert.day} UTC (${alert.event})`,
          }),
        }).catch(() => { throw new Error("R2 alert request failed"); });
        if (!response.ok) throw new Error(`R2 alert delivery failed: HTTP ${response.status}`);
      } else {
        console.warn("IT Quest R2 usage alert", alert);
      }
      await this.ctx.storage.transaction(async (tx) => {
        const remaining = (await tx.get("alerts") ?? []).filter((item) => item.id !== alert.id);
        if (remaining.length) await tx.put("alerts", remaining);
        else await tx.delete("alerts");
      });
    }
  }
}
