"use strict";
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {record, prune, visit, countQuestScreenUsers} = require("../screen-audience");
const at = Date.parse("2026-12-17T14:59:59Z");
const day = 86400000;

test("Only the isolated instance, new screens and first heartbeat after JST midnight qualify", () => {
  const trigger = countQuestScreenUsers.__endpoint.eventTrigger;
  assert.equal(trigger.eventFilters.instance, "itquiz-9b027-presence");
  assert.equal(trigger.eventFilterPathPatterns.ref, "active/{uid}/{session}");
  const home = {screen: "home", at};
  assert.equal(visit(null, home), true);
  assert.equal(visit(home, {...home, at: at + 50}), false);
  assert.equal(visit(home, {...home, at: at + 1000}), true);
  assert.equal(visit(home, {...home, screen: "video"}), true);
  for (const bad of [null, {}, {screen: "home"}, {...home, screen: "all"}, {...home, screen: "__proto__"}]) {
    assert.equal(visit(home, bad), false);
  }
});

test("Duplicates, multiple devices, day changes and out of order retries preserve unique accounts", () => {
  const state = record(null, "first-account", "home", at, at);
  assert.equal(record(state, "first-account", "home", at + 1, at + 1), undefined);
  record(state, "second-account", "home", at, at);
  record(state, "first-account", "video", at, at);
  assert.deepEqual(state.summary.days["2026-12-17"], {all: 2, home: 2, video: 1});
  record(state, "first-account", "video", at + day, at + day);
  assert.equal(record(state, "first-account", "video", at, at + day), undefined);
  assert.deepEqual(state.summary.days["2026-12-17"], {all: 1, home: 2});
  assert.deepEqual(state.summary.days["2026-12-18"], {all: 1, video: 1});
  assert.equal(Object.keys(state.members).length, 5);
  assert.ok(!JSON.stringify(state).includes("account"));
  assert.deepEqual(Object.keys(state.summary).sort(), ["days", "startedAt"]);
  assert.equal(record(state, "first-account", "home", at - 30 * day, at), undefined);
  prune(state, at + 30 * day);
  assert.deepEqual(state.summary.days, {"2026-12-18": {all: 1, video: 1}});
  assert.equal(Object.keys(state.members).length, 2);
  prune(state, at + 31 * day);
  delete state.members;
  delete state.summary.days;
  record(state, "first-account", "home", at + 31 * day, at + 31 * day);
  assert.deepEqual(state.summary.days["2027-01-17"], {all: 1, home: 1});
});

test("Each mode counts an account once across entry, battle, results and retries", () => {
  const state = record(null, "a", "learning", at, at);
  for (const screen of ["practice", "dungeon", "dungeonBattle", "dungeonResult", "leagueBattle",
    "leagueResult", "story", "storyBattle", "gacha"]) record(state, "a", screen, at, at);
  record(state, "b", "league", at, at);
  const row = state.summary.days["2026-12-17"];
  assert.equal(row.all, 2);
  assert.equal(row.learning, 1);
  assert.equal(row.practice, 1);
  assert.equal(row.gacha, 1);
  assert.deepEqual(state.summary.groups["2026-12-17"], {dungeon: 1, league: 2, story: 1});
  record(state, "a", "league", at + day, at + day);
  assert.equal(state.summary.groups["2026-12-17"].league, 1);
  assert.equal(state.summary.groups["2026-12-18"].league, 1);
  prune(state, at + 30 * day);
  assert.deepEqual(state.summary.groups, {"2026-12-18": {league: 1}});
});

test("Lesson audience, question screens, boss and completions exclude regular quiz practice", () => {
  const state = record(null, "a", "basicsAreas", at, at);
  for (const key of ["basicsQuestion:1", "basicsGuide:1", "basicsExplanation:1", "basicsRetry:1",
    "basicsClear:1", "basicsBoss:16", "basicsReview", "basicsReviewClear"]) {
    assert.equal(visit(null, {screen: key, at}), true);
    record(state, "a", key, at, at);
  }
  record(state, "b", "basicsQuestion:1", at, at);
  record(state, "c", "practice", at, at);
  assert.deepEqual(state.summary.groups["2026-12-17"], {basics: 2, questions: 2, lesson1: 2, cleared1: 1, lesson16: 1});
  assert.equal(state.summary.days["2026-12-17"].practice, 1);
  assert.equal(state.summary.days["2026-12-17"].basicsQuestion, 2);
  for (const key of ["practice:1", "basicsClear:0", "basicsClear:17", "basicsGuide:01", "basicsQuestion:1:2"]) {
    assert.equal(visit(null, {screen: key, at}), false);
  }
});
