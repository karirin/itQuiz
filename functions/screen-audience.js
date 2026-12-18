"use strict";
const {createHmac, randomBytes} = require("node:crypto");
const {getDatabaseWithUrl} = require("firebase-admin/database");
const {onValueWritten} = require("firebase-functions/v2/database");
const {onSchedule} = require("firebase-functions/v2/scheduler");

const instance = "itquiz-9b027-presence";
const region = "us-central1";
const dayMS = 86400000;
const jstDay = (at) => new Date(at + 9 * 3600000).toISOString().slice(0, 10);
const audience = () => getDatabaseWithUrl(`https://${instance}.firebaseio.com`).ref("screenAudienceV1");

// A group has its own token, so navigation within a mode cannot inflate its audience.
// Learning, practice and gacha use their existing single-screen counts directly.
const modes = new Map([
  ["dungeon", "dungeonBattle", "dungeonResult"],
  ["league", "leagueBattle", "leagueResult"],
  ["story", "storyBattle"],
].flatMap((screens) => screens.map((screen) => [screen, screens[0]])));
const numbered = /^(basicsGuide|basicsQuestion|basicsBoss|basicsRetry|basicsExplanation|basicsClear|basicsGameOver):([1-9]|1[0-6])$/;
function scopesFor(key) {
  const match = numbered.exec(key);
  const screen = match ? match[1] : key;
  const scopes = [["days", "all"], ["days", screen]];
  if (modes.has(screen)) scopes.push(["groups", modes.get(screen)]);
  if (screen.startsWith("basics")) scopes.push(["groups", "basics"]);
  if (match) {
    scopes.push(["groups", "lesson" + match[2]]);
    if (screen === "basicsClear") scopes.push(["groups", "cleared" + match[2]]);
    if (["basicsQuestion", "basicsBoss", "basicsRetry"].includes(screen)) scopes.push(["groups", "questions"]);
  }
  return scopes;
}

// Only the last day for each screen-specific token is needed. Moving a token
// between day buckets lets the dashboard sum a rolling window without counting
// the same account twice. Tokens for different screens cannot be joined by ID.
function record(state, uid, screen, at, now) {
  const day = jstDay(at);
  if (day < jstDay(now - 29 * dayMS) || day > jstDay(now)) return;
  state ??= {key: randomBytes(32).toString("hex"), summary: {startedAt: at}};
  state.members ??= {};
  const summary = state.summary;
  summary.days ??= {};
  let changed = false;
  for (const [collection, name] of scopesFor(screen)) {
    // Keep the original hash input for pre-existing screens.
    const scope = collection === "days" ? name : "group:" + name;
    const buckets = summary[collection] ??= {};
    const token = createHmac("sha256", state.key).update(scope + "\0" + uid).digest("hex").slice(0, 32);
    const previous = state.members[token];
    if (previous && previous >= day) continue;
    if (previous) {
      const old = buckets[previous];
      if (--old[name] === 0) delete old[name];
    }
    state.members[token] = day;
    const row = buckets[day] ??= {};
    row[name] = (row[name] || 0) + 1;
    changed = true;
  }
  if (!changed) return;
  summary.startedAt = Math.min(summary.startedAt, at);
  return state;
}

function prune(state, now) {
  if (!state) return;
  const first = jstDay(now - 29 * dayMS);
  for (const [token, day] of Object.entries(state.members || {})) {
    if (day < first) delete state.members[token];
  }
  for (const buckets of [state.summary.days, state.summary.groups]) {
    for (const day of Object.keys(buckets || {})) {
      if (day < first) delete buckets[day];
    }
  }
  return state;
}

function visit(before, after) {
  if (!after || !Number.isSafeInteger(after.at) || typeof after.screen !== "string" ||
      (!/^[a-z][a-zA-Z]{0,39}$/.test(after.screen) && !numbered.test(after.screen)) || ["all", "constructor", "prototype"].includes(after.screen)) return false;
  return before?.screen !== after.screen || !Number.isSafeInteger(before.at) || jstDay(before.at) !== jstDay(after.at);
}

const countQuestScreenUsers = onValueWritten({
  instance, region, ref: "/active/{uid}/{session}", memory: "256MiB", maxInstances: 2, retry: true,
}, async (event) => {
  const after = event.data.after.val();
  if (!visit(event.data.before.val(), after)) return;
  const now = Date.now();
  await audience().transaction((state) => record(state, event.params.uid, after.screen, after.at, now));
});

const pruneQuestScreenUsers = onSchedule({
  region, schedule: "5 0 * * *", timeZone: "Asia/Tokyo", maxInstances: 1, retryCount: 3,
}, async () => {
  const ref = audience();
  // Transactions may initially see null before the SDK has loaded the data.
  if (!(await ref.get()).exists()) return;
  const now = Date.now();
  await ref.transaction((state) => prune(state, now) ?? null);
});

module.exports = {countQuestScreenUsers, pruneQuestScreenUsers, record, prune, visit};
