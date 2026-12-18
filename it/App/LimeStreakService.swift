import ActivityKit
import CryptoKit
import FirebaseAuth
import FirebaseCore
import FirebaseDatabase
import FirebaseMessaging
import SwiftUI
import WidgetKit

extension Notification.Name {
    static let openLimeStreak = Notification.Name("itquest.openLimeStreak")
}

@MainActor
final class LimeStreakService: ObservableObject {
    static let shared = LimeStreakService()

    @Published private(set) var snapshot = LimeStreakStorage.load()
    @Published private(set) var isEnabled: Bool = {
        guard #available(iOS 16.1, *), let defaults = LimeStreakStorage.defaults else { return false }
        return defaults.object(forKey: LimeStreakStorage.enabledKey) as? Bool ?? true
    }()
    @Published private(set) var lastError: String?
    @Published private(set) var isSaving = false

    private var ownerID: String?
    private var lastCount = 0
    private var lastClaimAt: Date?
    private var receivedCount = false
    private var receivedDate = false
    private var references: [(DatabaseReference, DatabaseHandle)] = []
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var activationObserver: NSObjectProtocol?
    private var phaseTimer: Timer?
    private var publishTask: Task<Void, Never>?
    private var observationTasks: [String: Task<Void, Never>] = [:]
    private var pushToStartToken: String?
    private var activityToken: String?
    private var sessionIDToken: String?
    private var activityExists = false
    private var started = false
    private var hasIdentifiedSession = false
    private let pendingRegistrationKey = "limeStreak.pendingRegistration"

    private var costume: LimeCostume {
        LimeCostume(rawValue: LimeStreakStorage.defaults?.string(forKey: LimeStreakStorage.costumeKey) ?? "") ?? .wizard
    }

    private var installationID: String {
        let key = "limeStreak.installation.v1"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: key)
        return id
    }

    private init() {
        if IsolatedReviewCapture.isEnabled {
            snapshot = .empty
            isEnabled = false
        }
    }

    func start() {
        guard !started, !IsolatedReviewCapture.isEnabled else { return }
        started = true
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in self?.identify(user?.uid) }
        }
        activationObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                await self.refresh()
            }
        }
        phaseTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard UIApplication.shared.applicationState == .active else { return }
                await self?.synchronizeActivity()
            }
        }
        if isEnabled { UIApplication.shared.registerForRemoteNotifications() }
        if #available(iOS 16.1, *) { observeActivities() }
    }

    private func identify(_ id: String?) {
        guard id != ownerID || !hasIdentifiedSession else { return }
        hasIdentifiedSession = true
        let oldIDToken = sessionIDToken
        let oldOwner = ownerID
        references.forEach { $0.0.removeObserver(withHandle: $0.1) }
        references.removeAll()
        publishTask?.cancel()
        observationTasks.values.forEach { $0.cancel() }
        observationTasks.removeAll()
        ownerID = id
        lastCount = 0; lastClaimAt = nil; receivedCount = false; receivedDate = false
        activityToken = nil; activityExists = false; sessionIDToken = nil
        if id == nil || snapshot.ownerID != id {
            LimeStreakStorage.clear()
            snapshot = .empty
            WidgetCenter.shared.reloadTimelines(ofKind: LimeStreakStorage.widgetKind)
        }
        let oldSessionRevision = nextRegistrationRevision()
        Task {
            await endActivities(except: id.map(accountKey))
            if oldOwner != nil, let oldIDToken {
                try? await post(["installationID": installationID, "enabled": false, "clientRevision": oldSessionRevision], idToken: oldIDToken)
            }
        }
        guard let id else { return }
        let ref = Database.database().reference().child("users").child(id)
        let countRef = ref.child("loginCount")
        let countHandle = countRef.observe(.value, with: { [weak self] value in
            let count = (value.value as? NSNumber)?.intValue ?? 0
            Task { @MainActor in
                guard let self, self.ownerID == id else { return }
                self.lastCount = count; self.receivedCount = true; self.schedulePublish()
            }
        }, withCancel: { [weak self] _ in Task { @MainActor in self?.lastError = "連続記録を確認できませんでした。次回接続時に更新します。" } })
        let dateRef = ref.child("lastLoginDate")
        let dateHandle = dateRef.observe(.value, with: { [weak self] value in
            let epoch = (value.value as? NSNumber)?.doubleValue
            Task { @MainActor in
                guard let self, self.ownerID == id else { return }
                self.lastClaimAt = epoch.map(Date.init(timeIntervalSince1970:))
                self.receivedDate = true; self.schedulePublish()
            }
        }, withCancel: { [weak self] _ in Task { @MainActor in self?.lastError = "連続記録を確認できませんでした。次回接続時に更新します。" } })
        references = [(countRef, countHandle), (dateRef, dateHandle)]
        if #available(iOS 16.1, *) { observeActivities() }
        Task { await refresh() }
    }

    private func schedulePublish() {
        publishTask?.cancel()
        publishTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, let self, self.receivedCount, self.receivedDate else { return }
            self.publish()
            await self.synchronizeActivity()
        }
    }

    private func publish() {
        // Keep a confirmed cached record while a cold-start/offline read is still pending.
        var value = snapshot
        if receivedCount && receivedDate {
            value = LimeStreakSnapshot(ownerID: ownerID, count: min(max(lastCount, 0), 500),
                                       lastClaimAt: lastClaimAt, costume: costume, updatedAt: Date())
        } else {
            value.costume = costume
            value.updatedAt = Date()
        }
        snapshot = value
        LimeStreakStorage.save(value)
        WidgetCenter.shared.reloadTimelines(ofKind: LimeStreakStorage.widgetKind)
    }

    /// Called only after the existing reward transaction commits on the server.
    func recordConfirmedLogin(userID: String, count: Int, date: Date) {
        guard ownerID == userID else { return }
        lastCount = count; lastClaimAt = date; receivedCount = true; receivedDate = true
        publishTask?.cancel()
        publish()
        Task { await synchronizeActivity() }
    }

    func selectCostume(_ value: LimeCostume) {
        if IsolatedReviewCapture.isEnabled {
            snapshot.costume = value
            return
        }
        LimeStreakStorage.defaults?.set(value.rawValue, forKey: LimeStreakStorage.costumeKey)
        publish()
        Task {
            await synchronizeActivity()
            if isEnabled { await register() }
        }
    }

    func setEnabled(_ enabled: Bool) async {
        guard !IsolatedReviewCapture.isEnabled else { return }
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        isEnabled = enabled
        UserDefaults.standard.set(true, forKey: pendingRegistrationKey)
        LimeStreakStorage.defaults?.set(enabled, forKey: LimeStreakStorage.enabledKey)
        if enabled { UIApplication.shared.registerForRemoteNotifications() }
        else { await endActivities() }
        if #available(iOS 16.1, *), enabled { observeActivities() }
        await register()
        if enabled { await synchronizeActivity() }
    }

    func refresh() async {
        guard !IsolatedReviewCapture.isEnabled else { return }
        if receivedCount && receivedDate { publish() }
        if isEnabled || UserDefaults.standard.bool(forKey: pendingRegistrationKey) {
            if #available(iOS 16.1, *), isEnabled { observeActivities() }
            await register()
            if isEnabled { await synchronizeActivity() }
        }
    }

    func showOnLockScreen() async {
        guard !IsolatedReviewCapture.isEnabled else { return }
        if !isEnabled { await setEnabled(true) }
        await synchronizeActivity(forceStart: true)
    }

    @available(iOS 16.1, *)
    private func observeActivities() {
        guard isEnabled else { return }
        if observationTasks["activityUpdates"] == nil {
            observationTasks["activityUpdates"] = Task { [weak self] in
                for await activity in Activity<LimeStreakAttributes>.activityUpdates {
                    guard !Task.isCancelled else { return }
                    self?.observe(activity)
                }
            }
        }
        if #available(iOS 17.2, *), observationTasks["pushToStart"] == nil {
            observationTasks["pushToStart"] = Task { [weak self] in
                for await token in Activity<LimeStreakAttributes>.pushToStartTokenUpdates {
                    guard !Task.isCancelled, let self else { return }
                    self.pushToStartToken = token.map { String(format: "%02x", $0) }.joined()
                    await self.register()
                }
            }
        }
        Activity<LimeStreakAttributes>.activities.forEach(observe)
    }

    @available(iOS 16.1, *)
    private func observe(_ activity: Activity<LimeStreakAttributes>) {
        guard let ownerID else {
            if hasIdentifiedSession { Task { await finish(activity, final: nil, immediately: true) } }
            return
        }
        guard activity.attributes.accountKey == accountKey(ownerID), isEnabled else {
            Task { await finish(activity, final: nil, immediately: true) }
            return
        }
        guard observationTasks[activity.id] == nil else { return }
        activityExists = activity.activityState != .ended && activity.activityState != .dismissed
        if let token = activity.pushToken { activityToken = token.map { String(format: "%02x", $0) }.joined() }
        observationTasks[activity.id] = Task { [weak self] in
            for await token in activity.pushTokenUpdates {
                guard !Task.isCancelled, let self, self.ownerID == ownerID else { return }
                self.activityToken = token.map { String(format: "%02x", $0) }.joined()
                self.activityExists = true
                await self.register()
            }
        }
        observationTasks[activity.id + ".state"] = Task { [weak self] in
            for await phase in activity.activityStateUpdates {
                guard !Task.isCancelled, let self, self.ownerID == ownerID else { return }
                if phase == .dismissed || phase == .ended {
                    self.activityToken = nil; self.activityExists = false
                    if phase == .dismissed {
                        let deadline = self.snapshot.presentation(at: Date()).deadline
                        UserDefaults.standard.set(deadline.timeIntervalSince1970, forKey: "limeStreak.dismissedUntil")
                    }
                    await self.register()
                    return
                }
            }
        }
    }

    private func synchronizeActivity(forceStart: Bool = false) async {
        guard #available(iOS 16.1, *), isEnabled, let ownerID,
              receivedCount && receivedDate else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            lastError = "ライブアクティビティを表示するには、iPhoneの「設定」からITクエストの許可を確認してください。"
            return
        }
        let value = snapshot.presentation(at: Date())
        let content = LimeStreakAttributes.ContentState(value)
        let activities = Activity<LimeStreakAttributes>.activities.filter {
            $0.attributes.accountKey == accountKey(ownerID) && ($0.activityState != .ended && $0.activityState != .dismissed)
        }
        for activity in activities {
            if value.phase == .done || value.phase == .expired || value.phase == .unavailable {
                await finish(activity, final: content, immediately: value.phase != .done)
            } else if #available(iOS 16.2, *) {
                if activity.content.state != content {
                    await activity.update(.init(state: content, staleDate: value.deadline.addingTimeInterval(-900)))
                }
            } else {
                await activity.update(using: content)
            }
        }
        guard activities.isEmpty, UIApplication.shared.applicationState == .active,
              value.phase != .unavailable, value.phase != .expired,
              forceStart || (value.phase != .done && Calendar.current.component(.hour, from: Date()) >= 18),
              forceStart || Date().timeIntervalSince1970 >= UserDefaults.standard.double(forKey: "limeStreak.dismissedUntil") else { return }
        do {
            let attributes = LimeStreakAttributes(accountKey: accountKey(ownerID))
            let activity: Activity<LimeStreakAttributes>
            if #available(iOS 16.2, *) {
                activity = try Activity.request(attributes: attributes,
                    content: .init(state: content, staleDate: value.phase == .done ? nil : value.deadline.addingTimeInterval(-900)), pushType: .token)
            } else {
                activity = try Activity.request(attributes: attributes, contentState: content, pushType: .token)
            }
            observe(activity)
            if value.phase == .done { await finish(activity, final: content, immediately: false) }
            await register()
        } catch {
            lastError = "ロック画面に表示できませんでした。表示中のライブアクティビティを確認して、もう一度お試しください。"
        }
    }

    @available(iOS 16.1, *)
    private func finish(_ activity: Activity<LimeStreakAttributes>, final: LimeStreakAttributes.ContentState?, immediately: Bool) async {
        let policy: ActivityUIDismissalPolicy = immediately ? .immediate : .after(Date().addingTimeInterval(30 * 60))
        if #available(iOS 16.2, *) {
            await activity.end(final.map { ActivityContent(state: $0, staleDate: nil) }, dismissalPolicy: policy)
        } else {
            await activity.end(using: final, dismissalPolicy: policy)
        }
    }

    private func endActivities(except accountKey: String? = nil) async {
        guard #available(iOS 16.1, *) else { return }
        for activity in Activity<LimeStreakAttributes>.activities {
            if activity.attributes.accountKey != accountKey { await finish(activity, final: nil, immediately: true) }
        }
        if accountKey == nil { activityToken = nil; activityExists = false }
    }

    private func accountKey(_ id: String) -> String {
        SHA256.hash(data: Data(id.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    private func register() async {
        guard !IsolatedReviewCapture.isEnabled, let user = Auth.auth().currentUser, ownerID == user.uid else { return }
        do {
            let requestedEnabled = isEnabled
            let revision = nextRegistrationRevision()
            let token = try await user.getIDToken()
            sessionIDToken = token
            var body: [String: Any] = ["installationID": installationID, "enabled": requestedEnabled,
                "clientRevision": revision,
                "costume": costume.rawValue, "timeZone": TimeZone.current.identifier,
                "activityExists": activityExists, "osMajor": ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                "dismissedUntil": UserDefaults.standard.double(forKey: "limeStreak.dismissedUntil")]
            if requestedEnabled {
                body["fcmToken"] = try await Messaging.messaging().token()
                if let pushToStartToken { body["pushToStartToken"] = pushToStartToken }
                if let activityToken { body["activityToken"] = activityToken }
                else if !activityExists { body["activityToken"] = NSNull() }
            }
            guard Auth.auth().currentUser?.uid == user.uid, ownerID == user.uid else { return }
            try await post(body, idToken: token)
            if isEnabled == requestedEnabled {
                UserDefaults.standard.set(false, forKey: pendingRegistrationKey)
                lastError = nil
            }
        } catch {
            lastError = "ロック画面の設定を同期できませんでした。通信できるときにもう一度お試しください。"
        }
    }

    private func post(_ body: [String: Any], idToken: String) async throws {
        guard let project = FirebaseApp.app()?.options.projectID,
              let url = URL(string: "https://us-central1-\(project).cloudfunctions.net/registerLimeStreakActivity") else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": body])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any], json["result"] != nil else {
            throw URLError(.badServerResponse)
        }
    }

    private func nextRegistrationRevision() -> Int64 {
        let key = "limeStreak.registrationRevision"
        let previous = Int64(UserDefaults.standard.double(forKey: key))
        let value = max(previous + 1, Int64(Date().timeIntervalSince1970 * 1000))
        UserDefaults.standard.set(Double(value), forKey: key)
        return value
    }
}
