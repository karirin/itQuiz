"""Execute production five-draw and transaction logic with a retrying Firebase double."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index('{', start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


source = (ROOT / 'Gacha/GachaView.swift').read_text()
swift = '''
import Foundation
struct Color {
    init(hex: String) {}
    init(red: Double, green: Double, blue: Double) {}
    static let gray = Color(red: 0, green: 0, blue: 0)
    static let blue = gray, cyan = gray, purple = gray, pink = gray, orange = gray, yellow = gray, red = gray, white = gray
    func opacity(_ value: Double) -> Self { self }
}
'''
swift += (ROOT / 'Gacha/LimitedGachaEvent.swift').read_text() + '\n'
for marker in ['enum GachaRarity:', 'enum GachaMode {', 'class GachaManager {']:
    swift += declaration(source, marker) + '\n'
swift += declaration((ROOT / 'Gacha/GachaFiveDrawView.swift').read_text(), 'struct GachaFiveReward:') + '\n'
swift += '''
enum R2ArtworkCatalog { static let isPrototype = true }
struct Avatar { let name: String; let attack: Int; let health: Int; let usedFlag: Int; let count: Int }
enum InventoryItemType { case ticket; var userFieldKey: String { "ticket" } }
final class MutableData { var value: Any?; init(_ value: Any?) { self.value = value } }
struct DataSnapshot { let value: Any? }
struct TransactionResult {
    let committed: Bool
    static func abort() -> Self { Self(committed: false) }
    static func success(withValue: MutableData) -> Self { Self(committed: true) }
}
enum Event { case value }
final class Database {
    static let shared = Database()
    var data: [String: Any] = [:]
    var fail = false
    static func database() -> Database { shared }
    func reference() -> DatabaseReference { DatabaseReference() }
}
final class DatabaseReference {
    var key: String? { UUID().uuidString }
    func child(_ name: String) -> Self { self }
    func childByAutoId() -> Self { self }
    func observeSingleEvent(of: Event, with callback: (DataSnapshot) -> Void, withCancel: (Error) -> Void) {
        callback(DataSnapshot(value: Database.shared.data))
    }
    func runTransactionBlock(_ block: (MutableData) -> TransactionResult,
        andCompletionBlock completion: (Error?, Bool, DataSnapshot?) -> Void) {
        let database = Database.shared
        // Invoke once with an empty cache, then replay from server state.
        _ = block(MutableData(nil))
        let current = MutableData(database.data)
        let result = block(current)
        let committed = result.committed && !database.fail
        if committed { database.data = current.value as! [String: Any] }
        completion(nil, committed, DataSnapshot(value: database.data))
    }
}
final class AuthManager {
    static var hasUnlimitedCoins = false
    var currentUserId: String? = "user"
    var money = 0
    func intValue(from value: Any?) -> Int { value as? Int ?? 0 }
    func setInventoryCount(_ count: Int, for type: InventoryItemType) {}
    func ownedAvatar(from data: [String: Any]) -> Avatar? {
        guard let name = data["name"] as? String, let attack = data["attack"] as? Int,
              let health = data["health"] as? Int else { return nil }
        return Avatar(name: name, attack: attack, health: health,
                      usedFlag: data["usedFlag"] as? Int ?? 0, count: data["count"] as? Int ?? 1)
    }
    func saveOfflineOwnedAvatars(_ avatars: [Avatar], userId: String) {}

'''
auth = (ROOT / 'Managers/AuthManager.swift').read_text()
for marker in ['    func commitGachaResult(', '    func commitGachaResults(']:
    swift += declaration(auth, marker) + '\n'
swift += '''
}
var checks = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    precondition(condition(), message)
}
let auth = AuthManager()
let a = Avatar(name: "A", attack: 10, health: 20, usedFlag: 0, count: 1)
let b = Avatar(name: "B", attack: 30, health: 40, usedFlag: 0, count: 1)
func commit(_ avatars: [Avatar], cost: Int) -> Bool {
    var result: Bool?
    auth.commitGachaResults(avatars: avatars, coinCost: cost) { result = $0 }
    while result == nil { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
    return result!
}
Database.shared.data = ["userMoney": 3000, "avatars": ["old": ["name": "A", "count": 2, "usedFlag": 1]]]
check(commit([a, b, b, a, b], cost: 1500), "Batch should commit")
check(auth.money == 1500, "Charge five costs exactly once even after retry")
let inventory = Database.shared.data["avatars"] as! [String: [String: Any]]
check(inventory.count == 2, "Duplicates must merge by name")
check(inventory["old"]!["count"] as! Int == 4, "Existing count must increase twice")
check(inventory["old"]!["usedFlag"] as! Int == 1, "Equipped companion must stay equipped")
let new = inventory.values.first { $0["name"] as? String == "B" }!
check(new["count"] as! Int == 3, "New repeated companion must have count three")
check(new["attack"] as! Int == 30, "New companion stats must persist")
let before = NSDictionary(dictionary: Database.shared.data)
check(!commit([a,b,b,a,b], cost: 1501), "Insufficient coins must fail")
check(before.isEqual(to: Database.shared.data), "Failure must preserve coins and inventory")
Database.shared.fail = true
check(!commit([a,b,b,a,b], cost: 1500), "Server failure must fail")
check(before.isEqual(to: Database.shared.data), "Server failure must preserve all state")
Database.shared.fail = false
check(!commit([], cost: 100), "Empty batch cannot spend coins")
check(!commit([a], cost: -1), "Negative cost cannot commit")
// The old single-draw API still delegates correctly, including ticket payment.
Database.shared.data = ["userMoney": 100, "ticket": 1]
var singleResult: Bool?
auth.commitGachaResult(avatar: a, ticketType: .ticket) { singleResult = $0 }
while singleResult == nil { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
check(singleResult == true, "Single-ticket API must still commit")
check(Database.shared.data["userMoney"] as! Int == 100, "Ticket must not spend coins")
check(Database.shared.data["ticket"] as! Int == 0, "Ticket must be spent exactly once")
let singleInventory = Database.shared.data["avatars"] as! [String: [String: Any]]
check(singleInventory.count == 1, "Single draw must award only one")
auth.currentUserId = nil
check(!commit([a,b,b,a,b], cost: 0), "Signed-out draw cannot commit")
auth.currentUserId = "user"
for mode in [GachaMode.normal, .rare, .meka, .god, .guardian, .deepSea] {
    let manager = GachaManager(mode: mode)
    for _ in 0..<100 {
        let items = manager.drawFive()
        check(items.count == 5, "Every batch must contain five")
        check(items.allSatisfy { item in manager.catalogItems.contains { $0.name == item.name } }, "Batch must use its own catalog")
    }
}
let itemA = GachaManager.Item(name: "A", attack: 10, health: 20, probability: 1, rarity: .normal)
let itemB = GachaManager.Item(name: "B", attack: 30, health: 40, probability: 1, rarity: .rare)
let rewards = GachaFiveReward.make(items: [itemA, itemB, itemB, itemA, itemB], ownedNames: ["A"])
check(rewards.map(\\.isNew) == [false, true, false, false, false], "NEW appears only for first new occurrence")
check(Set(rewards.map(\\.id)).count == 5, "Repeated companions need unique display identities")
print("FiveGacha: \\(checks) production logic checks passed")
'''
with tempfile.TemporaryDirectory(prefix='five-gacha-tests-') as directory:
    path = Path(directory) / 'main.swift'
    path.write_text(swift)
    binary = Path(directory) / 'tests'
    subprocess.run(['xcrun', 'swiftc', str(path), '-o', str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
