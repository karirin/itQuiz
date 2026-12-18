#if os(iOS)
import Clarity
#endif
import FirebaseAuth
import FirebaseDatabase
import SwiftUI

private struct QuestScreenDepth: EnvironmentKey {
    static let defaultValue = 0
}

private struct QuestTabSelection: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    fileprivate var questScreenDepth: Int {
        get { self[QuestScreenDepth.self] }
        set { self[QuestScreenDepth.self] = newValue }
    }

    var questTabSelected: Bool {
        get { self[QuestTabSelection.self] }
        set { self[QuestTabSelection.self] = newValue }
    }
}

private struct QuestScreenModifier: ViewModifier {
    let screen: QuestDestination
    @Environment(\.questScreenDepth) private var depth
    @Environment(\.questTabSelected) private var selected
    @State private var identity = UUID()
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
#if os(iOS)
            .clarityMask()
#endif
            .environment(\.questScreenDepth, depth + 1)
            .onAppear {
                appeared = true
                record(selected ? screen : nil)
            }
            .onChange(of: selected ? screen : nil) { value in
                if appeared { record(value) }
            }
            .onDisappear {
                appeared = false
                record(nil)
            }
    }

    @MainActor private func record(_ screen: QuestDestination?) {
        ScreenPresence.shared.update(identity, destination: screen, depth: depth)
    }
}

extension View {
    func questScreen(_ screen: QuestScreen) -> some View {
        questDestination(QuestDestination(screen))
    }

    func questDestination(_ destination: QuestDestination) -> some View {
        modifier(QuestScreenModifier(screen: destination))
    }
}

@MainActor
final class ScreenPresence {
    static let shared = ScreenPresence()
    nonisolated static let preferenceKey = "usage.shareCurrentScreen"
    private var visible = VisibleQuestScreens()
    private var active = false
    private var authListener: AuthStateDidChangeListenerHandle?
    private var uid: String?
    private var connection: DatabaseReference?
    private var observer: DatabaseHandle?
    private var session: DatabaseReference?
    private var ready = false
    private var heartbeat: Task<Void, Never>?
    private var pending: Task<Void, Never>?
    private var lastSent: QuestDestination?

    private init() {}

    func setActive(_ value: Bool) {
#if !DEBUG
        guard active != value else { return }
        active = value
        if value {
            uid = Auth.auth().currentUser?.uid
            authListener = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
                Task { @MainActor in self?.authenticationChanged() }
            }
            connect()
        } else {
            if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
            authListener = nil
            disconnect()
            uid = nil
        }
#endif
    }

    func update(_ id: UUID, screen: QuestScreen?, depth: Int) {
        update(id, destination: screen.map(QuestDestination.init), depth: depth)
    }

    func update(_ id: UUID, destination: QuestDestination?, depth: Int) {
        let previous = visible.destination
        visible.update(id, destination: destination, depth: depth)
        guard previous != visible.destination else { return }
#if os(iOS)
        QuestReplay.shared.show(visible.current)
#endif
        guard active else { return }
        // Coalesce the outgoing and incoming sides of a navigation transition.
        pending?.cancel()
        pending = Task {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            publish()
        }
    }

    private func authenticationChanged() {
        guard active, uid != Auth.auth().currentUser?.uid else { return }
        disconnect()
        uid = Auth.auth().currentUser?.uid
        connect()
    }

    private func connect() {
        guard let uid, !uid.isEmpty else { return }
        let database = Database.database(url: QuestPresence.databaseURL)
        let status = database.reference(withPath: ".info/connected")
        connection = status
        observer = status.observe(.value) { [weak self] snapshot in
            let connected = snapshot.value as? Bool == true
            Task { @MainActor in
                guard let self, self.connection === status else { return }
                self.endSession()
                guard connected else { return }
                // Each transport owns a separate key. A late disconnect from another
                // device (or the previous transport) cannot remove this connection.
                let ref = database.reference().child("active").child(uid).child(UUID().uuidString)
                self.session = ref
                self.registerCleanup(ref)
                self.heartbeat = Task {
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(QuestPresence.heartbeatSeconds)) }
                        catch { return }
                        guard self.session === ref else { return }
                        if self.ready { self.publish(force: true) }
                        else { self.registerCleanup(ref) }
                    }
                }
            }
        }
    }

    private func registerCleanup(_ ref: DatabaseReference) {
        ref.onDisconnectRemoveValue { [weak self] error, _ in
            Task { @MainActor in
                guard let self, self.session === ref, error == nil else { return }
                self.ready = true
                self.publish()
            }
        }
    }

    private func publish(force: Bool = false) {
        guard active, ready, let session, uid == Auth.auth().currentUser?.uid else { return }
        let current = visible.destination
        guard force || current != lastSent else { return }
        if let current {
            let value: [String: Any] = ["screen": current.key, "at": ServerValue.timestamp()]
            session.setValue(value)
        } else if lastSent != nil {
            session.removeValue()
        }
        lastSent = current
    }

    private func endSession() {
        heartbeat?.cancel()
        heartbeat = nil
        ready = false
        lastSent = nil
        if let session {
            // Enqueue a delete behind any in-flight write, even if temporarily offline.
            session.removeValue { error, ref in
                if error == nil { ref.cancelDisconnectOperations() }
            }
        }
        session = nil
    }

    private func disconnect() {
        pending?.cancel()
        if let observer { connection?.removeObserver(withHandle: observer) }
        observer = nil
        connection = nil
        endSession()
    }
}
