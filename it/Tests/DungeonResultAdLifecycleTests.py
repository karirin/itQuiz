"""Exercise the production dungeon result ad callback with delayed loading."""
from pathlib import Path
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = Path(os.environ.get("ITQUIZ_RESULT_SOURCE", ROOT / "Quiz/StoryQuizResultView.swift")).read_text()


def declaration(marker):
    start = source.index(marker)
    opening = source.index("{", start)
    depth, end = 1, opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end].replace("private ", "", 1) + "\n"


if "private var canPresentResultInterstitial:" in source:
    appearance = declaration(".onAppear {")
    assert appearance.index("isResultVisible = true") < appearance.index("prepareInterstitialOpportunity()")
    disappearance = declaration(".onDisappear {")
    assert "isResultVisible = false" in disappearance
    assert "isPresenting = false" not in disappearance


swift = r'''
import Foundation
@propertyWrapper final class Box<T> { var wrappedValue: T; init(wrappedValue: T) { self.wrappedValue = wrappedValue } }
struct DispatchQueue {
    static let main = DispatchQueue()
    static var pending: [() -> Void] = []
    func async(execute: @escaping () -> Void) { Self.pending.append(execute) }
    static func flush() {
        while !pending.isEmpty { let work = pending; pending = []; work.forEach { $0() } }
    }
}
struct Decision { let shouldShow: Bool }
final class InterstitialOpportunityCoordinator {
    static let shared = InterstitialOpportunityCoordinator()
    var completed = 0
    var records = 0
    func recordLearningSetCompleted() { completed += 1 }
    func decision(subscriptionStateResolved: Bool, isSubscribed: Bool,
                  isConnected: Bool, isAdReady: Bool, exclusionReason: String?) -> Decision {
        Decision(shouldShow: subscriptionStateResolved && !isSubscribed && isConnected && isAdReady && exclusionReason == nil)
    }
    func recordOpportunity(_ decision: Decision, surface: String, action: String, didShow: Bool) { records += 1 }
}
final class AppState { var hasResolvedSubscriptionState = true; var isSubscribed = false }
final class Connectivity { var isConnected = true }
final class Auth { var currentUserId: String? = "player" }
final class Presenter { let viewController = 0 }
final class Interstitial {
    var isReady = true
    var loads = 0
    var presentations = 0
    var load: ((Bool) -> Void)?
    var finish: ((Bool) -> Void)?
    func preloadIfNeeded(completion: @escaping (Bool) -> Void) { loads += 1; load = completion }
    func presentInterstitial(from: Int, onFinish: @escaping (Bool) -> Void) -> Bool {
        presentations += 1; finish = onFinish; return true
    }
    func resolve() { let callback = load; load = nil; callback?(true) }
}
struct Result {
    @Box var isResultVisible = true
    @Box var isPresenting = true
    @Box var isHandlingResultExit = false
    @Box var isPresentingMistakeRetry = false
    @Box var battleUserID: String? = "player"
    let authManager = Auth()
    @Box var hasRecordedAdLearningSet = false
    @Box var hasRequestedInterstitial = false
    @Box var showSubFlag = false
    let appState = AppState()
    let connectivity = Connectivity()
    let interstitial = Interstitial()
    let adViewControllerRepresentable = Presenter()
    @Box var toasts = 0
    func showAdFreeMessage() { toasts += 1 }
'''
swift += declaration("private func prepareInterstitialOpportunity()")
if "private var canPresentResultInterstitial:" in source:
    swift += declaration("private var canPresentResultInterstitial:")
swift += r'''
}
var checks = 0
func check(_ value: Bool, _ message: String) { checks += 1; precondition(value, message) }
let normal = Result()
normal.prepareInterstitialOpportunity(); normal.prepareInterstitialOpportunity()
check(normal.interstitial.loads == 1, "reappearance shares a single ad request")
normal.interstitial.resolve(); DispatchQueue.flush()
check(normal.interstitial.presentations == 1, "active result presents its loaded ad")
for _ in 0..<5 {
    normal.isResultVisible = false
    normal.isResultVisible = true
    normal.prepareInterstitialOpportunity()
}
check(normal.interstitial.presentations == 1 && normal.interstitial.loads == 1, "five ad returns never request another ad")
normal.interstitial.finish?(true); DispatchQueue.flush()
check(normal.toasts == 1, "active ad dismissal shows its toast")

let interruptions: [(String, (Result) -> Void)] = [
    ("result disappeared", { $0.isResultVisible = false }),
    ("closed result", { $0.isPresenting = false }),
    ("exited to a new battle", { $0.isHandlingResultExit = true; $0.isPresenting = true }),
    ("account changed", { $0.authManager.currentUserId = "other" }),
    ("signed out", { $0.authManager.currentUserId = nil }),
    ("missing battle account", { $0.battleUserID = nil }),
    ("mistake retry", { $0.isPresentingMistakeRetry = true })
]
for (label, interrupt) in interruptions {
    let result = Result()
    result.prepareInterstitialOpportunity()
    interrupt(result)
    result.interstitial.resolve(); DispatchQueue.flush()
    check(result.interstitial.presentations == 0, "late ad must not present after " + label)
    let enqueued = Result(); enqueued.prepareInterstitialOpportunity()
    enqueued.interstitial.resolve(); interrupt(enqueued); DispatchQueue.flush()
    check(enqueued.interstitial.presentations == 0, "queued main-thread callback must recheck after " + label)
    let initial = Result(); interrupt(initial); initial.prepareInterstitialOpportunity()
    check(initial.interstitial.loads == 0, "inactive result must not load after " + label)
    let dismissed = Result(); dismissed.prepareInterstitialOpportunity()
    dismissed.interstitial.resolve(); DispatchQueue.flush(); interrupt(dismissed)
    dismissed.interstitial.finish?(true); DispatchQueue.flush()
    check(dismissed.toasts == 0, "late dismissal must not update the UI after " + label)
}
for change in [0, 1, 2, 3] {
    let result = Result(); result.prepareInterstitialOpportunity()
    switch change {
    case 0: result.showSubFlag = true
    case 1: result.appState.isSubscribed = true
    case 2: result.connectivity.isConnected = false
    default: result.appState.hasResolvedSubscriptionState = false
    }
    result.interstitial.resolve(); DispatchQueue.flush()
    check(result.interstitial.presentations == 0, "load callback rechecks current eligibility")
}
print("PASS \(checks) dungeon result ad lifecycle checks")
'''

with tempfile.TemporaryDirectory(prefix="dungeon-result-ad-") as directory:
    path = Path(directory)
    (path / "main.swift").write_text(swift)
    subprocess.run(["/Users/apple/.codex/bin/codex-heavy-task", "--", "xcrun", "swiftc",
                    "-swift-version", "5", str(path / "main.swift"), "-o", str(path / "test")], check=True)
    subprocess.run([str(path / "test")], check=True)
