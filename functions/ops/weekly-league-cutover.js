/* global fetch, AbortSignal */
const {execFileSync} = require("node:child_process");
const {isDeepStrictEqual} = require("node:util");

const project = "itquiz-9b027";
const database = "https://itquiz-9b027-default-rtdb.firebaseio.com";
const firestore = `https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`;
const oldPaths = ["leagueProfiles", "leagueGroups", "leagueQueues", "leaguePointReceipts",
  "leagueActivity", "leagueResults", "battles", "userBattles", "battleUsage"];
const tiers = ["bronze", "silver", "gold", "master"];
const originalRules = {rules: {".read": true, ".write": true}};

function weekEnd(season) {
  const match = /^(\d{4})-W(0[1-9]|[1-4]\d|5[0-3])$/.exec(season);
  if (!match) throw new Error("Specify the final week as YYYY-Www.");
  const [, year, week] = match;
  const jan4 = new Date(Date.UTC(Number(year), 0, 4));
  const firstMonday = jan4.getUTCDate() - (jan4.getUTCDay() + 6) % 7;
  // 04:00 JST is 19:00 UTC on the preceding day.
  return Date.UTC(Number(year), 0, firstMonday + 7 * Number(week) - 1, 19);
}

function cutoffRules(end) {
  const openUntil = `now < ${end}`;
  const unchangedPaths = oldPaths.map((path) => `$path !== '${path}'`).join(" && ");
  const rules = {".read": true, "$path": {".write": unchangedPaths}};
  for (const path of oldPaths) rules[path] = {".write": openUntil};
  // A released old client can still acknowledge an already-issued reward.
  rules.leagueResults.$uid = {$season: {rewardClaimed: {
    ".write": "auth != null && auth.uid === $uid && newData.val() === true && data.parent().child('finalizedAt').isNumber()",
  }}};
  return {rules};
}

function weeklyResults(groups) {
  const results = new Map();
  for (const group of Object.values(groups)) {
    const tierIndex = tiers.indexOf(group.tier);
    if (tierIndex === -1) throw new Error("A final-week group has an invalid tier.");
    const members = Object.entries(group.members || {}).sort(([uidA, a], [uidB, b]) =>
      (Number(b.score) || 0) - (Number(a.score) || 0) ||
      (Number(a.scoreReachedAt) || Number.MAX_SAFE_INTEGER) -
      (Number(b.scoreReachedAt) || Number.MAX_SAFE_INTEGER) || uidA.localeCompare(uidB));
    const count = members.length;
    const promotions = count >= 20 ? 5 : count >= 10 ? 3 : Math.min(2, count - 1);
    const relegations = count >= 20 ? 5 : count >= 10 ? 3 : 0;
    members.forEach(([uid, member], index) => {
      if (results.has(uid)) throw new Error("A player belongs to multiple final-week groups.");
      const rank = index + 1;
      const score = Number(member.score) || 0;
      let movement = "stayed";
      let nextTier = group.tier;
      if (tierIndex < tiers.length - 1 && rank <= promotions) {
        movement = "promoted";
        nextTier = tiers[tierIndex + 1];
      } else if (tierIndex > 0 && rank > count - relegations) {
        movement = "relegated";
        nextTier = tiers[tierIndex - 1];
      }
      const rewardCoins = group.tier === "master" && rank <= 3 ? 500 :
        {promoted: 300, relegated: 50, stayed: score > 0 ? 100 : 0}[movement];
      results.set(uid, {tier: group.tier, rank, score, movement, nextTier,
        rewardCoins, rewardClaimed: rewardCoins === 0});
    });
  }
  return results;
}

async function main([season, mode = "audit"]) {
  if (!["audit", "arm", "cutover"].includes(mode)) throw new Error("Mode must be audit, arm, or cutover.");
  const end = weekEnd(season);
  const token = execFileSync("gcloud", ["auth", "print-access-token", "--quiet"], {encoding: "utf8"}).trim();
  async function request(url, {method = "GET", body, headers = {}} = {}) {
    const response = await fetch(url, {method, signal: AbortSignal.timeout(30000),
      headers: {Authorization: `Bearer ${token}`, ...headers,
        ...(body === undefined ? {} : {"Content-Type": "application/json"})},
      body: body === undefined ? undefined : JSON.stringify(body)});
    if (!response.ok && response.status !== 412) {
      throw new Error(`${method} failed with HTTP ${response.status}.`);
    }
    return {status: response.status, value: await response.json(), etag: response.headers.get("etag")};
  }
  const rulesURL = database + "/.settings/rules.json";
  const desiredRules = cutoffRules(end);
  const currentRules = (await request(rulesURL)).value;
  const armed = isDeepStrictEqual(currentRules, desiredRules);
  const liveGroups = (await request(`${database}/leagueGroups.json?shallow=true`)).value || {};
  if (Object.keys(liveGroups).some((key) => /^\d{4}-W\d{2}$/.test(key) && key > season)) {
    throw new Error("A newer weekly league already has groups. Choose the final week again.");
  }
  const groups = (await request(`${database}/leagueGroups/${season}.json`)).value || {};
  const expected = weeklyResults(groups);
  if (!expected.size) throw new Error("No participants found for the specified final week.");

  if (mode === "arm") {
    if (Date.now() >= end) throw new Error("Arm the freeze before the final week's normal end.");
    if (!armed) {
      if (!isDeepStrictEqual(currentRules, originalRules)) throw new Error("The live RTDB rules have changed; review them before arming.");
      await request(rulesURL, {method: "PUT", body: desiredRules});
      if (!isDeepStrictEqual((await request(rulesURL)).value, desiredRules)) {
        throw new Error("Could not verify that the final-week freeze is armed.");
      }
    }
    console.log(JSON.stringify({season, participants: expected.size, closesAt: new Date(end), armed: true}));
    return;
  }

  if (mode === "cutover" && (!armed || Date.now() < end)) {
    throw new Error("Cutover requires an armed freeze and a completed final week.");
  }

  let finalized = 0;
  let pendingRewards = 0;
  const rows = [...expected.entries()];
  for (let offset = 0; offset < rows.length; offset += 8) {
    await Promise.all(rows.slice(offset, offset + 8).map(async ([uid, result]) => {
      const url = `${database}/leagueResults/${encodeURIComponent(uid)}/${season}.json`;
      let current = await request(url, {headers: {"X-Firebase-ETag": "true"}});
      if (!current.value && mode === "cutover") {
        if (!current.etag) throw new Error("Cannot finalize safely without a result version.");
        await request(url, {method: "PUT", headers: {"if-match": current.etag},
          body: {...result, finalizedAt: Date.now()}});
        current = await request(url);
      }
      if (!current.value) return;
      if (!(current.value.finalizedAt > 0) || ![0, 50, 100, 300, 500].includes(current.value.rewardCoins)) {
        throw new Error("An existing result has invalid reward data. It has been left intact.");
      }
      finalized++;
      if (current.value.rewardCoins > 0 && current.value.rewardClaimed !== true) pendingRewards++;
    }));
  }
  console.log(JSON.stringify({season, groups: Object.keys(groups).length, participants: expected.size,
    finalized, pendingRewards, closesAt: new Date(end), armed}));
  if (mode !== "cutover") return;
  if (finalized !== expected.size) throw new Error("Some final-week results are missing.");
  for (const job of ["finalizeWeeklyLeagues", "sendWeeklyLeagueWarnings"]) {
    const id = `firebase-schedule-${job}-us-central1`;
    const args = ["--location", "us-central1", "--project", project, "--quiet"];
    const state = execFileSync("gcloud", ["scheduler", "jobs", "describe", id, ...args,
      "--format=value(state)"], {encoding: "utf8"}).trim();
    if (state === "ENABLED") execFileSync("gcloud", ["scheduler", "jobs", "pause", id, ...args]);
    else if (state !== "PAUSED") throw new Error(`Unexpected scheduler state for ${job}.`);
  }
  await request(`${firestore}/rankedLeagueRelease/current`, {method: "PATCH", body: {fields: {
    active: {booleanValue: true},
    finalizedSeason: {stringValue: season},
    activatedAt: {timestampValue: new Date().toISOString()},
  }}});
  console.log("Ranked league is open.");
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}

module.exports = {weekEnd, cutoffRules, weeklyResults};
