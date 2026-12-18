"""Check the shop, verified credits and zero-coin ad gates without live purchases."""
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
store = (ROOT / "App/StoreKitView.swift").read_text()
shop = (ROOT / "Modal/CoinModalView.swift").read_text()
auth = (ROOT / "Managers/AuthManager.swift").read_text()
products = json.loads((ROOT.parent / "StoreKit.storekit").read_text())["products"]
expected = {"it.coin1000": (1000, 100), "it.coin4000": (4000, 200), "it.coin15000": (15000, 500)}


def declaration(source, marker):
    start = source.index(marker)
    opening = source.index("{", start)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end] + "\n"


assert {p["productID"] for p in products} == set(expected)
for product in products:
    amount, price = expected[product["productID"]]
    assert product["type"] == "Consumable" and int(product["displayPrice"]) == price
    localized = next(l for l in product["localizations"] if l["locale"] == "ja")
    assert localized["description"] == localized["displayName"] == product["referenceName"] == f"{amount}コイン"

assert ".addMoney(" not in store + shop, "Credit only through verified receipts"
assert "CoinPurchaseCatalog.coinAmount(for: product.id)" in shop and "product.displayPrice" in shop
assert "product.displayName.filter" not in store + shop
assert "packageInfo.coinAmount" in declaration(shop, "struct CoinPackageCard:")
for prefix in ("", "Story"):
    quiz = (ROOT / f"Quiz/{prefix}QuizView.swift").read_text()
    result = (ROOT / f"Quiz/{prefix}QuizResultView.swift").read_text()
    assert "playerMoney > 0" in quiz.split(".quizResultRewardPreloading(isEnabled:")[1].split(")")[0]
    assert "rewardedCoinBonusAmount > 0" in result.split(".quizResultRewardPreloading(isEnabled:")[1].split(")")[0]
    assert "rewardedCoinBonusAmount > 0 { rewardedCoinBonusCard }" in result
    handler = declaration(result, "private func handleRewardedCoinBonus()")
    assert handler.index("guard rewardedCoinBonusAmount > 0") < handler.index("quizResultRewardAd.present(")

swift = r'''
import Foundation
enum StoreKit {
    struct Transaction {
        enum Kind { case consumable, autoRenewable }
        let id: UInt64
        let productID: String
        var productType: Kind = .consumable
        var revocationDate: Date? = nil
    }
}
struct Snapshot { let value: Any?; func exists() -> Bool { value != nil } }
final class MutableData { var value: Any?; init(_ value: Any?) { self.value = value } }
enum Event { case value }
struct TransactionResult {
    let committed: Bool
    static func abort() -> Self { Self(committed: false) }
    static func success(withValue: MutableData) -> Self { Self(committed: true) }
}
final class Database {
    static let shared = Database()
    static func database() -> Database { shared }
    var user: [String: Any] = ["userMoney": 37]
    func reference() -> Database { self }
    func child(_ key: String) -> Database { self }
    func observeSingleEvent(of: Event, with callback: (Snapshot) -> Void, withCancel: (Error) -> Void) {
        callback(Snapshot(value: user))
    }
    func runTransactionBlock(_ block: (MutableData) -> TransactionResult,
                             andCompletionBlock completion: (Error?, Bool, Snapshot?) -> Void) {
        let current = MutableData(user)
        let applied = block(current).committed
        if applied { user = current.value as! [String: Any] }
        completion(nil, applied, Snapshot(value: user))
    }
}
final class AuthManager {
    static let shared = AuthManager()
    var currentUserId: String? = "test"
    var money = 0
'''
swift += declaration(auth, "func grantPurchasedCoins(") + "}\n"
swift += declaration(store, "enum CoinPurchaseCatalog")
swift += declaration(store, "func fulfillCoinPurchase(")
swift += declaration(shop, "struct CoinPackageInfo")
swift += r'''
@main struct Tests {
    static func main() async {
        let amounts = [15_000, 4_000, 1_000]
        precondition(CoinPurchaseCatalog.productIDs == amounts.map { "it.coin\($0)" })
        var balance = 37
        for (n, amount) in amounts.enumerated() {
            let id = "it.coin\(amount)"
            let info = CoinPackageInfo(coins: CoinPurchaseCatalog.coinAmount(for: id)!, price: "¥")
            precondition(info.coinAmount == amount.formatted())
            let payment = StoreKit.Transaction(id: UInt64(n + 1), productID: id)
            balance += amount
            for _ in 0..<2 {
                let delivered = await fulfillCoinPurchase(payment)
                precondition(delivered && AuthManager.shared.money == balance)
                precondition(Database.shared.user["userMoney"] as? Int == balance)
            }
        }
        for payment in [
            StoreKit.Transaction(id: 10, productID: "it.coin999"),
            StoreKit.Transaction(id: 11, productID: "it.coin1000", productType: .autoRenewable),
            StoreKit.Transaction(id: 12, productID: "it.coin4000", revocationDate: Date())
        ] {
            let delivered = await fulfillCoinPurchase(payment)
            precondition(!delivered && Database.shared.user["userMoney"] as? Int == balance)
        }
        print("Coin catalog, verified credits, duplicate delivery and zero-coin ad gates passed")
    }
}
'''
with tempfile.TemporaryDirectory(prefix="it-coin-purchase-") as directory:
    source, binary = Path(directory) / "Tests.swift", Path(directory) / "Tests"
    source.write_text(swift)
    subprocess.run(["swiftc", "-swift-version", "5", "-parse-as-library", str(source), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
