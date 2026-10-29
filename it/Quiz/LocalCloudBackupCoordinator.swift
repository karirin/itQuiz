import Foundation
import Combine
import UIKit
import FirebaseAuth
import FirebaseDatabase

@MainActor
final class LocalCloudBackupCoordinator: ObservableObject {
    static let shared = LocalCloudBackupCoordinator()
    static let path = "localBackupsV1"
    /// Enable only after the owner-only server rules have passed the rollout checks.
    nonisolated static var isEnabled: Bool { Bundle.main.object(forInfoDictionaryKey: "LocalCloudBackupEnabled") as? Bool == true }
    @Published private(set) var messages: [LocalBackupSection: String] = [:]
    @Published private(set) var cloud: [LocalBackupSection: LocalBackupEnvelope] = [:]
    @Published private(set) var isBusy = false
    @Published private(set) var restorePending = false
    @Published private(set) var userID: String?
    private var started = false
    private var connected = false
    private var generation = UUID()
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var connectionHandle: DatabaseHandle?
    private var observations = Set<AnyCancellable>()
    private var worker: Task<Void, Never>?
    private var scheduled: Task<Void, Never>?
    private var blocked = Set<LocalBackupSection>()
    private let disk: LocalBackupDiskStore

    private struct Receipt: Codable { let revision: String; let checksum: String }

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        disk = LocalBackupDiskStore(directory: support.appendingPathComponent("ITQuizCloudRecovery", isDirectory: true))
        disk.validateContent = LocalCloudBackupContent.validate
    }

    /// Before AuthManager, feature stores or views are constructed.
    func prepareColdStart() throws {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        if let restored = try disk.applyPendingRestore(userID: uid) {
            acknowledge(restored)
        }
    }

    func start() {
        guard Self.isEnabled, !started else { return }
        started = true
        configure(Auth.auth().currentUser?.uid)
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in self?.configure(user?.uid) }
        }
        connectionHandle = Database.database().reference(withPath: ".info/connected").observe(.value) { [weak self] snapshot in
            let value = snapshot.value as? Bool == true
            Task { @MainActor in
                guard let self else { return }
                self.connected = value
                if value { self.schedule() }
            }
        }
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .merge(with: NotificationCenter.default.publisher(for: Notification.Name("itquiz.localBackupChanged")))
            .sink { [weak self] _ in Task { @MainActor in self?.schedule() } }.store(in: &observations)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .merge(with: NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification))
            .sink { [weak self] _ in Task { @MainActor in self?.schedule(immediate: true) } }.store(in: &observations)
        // Also catches defaults updates from wrappers that do not post notifications.
        Timer.publish(every: 30, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in
                guard UIApplication.shared.applicationState == .active else { return }
                self?.schedule(immediate: true)
            }.store(in: &observations)
    }

    private func configure(_ uid: String?) {
        guard uid == Auth.auth().currentUser?.uid else { return }
        guard uid != userID else { return }
        generation = UUID()
        worker?.cancel(); worker = nil
        scheduled?.cancel(); scheduled = nil
        userID = uid; cloud = [:]; messages = [:]; blocked = []; isBusy = false
        restorePending = uid.map { disk.hasPendingRestore(userID: $0) } ?? false
        GlossaryBookmarkStore.shared.configure(userID: uid)
        schedule()
    }

    private func active(_ uid: String, _ request: UUID) -> Bool {
        uid == userID && uid == Auth.auth().currentUser?.uid && generation == request && !Task.isCancelled
    }
    private func receiptKey(_ uid: String, _ section: LocalBackupSection) -> String {
        "localBackupReceipt.v1.\(uid).\(section.rawValue)"
    }
    private func receipt(_ uid: String, _ section: LocalBackupSection) -> Receipt? {
        disk.defaults.data(forKey: receiptKey(uid, section)).flatMap { try? JSONDecoder().decode(Receipt.self, from: $0) }
    }
    private func acknowledge(_ envelope: LocalBackupEnvelope) {
        let value = Receipt(revision: envelope.revision, checksum: envelope.checksum)
        if let data = try? JSONEncoder().encode(value) {
            disk.defaults.set(data, forKey: receiptKey(envelope.userID, envelope.section))
        }
    }

    private func schedule(immediate: Bool = false) {
        guard started, connected, let userID, !restorePending,
              !disk.defaults.bool(forKey: "localBackup.disabled.v1.\(userID)") else { return }
        // Coalesce without indefinitely postponing a frequently changing adventure.
        guard scheduled == nil else { return }
        scheduled = Task { [weak self] in
            if !immediate { try? await Task.sleep(nanoseconds: 10_000_000_000) }
            guard !Task.isCancelled, let self else { return }
            self.scheduled = nil
            self.saveChanges()
        }
    }

    func saveChanges() {
        guard connected, let uid = userID, !restorePending, worker == nil, !isBusy,
              !disk.defaults.bool(forKey: "localBackup.disabled.v1.\(uid)") else { return }
        let request = generation
        isBusy = true
        worker = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == request { self.worker = nil; self.isBusy = false }
            }
            for section in LocalBackupSection.allCases where !self.blocked.contains(section) {
                guard self.active(uid, request), self.connected else { return }
                do {
                    guard let local = try self.disk.capture(section: section, userID: uid) else { continue }
                    let receipt = self.receipt(uid, section)
                    if receipt?.checksum == local.digest { continue }
                    // Do not send anything until a durable copy of the original exists.
                    try self.disk.preserve(local, section: section, userID: uid, name: "before-migration")
                    let proposed = try LocalBackupEnvelope(userID: uid, section: section, payload: local)
                    let saved = try await Self.upload(proposed, expected: receipt?.revision)
                    guard self.active(uid, request) else { return }
                    self.acknowledge(saved)
                    self.cloud[section] = saved
                    self.messages[section] = "クラウドに保存済み"
                } catch {
                    guard self.active(uid, request) else { return }
                    self.messages[section] = error.localizedDescription
                    // Only conflicts/invalid content need user action. Network errors retry on the next pass.
                    if let error = error as? LocalBackupError {
                        switch error { case .conflict, .invalid, .tooLarge: self.blocked.insert(section); default: break }
                    }
                }
            }
        }
    }

    private static func reference(_ uid: String, _ section: LocalBackupSection) -> DatabaseReference {
        Database.database().reference().child(path).child(uid).child(section.rawValue)
    }

    private static func upload(_ proposed: LocalBackupEnvelope, expected: String?) async throws -> LocalBackupEnvelope {
        try await withCheckedThrowingContinuation { continuation in
            reference(proposed.userID, proposed.section).runTransactionBlock({ mutable in
                guard Auth.auth().currentUser?.uid == proposed.userID else { return .abort() }
                do {
                    let remote = try LocalBackupEnvelope.decode(mutable.value, userID: proposed.userID, section: proposed.section)
                    // The SDK can initially supply nil even when the server has a value.
                    // A no-op transaction lets the server validate that state before reporting a conflict.
                    if remote == nil && expected != nil { return .success(withValue: mutable) }
                    guard LocalBackupConflictPolicy.mayWrite(remote: remote, proposed: proposed, acknowledgedRevision: expected)
                    else { return .abort() }
                    mutable.value = remote?.checksum == proposed.checksum ? remote!.remoteValue : proposed.remoteValue
                    return .success(withValue: mutable)
                } catch { return .abort() }
            }, andCompletionBlock: { error, committed, snapshot in
                if let error { continuation.resume(throwing: error); return }
                do {
                    guard committed, let saved = try LocalBackupEnvelope.decode(snapshot?.value,
                        userID: proposed.userID, section: proposed.section), saved.checksum == proposed.checksum else {
                        throw LocalBackupError.conflict
                    }
                    continuation.resume(returning: saved)
                } catch { continuation.resume(throwing: error) }
            }, withLocalEvents: false)
        }
    }

    /// Read only on demand; ordinary play downloads no backup on every frame/answer.
    func refresh() async {
        guard Self.isEnabled, let uid = userID, !isBusy else { return }
        let request = generation
        isBusy = true
        defer { if generation == request { isBusy = false } }
        for section in LocalBackupSection.allCases {
            guard active(uid, request) else { return }
            do {
                let snapshot = try await Self.reference(uid, section).getData()
                guard active(uid, request) else { return }
                let value = try LocalBackupEnvelope.decode(snapshot.value, userID: uid, section: section)
                if let value { try disk.validateContent(value.payload, section) }
                cloud[section] = value
                messages[section] = value == nil ? "クラウド保存はまだありません" : "クラウドの保存を確認しました"
            } catch {
                guard active(uid, request) else { return }
                cloud[section] = nil
                messages[section] = "確認できませんでした。\(error.localizedDescription)"
            }
        }
    }

    func stageRestore(_ envelope: LocalBackupEnvelope) throws {
        guard let uid = userID, uid == Auth.auth().currentUser?.uid, uid == envelope.userID,
              !isBusy else { throw LocalBackupError.accountChanged }
        // Execution queues belong to the original installation; do not replay them on another device.
        guard LearningStatsOutbox.pending(userID: uid).isEmpty,
              ProgressionRewardOutbox.pending(userID: uid).isEmpty else { throw LocalBackupError.pendingWork }
        try disk.stageRestore(envelope, userID: uid)
        restorePending = true
        scheduled?.cancel(); scheduled = nil
    }

    func saveLocalReplacing(_ reviewed: LocalBackupEnvelope) async throws {
        guard let uid = userID, uid == Auth.auth().currentUser?.uid, uid == reviewed.userID,
              !isBusy, !restorePending else { throw LocalBackupError.accountChanged }
        let request = generation
        isBusy = true
        defer { if generation == request { isBusy = false } }
        guard let local = try disk.capture(section: reviewed.section, userID: uid) else { throw LocalBackupError.invalid }
        // Preserve the reviewed remote copy as well as the original local copy.
        try disk.preserve(reviewed.payload, section: reviewed.section, userID: uid, name: "cloud-before-replace-\(UUID().uuidString)")
        let proposed = try LocalBackupEnvelope(userID: uid, section: reviewed.section, payload: local)
        let saved = try await Self.upload(proposed, expected: reviewed.revision)
        guard active(uid, request) else { throw LocalBackupError.accountChanged }
        acknowledge(saved)
        cloud[reviewed.section] = saved
        messages[reviewed.section] = "クラウドに保存済み"
        blocked.remove(reviewed.section)
    }

    func cancelPendingRestore() throws {
        guard let uid = Auth.auth().currentUser?.uid else { throw LocalBackupError.accountChanged }
        try disk.cancelPendingRestore(userID: uid)
        restorePending = false
        schedule()
    }

    func assignLegacyGlossary(expectedUserID: String) throws {
        guard let uid = userID, uid == expectedUserID, uid == Auth.auth().currentUser?.uid else { throw LocalBackupError.accountChanged }
        GlossaryBookmarkStore.shared.assignLegacyBookmarks(userID: uid)
        schedule()
    }

    func pauseForAccountDeletion(userID: String) {
        disk.defaults.set(true, forKey: "localBackup.disabled.v1.\(userID)")
        generation = UUID()
        worker?.cancel(); worker = nil
        scheduled?.cancel(); scheduled = nil
        isBusy = false
    }

    func accountDeletionFailed(userID: String) {
        disk.defaults.removeObject(forKey: "localBackup.disabled.v1.\(userID)")
        schedule()
    }
}
