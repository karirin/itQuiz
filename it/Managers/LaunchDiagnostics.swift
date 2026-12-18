import Foundation
import FirebaseCrashlytics

/// Keep the startup context separate from the current screen. Authentication
/// and profile callbacks can arrive after the home screen has appeared.
@MainActor
enum LaunchDiagnostics {
    enum Stage: Int {
        case configured, loading, home, welcome, quiz, answered
    }

    enum Failure: Int {
        case restore = 1, authentication, startupTimeout, profile, homeTimeout
    }

    private static var highestStage: Stage?
    private static var reported = Set<Failure>()

    static func start(firstLaunch: Bool) {
        guard Crashlytics.crashlytics().isCrashlyticsCollectionEnabled() else { return }
        Crashlytics.crashlytics().setCustomValue(firstLaunch, forKey: "first_launch")
        setStage(.configured)
    }

    static func advance(_ stage: Stage) {
        guard let previous = highestStage, stage.rawValue > previous.rawValue else { return }
        setStage(stage)
    }

    private static func setStage(_ stage: Stage) {
        highestStage = stage
        let name = String(describing: stage)
        let reporter = Crashlytics.crashlytics()
        reporter.setCustomValue(name, forKey: "launch_stage")
        reporter.log("launch: \(name)")
    }

    static func failed(_ failure: Failure, error: Error? = nil) {
        guard highestStage != nil, reported.insert(failure).inserted else { return }
        // Underlying errors may include account identifiers, URLs or local paths.
        var details: [String: Any] = ["operation": String(describing: failure)]
        if let error { details["underlying_code"] = (error as NSError).code }
        let report = NSError(domain: "ITQuest.Startup", code: failure.rawValue, userInfo: details)
        Crashlytics.crashlytics().record(error: report)
    }
}
