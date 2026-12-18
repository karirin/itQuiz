// Compiled with the production QuizResultRewardAd by test-quiz-result-reward-preload.py.
import Foundation

@propertyWrapper struct Published<Value> {
    var wrappedValue: Value
}
protocol ObservableObject {}

final class DispatchQueue {
    static let main = DispatchQueue()
    private var pending: [() -> Void] = []
    func async(execute: @escaping () -> Void) { pending.append(execute) }
    func drain() {
        while !pending.isEmpty {
            let callbacks = pending
            pending.removeAll()
            callbacks.forEach { $0() }
        }
    }
}

@MainActor final class AppState {
    static let shared = AppState()
    var shouldShowAds = true
    var isSubscribed = false
}
final class ConnectivityMonitor {
    static let shared = ConnectivityMonitor()
    var isConnected = true
}
final class AdvertisingPrivacyCoordinator {
    static let shared = AdvertisingPrivacyCoordinator()
    var isReady = false
    var pending: [() -> Void] = []
    func performWhenReady(_ action: @escaping () -> Void) { pending.append(action) }
    func finishPreparation() {
        isReady = true
        let callbacks = pending
        pending.removeAll()
        callbacks.forEach { $0() }
    }
}
final class UIViewController {}
enum QuestReplay {
    static var isAdVisible = false
    static func advertising(_ owner: AnyObject, visible: Bool) { isAdVisible = visible }
}
enum AdPresenterResolver {
    static var isAvailable = true
    static func resolve(preferred: UIViewController) -> UIViewController? {
        isAvailable ? preferred : nil
    }
}
final class Request {}
final class ResponseInfo {}
protocol FullScreenPresentingAd: AnyObject {}
protocol FullScreenContentDelegate: AnyObject {
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error)
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd)
}
protocol PreloadDelegate: AnyObject {
    func adAvailable(forPreloadID preloadID: String, responseInfo: ResponseInfo)
    func adsExhausted(forPreloadID preloadID: String)
    func adFailedToPreload(forPreloadID preloadID: String, error: Error)
}
final class PreloadConfigurationV2 {
    let adUnitID: String
    var bufferSize = 0
    init(adUnitID: String, request: Request) { self.adUnitID = adUnitID }
}
final class RewardedAd: NSObject, FullScreenPresentingAd {
    weak var fullScreenContentDelegate: FullScreenContentDelegate?
    var rewardHandler: (() -> Void)?
    func present(from: UIViewController, userDidEarnRewardHandler: @escaping () -> Void) {
        rewardHandler = userDidEarnRewardHandler
    }
    func earnReward() { rewardHandler?() }
    func dismiss() { fullScreenContentDelegate?.adDidDismissFullScreenContent(self) }
    func failToPresent() {
        fullScreenContentDelegate?.ad(self, didFailToPresentFullScreenContentWithError: TestError.failed)
    }
}
enum TestError: Error { case failed }

final class RewardedAdPreloader {
    static let shared = RewardedAdPreloader()
    var starts: [(id: String, config: PreloadConfigurationV2)] = []
    var stops: [String] = []
    var polls = 0
    var allowStart = true
    var ads: [String: RewardedAd] = [:]
    var delegates: [String: PreloadDelegate] = [:]
    var latestID: String { starts.last!.id }
    func preload(for id: String, configuration: PreloadConfigurationV2, delegate: PreloadDelegate) -> Bool {
        starts.append((id, configuration))
        guard allowStart else { return false }
        delegates[id] = delegate
        return true
    }
    func isAdAvailable(with id: String) -> Bool { ads[id] != nil }
    func ad(with id: String) -> RewardedAd? {
        polls += 1
        let ad = ads.removeValue(forKey: id)
        delegates[id]?.adsExhausted(forPreloadID: id)
        return ad
    }
    func stopPreloadingAndRemoveAds(for id: String) {
        stops.append(id)
        ads.removeValue(forKey: id)
        delegates.removeValue(forKey: id)
    }
    func succeed(_ id: String) {
        ads[id] = RewardedAd()
        delegates[id]?.adAvailable(forPreloadID: id, responseInfo: ResponseInfo())
    }
    func fail(_ id: String) {
        delegates[id]?.adFailedToPreload(forPreloadID: id, error: TestError.failed)
    }
}

// INSERT_PRODUCTION_PRELOADER

@MainActor func runTests() {
let manager = QuizResultRewardAd.shared
let sdk = RewardedAdPreloader.shared
let privacy = AdvertisingPrivacyCoordinator.shared
let quizOwner = UUID()
let resultOwner = UUID()
let presenter = UIViewController()

// Multiple views waiting for privacy create one deferred start, and leaving cancels it.
manager.setPreloadingEnabled(true, ownerID: quizOwner)
manager.setPreloadingEnabled(true, ownerID: resultOwner)
assert(privacy.pending.count == 1 && sdk.starts.isEmpty)
manager.setPreloadingEnabled(false, ownerID: quizOwner)
manager.setPreloadingEnabled(false, ownerID: resultOwner)
DispatchQueue.main.drain()
privacy.finishPreparation()
assert(sdk.starts.isEmpty, "privacy completion must not load for an abandoned quiz")

// Subscription state and connectivity are checked again at the loader boundary.
AppState.shared.shouldShowAds = false
manager.setPreloadingEnabled(true, ownerID: quizOwner)
assert(sdk.starts.isEmpty)
AppState.shared.shouldShowAds = true
AppState.shared.isSubscribed = true
manager.preloadIfNeeded()
assert(sdk.starts.isEmpty)
AppState.shared.isSubscribed = false
ConnectivityMonitor.shared.isConnected = false
manager.preloadIfNeeded()
assert(sdk.starts.isEmpty)
ConnectivityMonitor.shared.isConnected = true
manager.preloadIfNeeded()
assert(sdk.starts.count == 1 && sdk.starts[0].config.bufferSize == 1)
#if DEBUG
assert(sdk.starts[0].config.adUnitID == "ca-app-pub-3940256099942544/1712485313")
#else
assert(sdk.starts[0].config.adUnitID == "ca-app-pub-4898800212808837/5475518069")
#endif
let firstID = sdk.latestID
manager.setPreloadingEnabled(true, ownerID: quizOwner)
manager.setPreloadingEnabled(true, ownerID: resultOwner)
assert(sdk.starts.count == 1 && sdk.polls == 0, "keep the single ad in the SDK until display")
sdk.succeed(firstID)
DispatchQueue.main.drain()
assert(manager.isLoaded && !manager.isLoading)

// Quiz -> result and repeated onAppear calls preserve the ready ad.
manager.setPreloadingEnabled(false, ownerID: quizOwner)
manager.setPreloadingEnabled(true, ownerID: resultOwner)
DispatchQueue.main.drain()
assert(sdk.starts.count == 1 && sdk.stops.isEmpty && manager.isLoaded)
AdPresenterResolver.isAvailable = false
assert(!manager.present(from: presenter, onReward: {}))
assert(sdk.polls == 0 && manager.isLoaded, "missing presenter must not consume an ad")
AdPresenterResolver.isAvailable = true
var rewardCount = 0
var firstAd: RewardedAd? = sdk.ads[firstID]
weak var retainedAd = firstAd
assert(manager.present(from: presenter, onReward: { rewardCount += 1 }))
assert(QuestReplay.isAdVisible)
assert(!manager.present(from: presenter, onReward: { rewardCount += 100 }))
assert(sdk.polls == 1 && manager.isPresenting)
firstAd?.earnReward()
firstAd?.earnReward()
assert(rewardCount == 1, "duplicate SDK reward callbacks must grant coins once")
manager.setPreloadingEnabled(false, ownerID: resultOwner)
DispatchQueue.main.drain()
firstAd = nil
assert(retainedAd != nil && sdk.stops == [firstID], "stop refill but retain the presenting ad")
let oldRewardHandler = retainedAd?.rewardHandler
retainedAd?.dismiss()
assert(!QuestReplay.isAdVisible)
assert(!manager.isPresenting && !manager.isLoaded && retainedAd == nil)

// Failure callbacks do not start another loader; SDK recovery updates the UI.
manager.setPreloadingEnabled(true, ownerID: quizOwner)
let secondID = sdk.latestID
sdk.fail(secondID)
DispatchQueue.main.drain()
assert(manager.loadFailed && !manager.isLoaded && sdk.starts.count == 2)
sdk.succeed(secondID)
DispatchQueue.main.drain()
assert(manager.isLoaded && !manager.loadFailed && sdk.starts.count == 2)
var secondRewardCount = 0
let secondAd = sdk.ads[secondID]!
assert(manager.present(from: presenter, onReward: { secondRewardCount += 1 }))
oldRewardHandler?()
assert(rewardCount == 1 && secondRewardCount == 0, "ignore callbacks from a previous presentation")
secondAd.failToPresent()
assert(!QuestReplay.isAdVisible)
secondAd.earnReward()
assert(secondRewardCount == 0 && !manager.isPresenting)

// Explicit retry creates a fresh generation and ignores stale notifications.
manager.retryPreloading()
let thirdID = sdk.latestID
assert(thirdID != secondID && sdk.starts.count == 3)
manager.adAvailable(forPreloadID: secondID, responseInfo: ResponseInfo())
manager.adFailedToPreload(forPreloadID: secondID, error: TestError.failed)
DispatchQueue.main.drain()
assert(!manager.isLoaded && !manager.loadFailed && manager.isLoading)
sdk.succeed(thirdID)
DispatchQueue.main.drain()
assert(manager.isLoaded)

// Early dismissal permits another attempt with SDK-refilled stock, without a manual load.
let thirdAd = sdk.ads[thirdID]!
assert(manager.present(from: presenter, onReward: { rewardCount += 1 }))
thirdAd.dismiss()
DispatchQueue.main.drain()
assert(!manager.isPresenting && manager.isLoading)
sdk.succeed(thirdID)
DispatchQueue.main.drain()
assert(manager.isLoaded && sdk.starts.count == 3)

// Premium purchase before the view has updated still prevents presentation.
AppState.shared.isSubscribed = true
assert(!manager.present(from: presenter, onReward: { rewardCount += 100 }))
assert(!manager.isLoaded && sdk.stops.last == thirdID)
AppState.shared.isSubscribed = false
manager.setPreloadingEnabled(false, ownerID: quizOwner)
DispatchQueue.main.drain()

// A start failure is surfaced and can be retried; leaving removes all stock.
sdk.allowStart = false
manager.setPreloadingEnabled(true, ownerID: resultOwner)
assert(manager.loadFailed && !manager.isLoading)
sdk.allowStart = true
manager.retryPreloading()
assert(manager.isLoading && !manager.loadFailed)
let finalID = sdk.latestID
manager.setPreloadingEnabled(false, ownerID: resultOwner)
DispatchQueue.main.drain()
manager.adAvailable(forPreloadID: finalID, responseInfo: ResponseInfo())
DispatchQueue.main.drain()
assert(!manager.isLoaded && !manager.isLoading && sdk.ads.isEmpty)
print("Result reward preload: single buffer, handoff, privacy, eligibility, retries, cleanup and reward isolation passed")
}

MainActor.assumeIsolated { runTests() }
