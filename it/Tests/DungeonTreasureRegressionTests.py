"""Exercise dungeon treasure staging, retries and account-scoped local state."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
story = (ROOT / "Story/StoryView.swift").read_text()
modal = (ROOT / "Modal/StoryCoinModalView.swift").read_text()


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index("{", start)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


assert "addMoney(" not in modal and "addItems(" not in modal
assert "openTreasure(treasure, from: position - 1)" in story
source = r'''
import Foundation
struct Color { init(hex: String) {} }
struct Treasure { let reward: Int }
enum InventoryItemType: String, Codable { case ticket; var userFieldKey: String { "ticket" } }
struct InventoryReward: Codable, Hashable { let type: InventoryItemType; let amount: Int }
enum DungeonRewardPlanner {
    static func treasureRewards(for id: Int) -> [InventoryReward] {
        id == 32 ? [.init(type: .ticket, amount: 1)] : []
    }
}
enum DungeonExpansion {
    static func treasureBoosts(for id: Int) -> [DungeonBoost] {
        id == 32 ? [.init(type: .attackSurge, charges: 3)] : []
    }
}
enum DungeonTreasureCatalog {
    static func treasure(for id: Int) -> Treasure? { id > 0 ? Treasure(reward: 100) : nil }
'''
source += declaration(modal, "static func boosts(for treasureID:") + "\n}\n"
for path in ("Quiz/QuizQuestion.swift", "Quiz/OtomoProgress.swift", "Quiz/ProgressionReward.swift"):
    source += (ROOT / path).read_text() + "\n"
for marker in ("enum DungeonBoostType:", "struct DungeonBoost:",
               "struct DungeonBattleSnapshot:", "private struct DungeonLocalState:"):
    source += declaration(story, marker) + "\n"
source += r'''
final class AudioManager {
    static let shared = AudioManager()
    func playTittleSound() {}
}
final class GuildManager {
    static let shared = GuildManager()
    func recordDungeonStep() {}
}
final class Auth {
    var currentUserId: String?
    var steps = 0
    func recordDungeonStep(position: Int, advanced: Bool) { steps += 1 }
    func recordStoryCompleted(isBoss: Bool) {}
}
final class Model {
    struct Constants { static let finalFloor = 300 }
    let authManager = Auth()
    var progressUserID: String?
    var activeBoosts: [DungeonBoost] = []
    var latestBattleSnapshot: DungeonBattleSnapshot?
    private var localState = DungeonLocalState()
    var pendingTreasurePresentationID: String?
    var supersededSettlementID: String?
    var isPositionFetched = true, isMoving = false, isSettlementPending = false
    var userPosition = 2, canEnterDungeon = true, showMovementError = false
    var coin = 0, treasureCoins = 0, showCoinAlert = false
    let dungeonStaminaCost = 10

    func configure(_ uid: String?) {
        authManager.currentUserId = uid
        progressUserID = uid
        loadDungeonState(for: uid)
        refreshPendingSettlement()
    }
'''
for marker in (
    "    func openTreasure(", "    func finishDungeonSettlement(", "    private func refreshPendingSettlement(",
    "    func addDungeonBoost(", "    private func mergeBoost(", "    private func removeBoost(",
    "    private func loadDungeonState(", "    private func persistDungeonState(",
    "    func consumeAttackBoostMultiplier(", "    func recordBattleSession(", "    var battleWinStreak:"
):
    source += declaration(story, marker) + "\n"
source += r'''
}
var checks = 0
func check(_ condition: Bool, _ message: String) {
    checks += 1
    precondition(condition, message)
}
let uid = "treasure-tests-" + UUID().uuidString
let other = uid + "-other"
let model = Model()
model.configure(uid)
model.addDungeonBoost(type: .coinBonus)
model.openTreasure(5, from: 2)
model.openTreasure(5, from: 2)
let pending = ProgressionRewardOutbox.pending(userID: uid)
check(pending.count == 1 && model.isSettlementPending, "a repeated tap cannot queue another reward")
let coin = pending[0]
check(coin.coins == 160 && coin.dungeon?.consumesCoinBonus == true, "the queued amount captures the active bonus")
check(!model.showCoinAlert && model.activeBoosts.count == 1, "no local effects before settlement")
check(model.finishDungeonSettlement(coin, receipt: .applied), "accepted treasure updates the local state")
check(model.showCoinAlert && model.treasureCoins == 160 && model.activeBoosts.map(\.type) == [.safeShield],
      "present the actual amount and use the bonus once")
let restarted = Model()
restarted.configure(uid)
check(restarted.finishDungeonSettlement(coin, receipt: .applied), "retry after an app restart acknowledges the same chest")
check(restarted.activeBoosts.first?.charges == 1 && restarted.authManager.steps == 0,
      "retries cannot duplicate a shield or increment steps again")
ProgressionRewardOutbox.acknowledge(coin)
restarted.configure(uid)
restarted.openTreasure(32, from: 2)
let supply = ProgressionRewardOutbox.pending(userID: uid)[0]
check(supply.coins == 0 && supply.items.first?.amount == 1, "supply chest queues inventory rather than coins")
check(restarted.finishDungeonSettlement(supply, receipt: .superseded), "another device's claim suppresses local effects")
check(!restarted.activeBoosts.contains { $0.type == .attackSurge }, "superseded treasure does not grant a boost")
ProgressionRewardOutbox.acknowledge(supply)

model.recordBattleSession(accuracy: 50, maxConsecutiveCorrect: 1, correctCount: 1, totalCount: 2, victory: true)
model.configure(other)
check(model.activeBoosts.isEmpty && model.latestBattleSnapshot == nil, "switching accounts never exposes old boosts or stats")
check(!model.finishDungeonSettlement(coin, receipt: .applied), "late acknowledgement from the old account is ignored")
model.configure(uid)
check(model.activeBoosts.first?.type == .safeShield && model.latestBattleSnapshot?.winStreak == 1,
      "switching back restores this account's state")
for key in [uid, other] {
    UserDefaults.standard.removeObject(forKey: "story.dungeon.v2." + key)
    UserDefaults.standard.removeObject(forKey: "progressionRewards.v1." + key)
}
print("Dungeon treasure and account state: \(checks) checks passed")
'''

with tempfile.TemporaryDirectory(prefix="dungeon-treasure-tests-") as folder:
    swift = Path(folder) / "main.swift"
    binary = Path(folder) / "checks"
    swift.write_text(source)
    subprocess.run(["xcrun", "swiftc", "-swift-version", "5", str(swift), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
