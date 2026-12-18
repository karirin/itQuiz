/* global fetch, AbortSignal */
const {execFileSync} = require("node:child_process");
const {isDeepStrictEqual} = require("node:util");
const {weekEnd, weeklyResults} = require("../weekly-league");

const project = "itquiz-9b027";
const database = "https://itquiz-9b027-default-rtdb.firebaseio.com";
const firestore = `https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents`;
const oldPaths = ["leagueProfiles", "leagueGroups", "leagueQueues", "leaguePointReceipts",
  "leagueActivity", "leagueResults", "battles", "userBattles", "battleUsage"];
const originalRules = {rules: {".read": true, ".write": true}};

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
