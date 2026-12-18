// The runner inserts the production coordinator unchanged except for its initializer visibility.
import Foundation

@propertyWrapper struct Published<Value> { var wrappedValue: Value }
protocol ObservableObject {}
enum IsolatedReviewCapture { static var isEnabled = false }
final class InitialLearningTour {
    static let shared = InitialLearningTour()
    var needsPresentation = false
}
final class UIApplication {
    enum State { case active, background }
    static let shared = UIApplication()
    var applicationState = State.active
}
enum ATTrackingManager {
    enum AuthorizationStatus: Int { case notDetermined, restricted, denied, authorized }
    static var trackingAuthorizationStatus = AuthorizationStatus.denied
    static var requests = 0
    static func requestTrackingAuthorization(completionHandler: @escaping (AuthorizationStatus) -> Void) {
        requests += 1
        completionHandler(trackingAuthorizationStatus)
    }
}
enum FBAdSettings {
    static func setAdvertiserTrackingEnabled(_ enabled: Bool) {}
}
final class RequestParameters {}
final class ConsentInformation {
    enum PrivacyRequirement { case notRequired, required }
    static let shared = ConsentInformation()
    var canRequestAds = false
    var privacyOptionsRequirementStatus = PrivacyRequirement.notRequired
    var requests = 0
    var updateCompletion: ((Error?) -> Void)?
    func requestConsentInfoUpdate(with parameters: RequestParameters,
                                 completionHandler: @escaping (Error?) -> Void) {
        requests += 1
        updateCompletion = completionHandler
    }
}
enum ConsentForm {
    static var formCompletion: ((Error?) -> Void)?
    static var optionsCompletion: ((Error?) -> Void)?
    static func loadAndPresentIfRequired(from: Any?, completionHandler: @escaping (Error?) -> Void) {
        formCompletion = completionHandler
    }
    static func presentPrivacyOptionsForm(from: Any?, completionHandler: @escaping (Error?) -> Void) {
        optionsCompletion = completionHandler
    }
}
final class MobileAds {
    static let shared = MobileAds()
    var starts = 0
    var startCompletion: ((Int) -> Void)?
    func start(completionHandler: @escaping (Int) -> Void) {
        starts += 1
        startCompletion = completionHandler
    }
}

// INSERT_PRODUCTION_COORDINATOR

@main struct AdvertisingPrivacyTests {
    @MainActor static func drain() async {
        for _ in 0..<12 { await Task.yield() }
    }

    @MainActor static func reset() -> AdvertisingPrivacyCoordinator {
        UserDefaults.standard.set(true, forKey: "hasSeenTutorial")
        UserDefaults.standard.set(false, forKey: "onboarding.needsNameRegistration")
        UIApplication.shared.applicationState = .active
        IsolatedReviewCapture.isEnabled = false
        ConsentInformation.shared.canRequestAds = false
        ConsentInformation.shared.requests = 0
        ConsentInformation.shared.privacyOptionsRequirementStatus = .notRequired
        ConsentInformation.shared.updateCompletion = nil
        ConsentForm.formCompletion = nil
        ConsentForm.optionsCompletion = nil
        ATTrackingManager.trackingAuthorizationStatus = .denied
        ATTrackingManager.requests = 0
        MobileAds.shared.starts = 0
        MobileAds.shared.startCompletion = nil
        return AdvertisingPrivacyCoordinator()
    }

    @MainActor static func main() async {
        // Prevent tests from altering the app's persistent defaults.
        let defaults = UserDefaults.standard
        let keys = ["hasSeenTutorial", "onboarding.needsNameRegistration"]
        let previous = keys.map { defaults.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, previous) {
                if let value { defaults.set(value, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
        }

        var coordinator = reset()
        defaults.set(false, forKey: "hasSeenTutorial")
        coordinator.prepareIfPossible()
        assert(ConsentInformation.shared.requests == 0, "Onboarding must finish before consent")

        coordinator = reset()
        var delivered = 0
        coordinator.performWhenReady { delivered += 1 }
        coordinator.performWhenReady { delivered += 1 }
        assert(ConsentInformation.shared.requests == 1, "Concurrent requests share consent preparation")
        ConsentInformation.shared.updateCompletion?(nil)
        await drain()
        assert(MobileAds.shared.starts == 0 && delivered == 0, "Wait for the consent form")
        ConsentInformation.shared.canRequestAds = true
        ConsentForm.formCompletion?(nil)
        await drain()
        assert(MobileAds.shared.starts == 1 && delivered == 0, "Wait for SDK initialization")
        assert(ATTrackingManager.requests == 0, "ATT denial must not prompt again")
        MobileAds.shared.startCompletion?(0)
        await drain()
        assert(coordinator.isReady && delivered == 2)
        MobileAds.shared.startCompletion?(0)
        await drain()
        assert(delivered == 2, "SDK callbacks must not duplicate reward requests")

        let offline = NSError(domain: "test.offline", code: 1)
        coordinator = reset()
        coordinator.prepareIfPossible()
        ConsentInformation.shared.updateCompletion?(offline)
        await drain()
        assert(!coordinator.isReady && MobileAds.shared.starts == 0, "No ads without valid consent")
        coordinator.prepareIfPossible()
        assert(ConsentInformation.shared.requests == 2, "A later foreground can retry")
        ConsentInformation.shared.canRequestAds = true
        ConsentInformation.shared.updateCompletion?(offline)
        await drain()
        assert(MobileAds.shared.starts == 1, "Valid previous consent permits ads while offline")

        coordinator = reset()
        coordinator.prepareIfPossible()
        ConsentInformation.shared.updateCompletion?(nil)
        await drain()
        ConsentInformation.shared.canRequestAds = true
        UIApplication.shared.applicationState = .background
        ConsentForm.formCompletion?(nil)
        await drain()
        assert(MobileAds.shared.starts == 0, "Do not start ATT or ads after backgrounding")

        coordinator = reset()
        coordinator.prepareIfPossible()
        ConsentInformation.shared.privacyOptionsRequirementStatus = .required
        ConsentInformation.shared.updateCompletion?(nil)
        await drain()
        ConsentInformation.shared.canRequestAds = true
        ConsentForm.formCompletion?(nil)
        await drain()
        MobileAds.shared.startCompletion?(0)
        await drain()
        assert(coordinator.isPrivacyOptionsRequired && coordinator.isReady)
        var optionsReturned = false
        coordinator.presentPrivacyOptions { optionsReturned = $0 != nil }
        assert(!coordinator.isReady && coordinator.isPresentingPrivacyOptions)
        var pendingReturned = false
        coordinator.performWhenReady { pendingReturned = true }
        ConsentForm.optionsCompletion?(offline)
        await drain()
        assert(optionsReturned && pendingReturned && coordinator.isReady,
               "Failed options presentation must restore readiness and report the error")

        coordinator = reset()
        IsolatedReviewCapture.isEnabled = true
        coordinator.performWhenReady { assertionFailure("Capture mode must not load ads") }
        assert(ConsentInformation.shared.requests == 0)
        print("Advertising privacy: 7 scenarios passed")
    }
}
