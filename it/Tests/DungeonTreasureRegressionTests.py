"""Execute the treasure grant callback twice to simulate SwiftUI reappearance."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / 'Modal/StoryCoinModalView.swift').read_text()
if '--before-audit' in sys.argv:
    source = (ROOT / 'Investigations/2026-10-29-dungeon-audit/StoryCoinModalView.before.swift.txt').read_text()


def declaration(text, marker):
    start = text.index(marker)
    opening = text.index('{', start)
    depth, end = 1, opening + 1
    while depth:
        depth += (text[end] == '{') - (text[end] == '}')
        end += 1
    return text[start:end].replace('private func', 'func')


swift = r'''
import Foundation
struct InventoryReward {
    struct Item { let displayName = "回復薬" }
    let type = Item()
    let amount = 1
}
struct DungeonBoost {
    enum Kind { case safeShield, attackSurge, coinBonus }
    let type: Kind
    let charges: Int
    let magnitude = 1.5
}
enum DungeonExpansion {
    static func treasure(for id: Int) -> Treasure? { nil }
    static func treasureBoosts(for id: Int) -> [DungeonBoost] { [] }
}
enum DungeonRewardPlanner {
    static func treasureRewards(for id: Int) -> [InventoryReward] { id == 4 ? [InventoryReward()] : [] }
}
final class PositionViewModel {
    static let shared = PositionViewModel()
    var bonusUses = 0, boosts = 0
    func applyCoinTreasureBonus(to amount: Int) -> Int { bonusUses += 1; return amount * 2 }
    func addDungeonBoost(type: DungeonBoost.Kind, charges: Int, magnitude: Double) { boosts += charges }
}
final class AuthManager {
    static let shared = AuthManager()
    var coins = 0, items = 0
    func addMoney(amount: Int) { coins += amount }
    func addItems(_ rewards: [InventoryReward]) { items += rewards.count }
}
'''
swift += declaration(source, 'struct Treasure:') + '\n'
swift += r'''
final class Probe {
    var hasGrantedTreasure = false
    var coinImage = "", coinTitle = ""
    var itemRewards: [InventoryReward] = []
    var dungeonBoostRewards: [DungeonBoost] = []
    var rewardAmount = 0
'''
start = source.index('    let treasures:')
end = source.index('    private var primaryItemReward:', start)
swift += source[start:end]
for method in ['private func setTreasureParameters(', 'private func itemTreasureTitle(', 'private func treasureBoostRewards(']:
    swift += declaration(source, method) + '\n'
swift += r'''
}
var checks = 0
func check(_ condition: Bool, _ message: String) { checks += 1; precondition(condition, message) }
let coins = Probe()
coins.setTreasureParameters(coin: 1)
coins.setTreasureParameters(coin: 1)
check(AuthManager.shared.coins == 200, "reappearing treasure cannot double grant coins")
check(PositionViewModel.shared.bonusUses == 1, "reappearance cannot consume the treasure multiplier twice")
check(coins.rewardAmount == 200, "display retains the awarded amount")
let items = Probe()
items.setTreasureParameters(coin: 4)
items.setTreasureParameters(coin: 4)
check(AuthManager.shared.items == 1 && items.rewardAmount == 0, "item treasure grants exactly once without coins")
let boosts = Probe()
boosts.setTreasureParameters(coin: 14)
boosts.setTreasureParameters(coin: 14)
check(PositionViewModel.shared.boosts == 2, "temporary boosts are not duplicated on reappearance")
let invalid = Probe()
invalid.setTreasureParameters(coin: -1)
check(!invalid.hasGrantedTreasure, "unknown treasure cannot count as awarded")
print("Dungeon treasure regression: \(checks) checks passed")
'''
with tempfile.TemporaryDirectory(prefix='itquiz-treasure-tests-') as tmp:
    directory = Path(tmp)
    (directory / 'Tests.swift').write_text(swift)
    subprocess.run(['xcrun', 'swiftc', '-swift-version', '5', str(directory / 'Tests.swift'), '-o', str(directory / 'tests')], check=True)
    result = subprocess.run([str(directory / 'tests')], text=True, capture_output=True)
    if result.returncode:
        print(result.stderr[:1000])
        result.check_returncode()
    print(result.stdout.splitlines()[-1])
