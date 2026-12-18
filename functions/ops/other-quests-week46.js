// Recover the 2026-W46 legacy league in the two apps that used the Swift standings.
const {databaseRequest} = require("./weekly-league-rewards");
const {weeklyPlacementLimits, weekEnd} = require("../weekly-league");

const season = "2026-W46";
const notice = "weeklyLeagueW46RecoveryCoins";
const allowedAmounts = [50, 100, 300, 500];
const tiers = ["bronze", "silver", "gold", "master"];
const projects = {
  "drillquiz-5c5b3": "/Users/apple/Desktop/drill/drill/backend/database.rules.json",
  bokiquiz: "/Users/apple/Desktop/bokiQuiz/database.rules.json",
};

function numberOr(value, fallback) {
  if (typeof value !== "number" && typeof value !== "string") return fallback;
  const number = Number(value);
  return Number.isFinite(number) ? number : fallback;
}

function standings(groups) {
  const all = new Map();
  for (const [groupId, group] of Object.entries(groups)) {
    const tier = tiers.indexOf(group.tier);
    if (tier < 0) throw new Error("Invalid league group tier.");
    const members = Object.entries(group.members || {}).map(([uid, value]) => ({
      uid,
      score: Math.trunc(numberOr(value.score, 0)),
      reached: numberOr(value.scoreReachedAt, Number.MAX_VALUE),
    }));
    // Swift's String comparison puts uppercase ASCII IDs before lowercase ones.
    members.sort((a, b) => b.score - a.score || a.reached - b.reached || (a.uid < b.uid ? -1 : 1));
    const {promotions, relegations} = weeklyPlacementLimits(members.length);
    for (const [index, member] of members.entries()) {
      if (all.has(member.uid)) throw new Error("A player belongs to multiple league groups.");
      const rank = index + 1;
      let movement = "stayed";
      let nextTier = tier;
      if (tier < tiers.length - 1 && rank <= promotions) {
        movement = "promoted";
        nextTier++;
      } else if (tier > 0 && rank > members.length - relegations) {
        movement = "relegated";
        nextTier--;
      }
      const rewardCoins = tier === tiers.length - 1 && rank <= 3 ? 500 :
        {promoted: 300, stayed: member.score > 0 ? 100 : 0, relegated: 50}[movement];
      all.set(member.uid, {groupId, result: {tier: group.tier, rank, score: member.score,
        movement, nextTier: tiers[nextTier], rewardCoins}});
    }
  }
  return all;
}

function mismatchFields(stored, expected) {
  return Object.keys(expected).filter(key => stored[key] !== expected[key]);
}

async function visit(rows, fn) {
  const values = [];
  for (let i = 0; i < rows.length; i += 6) {
    values.push(...await Promise.all(rows.slice(i, i + 6).map(fn)));
  }
  return values;
}

function hasReceipt(user) {
  const value = user?.leagueRewardClaims?.[season];
  return value === true || value === 1 || value === "true" || value === "1";
}

async function replace(request, path, transform) {
  for (let attempt = 0; attempt < 8; attempt++) {
    const current = await request(path);
    const body = transform(current.value);
    if (body === undefined) return false;
    const write = await request(path, {body, etag: current.etag});
    if (write.conflict) continue;
    return true;
  }
  throw new Error("Concurrent database changes prevented recovery. The operation can be retried.");
}

async function credit(request, path, coins) {
  let paid = false;
  const credited = await replace(request, path, user => {
    if (!user) return undefined;
    if (hasReceipt(user)) {
      paid = true;
      return undefined;
    }
    const userMoney = user.userMoney + coins;
    if (!Number.isSafeInteger(user.userMoney) || user.userMoney < 0 || !Number.isSafeInteger(userMoney)) {
      throw new Error("A coin balance changed to an unsupported value.");
    }
    return {...user, userMoney, leagueRewardClaims: {...user.leagueRewardClaims, [season]: true}, [notice]: coins};
  });
  return {credited, paid: paid || credited};
}

async function recover(request, {apply = false, expectedCount, deferMissing = false, now = Date.now()} = {}) {
  if (now < weekEnd(season)) throw new Error("This league has not ended.");
  const groups = (await request(`leagueGroups/${season}`)).value || {};
  const players = standings(groups);
  if (!players.size || players.size !== expectedCount) throw new Error("The participant count differs from the audit.");
  const summary = {season, participants: players.size, missing: 0, mismatched: {},
    missingAccounts: 0, invalidBalances: 0, claimedWithoutReceipt: 0, invalidNotices: 0,
    payable: 0, payableCoins: 0, created: 0, credited: 0, creditedCoins: 0, notices: 0, deferred: 0};
  const rows = await visit([...players], async ([uid, {groupId, result}]) => {
    const key = encodeURIComponent(uid);
    const balancePath = `users/${key}`;
    const resultPath = `leagueResults/${key}/${season}`;
    const [stored, user] = await Promise.all([request(resultPath), request(balancePath)]).then(items => items.map(item => item.value));
    if (!stored) summary.missing++;
    else for (const field of mismatchFields(stored, result)) {
      summary.mismatched[field] = (summary.mismatched[field] || 0) + 1;
    }
    const paid = hasReceipt(user);
    if (stored?.rewardCoins > 0 && stored.rewardClaimed === true && !paid) summary.claimedWithoutReceipt++;
    if (user?.[notice] !== undefined) {
      if (!paid || user[notice] !== result.rewardCoins || !allowedAmounts.includes(user[notice])) summary.invalidNotices++;
      else summary.notices++;
    }
    if (result.rewardCoins > 0 && !paid) {
      if (!user) summary.missingAccounts++;
      else if (!Number.isSafeInteger(user.userMoney) || user.userMoney < 0 ||
          !Number.isSafeInteger(user.userMoney + result.rewardCoins)) summary.invalidBalances++;
      else {
        summary.payable++;
        summary.payableCoins += result.rewardCoins;
      }
    }
    return {key, groupId, result, resultPath, balancePath};
  });
  if (!apply) return summary;
  if (Object.keys(summary.mismatched).length || summary.invalidBalances || summary.claimedWithoutReceipt || summary.invalidNotices) {
    throw new Error(`Recovery audit found inconsistent records: ${JSON.stringify(summary)}`);
  }

  await visit(rows, async ({key, groupId, result, resultPath, balancePath}) => {
    const created = await replace(request, resultPath, current => {
      if (current) {
        if (mismatchFields(current, result).length) throw new Error("The stored standings changed during the recovery.");
        return undefined;
      }
      return {...result, rewardClaimed: result.rewardCoins === 0, finalizedAt: now};
    });
    if (created) summary.created++;
    let canMarkClaimed = result.rewardCoins === 0;
    if (allowedAmounts.includes(result.rewardCoins)) {
      let outcome = await credit(request, balancePath, result.rewardCoins);
      if (!outcome.paid && deferMissing) {
        await replace(request, `weeklyLeagueW46DeferredCredits/${key}`, value => {
          if (value === result.rewardCoins) return undefined;
          if (value !== null) throw new Error("The deferred amount disagrees with the standings.");
          return result.rewardCoins;
        });
        // The profile may have been recreated just before the deferred amount was written.
        outcome = await credit(request, balancePath, result.rewardCoins);
        if (!outcome.paid) summary.deferred++;
      }
      canMarkClaimed = outcome.paid;
      if (outcome.credited) {
        summary.credited++;
        summary.creditedCoins += result.rewardCoins;
      }
    }
    if (canMarkClaimed) {
      await replace(request, resultPath, current => current.rewardClaimed === true ?
        undefined : {...current, rewardClaimed: true});
      if (deferMissing && result.rewardCoins > 0) {
        await replace(request, `weeklyLeagueW46DeferredCredits/${key}`, value => value === null ? undefined : null);
      }
    }
    await replace(request, `leagueProfiles/${key}`, profile => {
      if (profile?.currentSeasonId !== season || profile.currentGroupId !== groupId ||
          profile.lastResultSeasonId === season) return undefined;
      return {...profile, currentTier: result.nextTier, lastResultSeasonId: season};
    });
  });
  return summary;
}

async function main() {
  const [project, count, flag] = process.argv.slice(2);
  if (!Object.hasOwn(projects, project) || !/^\d+$/.test(count || "") || (flag && flag !== "--apply")) {
    throw new Error("Usage: other-quests-week46.js <drillquiz-5c5b3|bokiquiz> <audited participant count> [--apply]");
  }
  const base = "/opt/homebrew/lib/node_modules/firebase-tools/lib";
  const auth = require(`${base}/auth`);
  const account = auth.getAllAccounts()[2];
  const {requireAuth} = require(`${base}/requireAuth`);
  await requireAuth({project, user: account.user, tokens: account.tokens, nonInteractive: true});
  const token = await require(`${base}/apiv2`).getAccessToken();
  const request = databaseRequest(`https://${project}-default-rtdb.firebaseio.com`, token);
  const apply = flag === "--apply";
  if (apply) {
    const assert = require("node:assert/strict");
    const fs = require("node:fs");
    assert.deepEqual((await request(".settings/rules")).value, JSON.parse(fs.readFileSync(projects[project])));
  }
  console.log(JSON.stringify({project, apply, ...await recover(request, {
    apply, expectedCount: Number(count), deferMissing: project === "drillquiz-5c5b3",
  })}));
}

if (require.main === module) main().catch(error => { console.error(error.message); process.exitCode = 1; });

module.exports = {standings, recover};
