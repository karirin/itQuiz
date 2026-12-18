import Foundation

/// 初回案内と練習をひとつの状態で管理し、ホームの案内との重複を防ぐ。
struct InitialLearningFlow {
    enum Phase: Equatable {
        case welcome
        case practice, guidedLesson
        case nameRegistration
        case spotlight
        case reminder
        case home
        case departure
    }

    private(set) var phase: Phase
    private var phaseAfterNameRegistration: Phase = .home
    private var phaseAfterDeparture: Phase = .home

    init(hasSeenWelcome: Bool, hasPendingNameRegistration: Bool = false, isFirstLaunchSession: Bool = true) {
        phase = isFirstLaunchSession
            ? (hasSeenWelcome ? (hasPendingNameRegistration ? .nameRegistration : .home) : .welcome)
            : .home
    }

    var allowsHomePrompts: Bool { phase == .home }

    mutating func skipWelcome(canOfferNameRegistration: Bool = false) {
        guard phase == .welcome else { return }
        phase = canOfferNameRegistration ? .nameRegistration : .home
    }

    mutating func startGuidedLesson() {
        guard phase == .welcome else { return }
        phase = .guidedLesson
    }

    mutating func endGuidedLesson(completed: Bool) {
        guard phase == .guidedLesson else { return }
        phase = completed ? .reminder : .home
    }

    mutating func startPractice() {
        guard phase == .welcome || phase == .home else { return }
        phase = .practice
    }

    mutating func finishPractice(completed: Bool, canOfferReminder: Bool, canOfferSpotlight: Bool = false, canOfferNameRegistration: Bool = false, showsDeparture: Bool = false) {
        guard phase == .practice else { return }
        let destination: Phase = completed && canOfferSpotlight ? .spotlight : (completed && canOfferReminder ? .reminder : .home)
        let nextPhase: Phase
        if completed && showsDeparture {
            phaseAfterDeparture = destination
            nextPhase = .departure
        } else { nextPhase = destination }
        if canOfferNameRegistration {
            phaseAfterNameRegistration = nextPhase
            phase = .nameRegistration
        } else {
            phase = nextPhase
        }
    }

    mutating func finishNameRegistration() {
        guard phase == .nameRegistration else { return }
        phase = phaseAfterNameRegistration
    }

    mutating func finishDeparture() {
        guard phase == .departure else { return }
        phase = phaseAfterDeparture
    }

    mutating func resumeSpotlight() {
        guard phase == .home else { return }
        phase = .spotlight
    }

    mutating func finishSpotlight(canOfferReminder: Bool) {
        guard phase == .spotlight else { return }
        phase = canOfferReminder ? .reminder : .home
    }

    mutating func finishReminder(offerName: Bool = false) {
        guard phase == .reminder else { return }
        phase = offerName ? .nameRegistration : .home
    }
}

/// 操作が実行されたときだけ進める。別画面からの遅いコールバックでは案内を飛ばさない。
struct InitialLearningTourProgress {
    enum Step: Int, CaseIterable {
        case home, qualification, category, questionIntroduction, question, explanation, completion
    }

    private(set) var step: Step?

    mutating func start() {
        guard step == nil else { return }
        step = .home
    }

    mutating func advance(from expected: Step) {
        guard step == expected else { return }
        step = Step(rawValue: expected.rawValue + 1) ?? expected
    }

    mutating func revisit(_ selection: Step) {
        guard let step, selection.rawValue <= Step.category.rawValue,
              selection.rawValue <= step.rawValue else { return }
        self.step = selection
    }

    mutating func finish() { step = nil }
}

/// 初回完了時の実際の誤答から、翌日の学習内容を案内する。
struct InitialLearningPlan: Codable, Equatable {
    let completedAt: Date
    let incorrectCount: Int
    var incorrectTopics: [String]? = nil
    var isOpeningLesson: Bool? = nil

    var nextLearningTitle: String {
        incorrectCount > 0 ? "今日の問題を、もう一度" : "ITパスポートの新しい3問"
    }

    var nextLearningTask: String {
        if isOpeningLesson == true { return "レッスン2　コンピュータの基本機能" }
        return incorrectCount > 0 ? "間違えた\(incorrectCount)問を復習" : nextLearningTitle
    }

    var nextLearningMessage: String {
        incorrectCount > 0
            ? "間違えた\(incorrectCount)問を保存しました。明日は復習から始めましょう。"
            : "今日は3問をやりきりました。明日は新しい問題で、知識を少しずつ増やしましょう。"
    }

    func reminderDate(hour: Int, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: completedAt),
              let date = calendar.date(bySettingHour: min(max(hour, 6), 23), minute: 0, second: 0, of: nextDay),
              date > now else { return nil }
        return date
    }
}

/// 初回3問を初めて解くインストールが対象。分母に入るのは結果画面が実際に表示された時点。
enum InitialResultVariant: String {
    case control, plan

    var exposureEvent: String { "day2_v1_\(rawValue)_view" }
    var completionEvent: String { "day2_v1_\(rawValue)_complete" }
}

@MainActor
struct InitialResultExperiment {
    private let defaults: UserDefaults
    private let variantKey = "initialResult.v1.variant"
    private let exposureKey = "initialResult.v1.firstExposure"
    private let completionKey = "initialResult.v1.nextDayCompleted"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var variant: InitialResultVariant? {
        defaults.string(forKey: variantKey).flatMap(InitialResultVariant.init(rawValue:))
    }

    func prepare(hasCompletedDiagnostic: Bool) {
        guard !hasCompletedDiagnostic, variant == nil else { return }
        let assignment: InitialResultVariant = Bool.random() ? .control : .plan
        defaults.set(assignment.rawValue, forKey: variantKey)
    }

    func recordExposure(at date: Date = Date()) -> String? {
        guard let variant, defaults.object(forKey: exposureKey) == nil else { return nil }
        defaults.set(date, forKey: exposureKey)
        return variant.exposureEvent
    }

    func recordLearningCompletion(at date: Date = Date()) -> String? {
        guard let variant, let exposure = defaults.object(forKey: exposureKey) as? Date,
              !defaults.bool(forKey: completionKey) else { return nil }
        // 本番GA4プロパティと同じ日本時間の翌暦日。端末の時差や24時間以内で判定しない。
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: exposure),
              calendar.isDate(date, inSameDayAs: tomorrow) else { return nil }
        defaults.set(true, forKey: completionKey)
        return variant.completionEvent
    }
}

enum InitialLearningPlanStore {
    static let localGuestID = "__local_guest__"
    private static func key(_ userID: String) -> String { "initialLearning.plan.v1.\(userID)" }

    static func load(userID: String, defaults: UserDefaults = .standard) -> InitialLearningPlan? {
        guard !userID.isEmpty, let data = defaults.data(forKey: key(userID)) else { return nil }
        return try? JSONDecoder().decode(InitialLearningPlan.self, from: data)
    }

    static func clearGuestPlan(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(localGuestID))
    }

    @discardableResult
    static func recordCompletion(userID: String, incorrectCount: Int, incorrectTopics: [String]? = nil, now: Date = Date(), defaults: UserDefaults = .standard) -> InitialLearningPlan? {
        guard !userID.isEmpty else { return nil }
        if let existing = load(userID: userID, defaults: defaults) { return existing }
        let plan = InitialLearningPlan(completedAt: now, incorrectCount: min(max(incorrectCount, 0), 3), incorrectTopics: incorrectTopics)
        guard let data = try? JSONEncoder().encode(plan) else { return nil }
        defaults.set(data, forKey: key(userID))
        return plan
    }
}

/// 保存の確認待ちと画面の待機を分け、閉じた画面への遅い応答を無視する。
struct NameRegistrationSaveState {
    static func canRegister(over savedName: Any?) -> Bool {
        if savedName == nil || savedName is NSNull { return true }
        guard let name = savedName as? String else { return false }
        return name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    enum Status: Equatable {
        case idle, saving, awaitingConfirmation, succeeded, failed
    }

    static let confirmationTimeoutNanoseconds: UInt64 = 8_000_000_000

    private(set) var status: Status = .idle
    private(set) var requestID: UUID?
    private(set) var submittedName: String?

    var isSaving: Bool { status == .saving }
    var isAwaitingCompletion: Bool { status == .saving || status == .awaitingConfirmation }

    mutating func begin(name: String) -> UUID? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !isAwaitingCompletion, status != .succeeded else { return nil }
        let id = UUID()
        requestID = id
        submittedName = name
        status = .saving
        return id
    }

    mutating func timeOut(requestID: UUID) {
        guard self.requestID == requestID, isSaving else { return }
        // Firebase の書き込みは継続中。重複送信せず、画面を閉じて学習を続けられる。
        status = .awaitingConfirmation
    }

    @discardableResult
    mutating func finish(requestID: UUID, success: Bool) -> Bool {
        guard self.requestID == requestID, isAwaitingCompletion else { return false }
        self.requestID = nil
        status = success ? .succeeded : .failed
        return true
    }

    mutating func invalidate() {
        self = Self()
    }
}

/// 初回セッションを起動記録の更新前に確定する。学習・アカウントの完了状態とは分ける。
enum InitialTutorialLaunchGate {
#if DEBUG
    static let previewLesson = ProcessInfo.processInfo.arguments.contains("-PreviewOpeningLesson")
#else
    static let previewLesson = false
#endif
    static let launchKey = "onboarding.initialLaunchSession.v2"
    static let legacyLaunchKeys: [String] = ["hasLaunchedBefore", "hasCompletedFirstLaunch", "hasSeenTutorial", "questParity.hasCompletedLaunch", "didConsumeInitialTutorialLaunchSession", "hasOptedOutOfIntroTutorial", "growth.analytics.initialDiagnosticCompleted", "onboarding.hasCompletedLearningTour"]
    static let legacyRecordKeys: [String] = []
    static let isFirstLaunchSession = beginLaunch()

    @discardableResult
    static func beginLaunch(defaults: UserDefaults = .standard) -> Bool {
        let returning = defaults.bool(forKey: launchKey)
            || legacyLaunchKeys.contains { defaults.bool(forKey: $0) }
            || legacyRecordKeys.contains { defaults.object(forKey: $0) != nil }
        defaults.set(true, forKey: launchKey)
        if returning {
            defaults.set(true, forKey: "hasSeenTutorial")
            defaults.set(false, forKey: "onboarding.needsNameRegistration")
        }
        // 途中終了後も自動では再表示しない。学習記録や手動の開始導線は残す。
        return !returning
    }
}
