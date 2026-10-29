"""Exercise production AppState with deterministic StoreKit results in Debug and Release."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "Subscription/SubscriptionView.swift").read_text()


def declaration(text, marker):
    start = text.index(marker)
    opening = text.index("{", start)
    end, depth = opening + 1, 1
    while depth:
        depth += (text[end] == "{") - (text[end] == "}")
        end += 1
    return text[start:end]


app_state = declaration(source, "@MainActor\nfinal class AppState:")
app_state = app_state.replace(
    declaration(app_state, "func isSubscribed() async throws"),
    "func isSubscribed() async throws -> Bool { try Fixture.entitlement() }",
).replace("transaction: StoreKit.Transaction", "transaction: TestTransaction")

support = '''
import SwiftUI
import StoreKit
@MainActor enum Fixture {
    static var subscribed = false
    static var fails = false
    static func entitlement() throws -> Bool {
        if fails { throw NSError(domain: "test", code: 1) }
        return subscribed
    }
}
struct TestTransaction {
    var productType: Product.ProductType = .autoRenewable
    var revocationDate: Date? = nil
    var expirationDate: Date? = .distantFuture
}
func observeTransactionUpdates() -> Task<Void, Never> { Task {} }
'''
checks = '''
@main struct Tests {
    @MainActor static func main() async {
        let suite = "PremiumDeveloperModeTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "debug.premiumPlanOverride"
#if !DEBUG
        defaults.set(true, forKey: key)
#endif
        let state = AppState(defaults: defaults)
        precondition(!state.hasResolvedSubscriptionState && !state.shouldShowAds)
        await state.refreshSubscriptionState()
        precondition(!state.isSubscribed && state.shouldShowAds)
#if DEBUG
        state.setDebugSubscriptionOverride(true)
        precondition(state.isSubscribed && !state.isBannerVisible && !state.shouldShowAds)
        await state.refreshSubscriptionState()
        precondition(state.isSubscribed, "Entitlement refresh must preserve premium override")
        let relaunchedPremium = AppState(defaults: defaults)
        precondition(relaunchedPremium.isSubscribed && relaunchedPremium.hasResolvedSubscriptionState)
        Fixture.subscribed = true
        state.setDebugSubscriptionOverride(false)
        await state.refreshSubscriptionState()
        precondition(!state.isSubscribed && state.shouldShowAds, "Free override applies even to subscribers")
        state.updateSubscriptionState(transaction: TestTransaction())
        precondition(!state.isSubscribed, "Transaction updates must preserve free override")
        let relaunchedFree = AppState(defaults: defaults)
        precondition(!relaunchedFree.isSubscribed && relaunchedFree.shouldShowAds)
        Fixture.fails = true
        await state.refreshSubscriptionState()
        precondition(!state.isSubscribed && state.shouldShowAds)
        Fixture.fails = false
        state.setDebugSubscriptionOverride(nil)
        precondition(state.isSubscribed && !state.shouldShowAds, "Reset restores latest real purchase")
        precondition(defaults.object(forKey: key) == nil)
        let relaunchedReal = AppState(defaults: defaults)
        precondition(!relaunchedReal.hasResolvedSubscriptionState && !relaunchedReal.shouldShowAds)
        await relaunchedReal.refreshSubscriptionState()
        precondition(relaunchedReal.isSubscribed)
#else
        precondition(!state.isSubscribed, "Release must ignore stored developer override")
#endif
        Fixture.subscribed = true
        await state.refreshSubscriptionState()
        precondition(state.isSubscribed && !state.shouldShowAds)
        Fixture.fails = true
        await state.refreshSubscriptionState()
        precondition(state.isSubscribed, "Failed verification retains last known purchase")
        Fixture.fails = false
        state.updateSubscriptionState(transaction: TestTransaction(revocationDate: Date()))
        precondition(!state.isSubscribed && state.shouldShowAds)
        state.updateSubscriptionState(transaction: TestTransaction())
        precondition(state.isSubscribed && !state.shouldShowAds)
        state.updateSubscriptionState(transaction: TestTransaction(expirationDate: .distantPast))
        precondition(!state.isSubscribed && state.shouldShowAds)
        print("Premium developer mode checks passed")
    }
}
'''

with tempfile.TemporaryDirectory() as directory:
    path = Path(directory)
    swift = path / "Tests.swift"
    swift.write_text(support + app_state + checks)
    for configuration in ["Debug", "Release"]:
        binary = path / configuration
        flags = ["-D", "DEBUG"] if configuration == "Debug" else []
        subprocess.run(["xcrun", "swiftc", "-swift-version", "5", "-parse-as-library", *flags,
                        str(swift), "-o", str(binary)], check=True)
        subprocess.run([str(binary)], check=True)
        print(f"{configuration}: passed")
    ui = declaration((ROOT / "Settings/SettingView.swift").read_text(), "private struct DebugPremiumPlanSettings:")
    analytics_stub = '''
enum SubscriptionLifecycleAnalytics {
    static func record(transaction: StoreKit.Transaction, source: String) {}
}
'''
    swift.write_text(support + analytics_stub + declaration(source, "@MainActor\nfinal class AppState:")
                     + "\n#if DEBUG\n" + ui + "\n#endif\n")
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], text=True).strip()
    for configuration in ["Debug", "Release"]:
        flags = ["-D", "DEBUG"] if configuration == "Debug" else []
        subprocess.run(["xcrun", "swiftc", "-swift-version", "5", "-typecheck", *flags,
                        "-target", "arm64-apple-ios16.0", "-sdk", sdk, str(swift)], check=True)
        print(f"{configuration} iOS settings: typecheck passed")
