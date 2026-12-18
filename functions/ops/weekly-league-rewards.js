/* global fetch, AbortSignal */
const {execFileSync} = require("node:child_process");
const {weeklyResults} = require("../weekly-league");

const season = "2026-W46";
const noticeField = "weeklyLeagueW46RecoveryCoins";
const amounts = new Set([50, 100, 300, 500]);

function databaseRequest(base, token, namespace) {
  return async (path, {body, etag} = {}) => {
    const url = `${base}/${path}.json${namespace ? `?ns=${encodeURIComponent(namespace)}` : ""}`;
    const headers = {Authorization: `Bearer ${token}`};
    if (body === undefined) headers["X-Firebase-ETag"] = "true";
    else {
      if (!etag) throw new Error("Conditional write requires an ETag.");
      headers["Content-Type"] = "application/json";
      headers["if-match"] = etag;
    }
    const response = await fetch(url, {
      method: body === undefined ? "GET" : "PUT", headers,
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: AbortSignal.timeout(30_000),
    });
    if (!response.ok && response.status !== 412) throw new Error(`Database request failed: HTTP ${response.status}.`);
    return {value: await response.json(), etag: response.headers.get("etag"), conflict: response.status === 412};
  };
}

function validateResult(row, expected) {
  if (!(row?.finalizedAt > 0) || Object.keys(expected).some((key) =>
    key !== "rewardClaimed" && row[key] !== expected[key])) throw new Error("A stored result disagrees with the standings.");
}

function hasPaid(user, coins) {
  if (!Number.isSafeInteger(user?.userMoney) || user.userMoney < 0) throw new Error("A participant has no valid balance.");
  const paid = user.leagueRewardClaims?.[season] === true;
  if (user[noticeField] !== undefined && (!paid || user[noticeField] !== coins)) {
    throw new Error("A recovery notice disagrees with the reward receipt.");
  }
  return paid;
}

async function creditBalance(request, path, result) {
  for (let attempt = 0; attempt < 8; attempt++) {
    const {value: user, etag} = await request(path);
    if (hasPaid(user, result.rewardCoins)) return 0;
    if (result.rewardClaimed === true) throw new Error("A claimed reward has no balance receipt.");
    const next = {
      ...user,
      userMoney: user.userMoney + result.rewardCoins,
      leagueRewardClaims: {...user.leagueRewardClaims, [season]: true},
      [noticeField]: result.rewardCoins,
    };
    if (!Number.isSafeInteger(next.userMoney)) throw new Error("Invalid resulting balance.");
    const response = await request(path, {body: next, etag});
    if (response.conflict) continue;
    if (response.value?.userMoney !== next.userMoney || !hasPaid(response.value, result.rewardCoins) ||
        response.value[noticeField] !== result.rewardCoins) throw new Error("The reward write could not be verified.");
    return result.rewardCoins;
  }
  throw new Error("Balance changed repeatedly during settlement. Restart to resume safely.");
}

async function markClaimed(request, path, expected) {
  for (let attempt = 0; attempt < 8; attempt++) {
    const {value, etag} = await request(path);
    validateResult(value, expected);
    if (value.rewardClaimed === true) return;
    const response = await request(path, {body: {...value, rewardClaimed: true}, etag});
    if (!response.conflict && response.value?.rewardClaimed === true) return;
  }
  throw new Error("A result could not be marked claimed. Restart to reconcile its balance receipt.");
}

async function visit(rows, visitRow) {
  for (let index = 0; index < rows.length; index += 6) {
    await Promise.all(rows.slice(index, index + 6).map(visitRow));
  }
}

async function repairWeeklyLeagueRewards(request, {apply = false, participantCount} = {}) {
  const groups = (await request(`leagueGroups/${season}`)).value || {};
  const entries = [...weeklyResults(groups)];
  if (!entries.length || (participantCount !== undefined && entries.length !== participantCount)) {
    throw new Error("The settlement participant count has changed.");
  }
  const counts = {season, participants: entries.length, payable: 0, payableCoins: 0,
    credited: 0, creditedCoins: 0, notices: 0, noticeCoins: 0};
  const rewards = entries.filter(([, result]) => amounts.has(result.rewardCoins)).map(([uid, expected]) => ({
    resultPath: `leagueResults/${encodeURIComponent(uid)}/${season}`,
    userPath: `users/${encodeURIComponent(uid)}`,
    expected,
  }));
  const read = async ({resultPath, userPath, expected}) => {
    const [{value: row}, {value: user}] = await Promise.all([request(resultPath), request(userPath)]);
    validateResult(row, expected);
    const paid = hasPaid(user, row.rewardCoins);
    if (row.rewardClaimed === true && !paid) throw new Error("A claimed reward has no balance receipt.");
    return {row, user, paid};
  };
  await visit(rewards, async (reward) => {
    const {paid} = await read(reward);
    if (!paid) {
      counts.payable++;
      counts.payableCoins += reward.expected.rewardCoins;
    }
  });
  if (apply) {
    await visit(rewards, async (reward) => {
      const {row} = await read(reward);
      const added = await creditBalance(request, reward.userPath, row);
      if (added) {
        counts.credited++;
        counts.creditedCoins += added;
      }
      await markClaimed(request, reward.resultPath, reward.expected);
    });
  }
  await visit(rewards, async (reward) => {
    const {row, user, paid} = await read(reward);
    if (apply && (!paid || row.rewardClaimed !== true)) throw new Error("A reward is still unsettled.");
    if (user[noticeField] === row.rewardCoins) {
      counts.notices++;
      counts.noticeCoins += row.rewardCoins;
    }
  });
  return counts;
}

async function main(args) {
  if (args.length > 1 || (args.length && args[0] !== "--apply")) throw new Error("Usage: weekly-league-rewards.js [--apply]");
  const token = execFileSync("gcloud", ["auth", "print-access-token", "--quiet"], {encoding: "utf8"}).trim();
  const request = databaseRequest("https://itquiz-9b027-default-rtdb.firebaseio.com", token);
  console.log(JSON.stringify(await repairWeeklyLeagueRewards(request, {
    apply: args[0] === "--apply", participantCount: 242,
  })));
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
}

module.exports = {databaseRequest, repairWeeklyLeagueRewards};
