const tiers = ["bronze", "silver", "gold", "master"];
const WEEK_MS = 7 * 24 * 60 * 60 * 1000;

function weekEnd(season) {
  const match = /^(\d{4})-W(0[1-9]|[1-4]\d|5[0-3])$/.exec(season);
  if (!match) throw new Error("Specify the final week as YYYY-Www.");
  const [, year, week] = match;
  const jan4 = new Date(Date.UTC(Number(year), 0, 4));
  const firstMonday = jan4.getUTCDate() - (jan4.getUTCDay() + 6) % 7;
  // 04:00 JST is 19:00 UTC on the preceding day.
  return Date.UTC(Number(year), 0, firstMonday + 7 * Number(week) - 1, 19);
}

function rankedWeeklyMembers(rawMembers) {
  return Object.entries(rawMembers || {}).sort(([uidA, a], [uidB, b]) =>
    (Number(b.score) || 0) - (Number(a.score) || 0) ||
    (Number(a.scoreReachedAt) || Number.MAX_SAFE_INTEGER) -
    (Number(b.scoreReachedAt) || Number.MAX_SAFE_INTEGER) || uidA.localeCompare(uidB));
}

function weeklyPlacementLimits(count) {
  return {
    promotions: count >= 20 ? 5 : count >= 10 ? 3 : Math.max(0, Math.min(2, count - 1)),
    relegations: count >= 20 ? 5 : count >= 10 ? 3 : 0,
  };
}

function weeklyResults(groups) {
  const results = new Map();
  for (const group of Object.values(groups)) {
    const tierIndex = tiers.indexOf(group.tier);
    if (tierIndex === -1) throw new Error("A final-week group has an invalid tier.");
    const members = rankedWeeklyMembers(group.members);
    const count = members.length;
    const {promotions, relegations} = weeklyPlacementLimits(count);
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

function weeklySeasonAt(timestamp) {
  // Shift the Monday 04:00 JST boundary to UTC midnight.
  const date = new Date(timestamp + 5 * 3600000);
  const weekday = date.getUTCDay() || 7;
  date.setUTCDate(date.getUTCDate() + 4 - weekday);
  const year = date.getUTCFullYear();
  const week = Math.ceil(((date - Date.UTC(year, 0, 1)) / 86400000 + 1) / 7);
  return `${year}-W${String(week).padStart(2, "0")}`;
}

function previousWeeklySeason(timestamp) {
  return weeklySeasonAt(timestamp - WEEK_MS);
}

function scheduledWeeklySeason(scheduleTime, now) {
  const scheduledAt = Date.parse(scheduleTime);
  // A manual Cloud Scheduler run can carry its next scheduled time.
  return previousWeeklySeason(Number.isFinite(scheduledAt) ? Math.min(scheduledAt, now) : now);
}

async function finalizeWeeklySeason(db, season, {now = Date.now(), apply = true} = {}) {
  if (now < weekEnd(season)) throw new Error("The weekly league has not ended.");
  const groups = (await db.ref(`leagueGroups/${season}`).get()).val() || {};
  const results = weeklyResults(groups);
  const groupIds = new Map(Object.entries(groups).flatMap(([groupId, group]) =>
    Object.keys(group.members || {}).map((uid) => [uid, groupId])));
  const counts = {season, groups: Object.keys(groups).length, participants: results.size,
    created: 0, existing: 0, unresolved: 0};
  const participants = [...results];
  for (let offset = 0; offset < participants.length; offset += 12) {
    await Promise.all(participants.slice(offset, offset + 12).map(async ([uid, result]) => {
      const ref = db.ref(`leagueResults/${uid}/${season}`);
      let stored = (await ref.get()).val();
      if (stored === null) {
        if (!apply) {
          counts.created++;
          return;
        }
        const receipt = await db.ref(`users/${uid}/leagueRewardClaims/${season}`).get();
        const outcome = await ref.transaction((current) => {
          if (current !== null) return;
          return {...result, finalizedAt: now, rewardClaimed: result.rewardClaimed || receipt.val() === true};
        }, undefined, false);
        stored = outcome.snapshot.val();
        if (outcome.committed) counts.created++;
      }

      if (!(stored?.finalizedAt > 0) || !tiers.includes(stored.nextTier)) {
        counts.unresolved++;
        return;
      }
      if (apply) {
        const profile = db.ref(`leagueProfiles/${uid}`);
        await profile.transaction((current) => {
          if (current === null) return null;
          if (current.currentSeasonId !== season || current.currentGroupId !== groupIds.get(uid) ||
              current.lastResultSeasonId === season) return;
          return {...current, currentTier: stored.nextTier, lastResultSeasonId: season};
        }, undefined, false);
      }
    }));
  }
  counts.existing = counts.participants - counts.created - counts.unresolved;
  return counts;
}

module.exports = {
  weekEnd, rankedWeeklyMembers, weeklyPlacementLimits, weeklyResults, weeklySeasonAt,
  previousWeeklySeason, scheduledWeeklySeason, finalizeWeeklySeason,
};

