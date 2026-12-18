// Firebase doubles for running the iOS publisher's callbacks without a device.
import Foundation

typealias AuthStateDidChangeListenerHandle = Int
typealias DatabaseHandle = Int

@MainActor final class Auth {
    struct User { let uid: String }
    static let instance = Auth()
    static func auth() -> Auth { instance }
    var currentUser: User? { didSet { listener?(self, currentUser) } }
    private var listener: ((Auth, User?) -> Void)?
    func addStateDidChangeListener(_ callback: @escaping (Auth, User?) -> Void) -> Int {
        listener = callback
        callback(self, currentUser)
        return 1
    }
    func removeStateDidChangeListener(_ handle: Int) { listener = nil }
}

@MainActor final class Database {
    static let instance = Database()
    static func database(url: String) -> Database {
        precondition(url == QuestPresence.databaseURL)
        return instance
    }
    var status: DatabaseReference?
    var replies: [() -> Void] = []
    var published: [String: String] = [:]
    var writes = 0
    func reference() -> DatabaseReference { DatabaseReference(path: "") }
    func reference(withPath path: String) -> DatabaseReference {
        precondition(path == ".info/connected")
        let value = DatabaseReference(path: path)
        status = value
        return value
    }
}

enum ServerValue {
    static func timestamp() -> [String: String] { [".sv": "timestamp"] }
}

@MainActor final class DatabaseReference {
    enum Event { case value }
    struct Snapshot { let value: Any }
    let path: String
    var callback: ((Snapshot) -> Void)?
    init(path: String) { self.path = path }
    func child(_ key: String) -> DatabaseReference { DatabaseReference(path: path + "/" + key) }
    func observe(_ event: Event, with closure: @escaping (Snapshot) -> Void) -> Int {
        callback = closure
        return 1
    }
    func removeObserver(withHandle handle: Int) { callback = nil }
    func onDisconnectRemoveValue(_ completion: @escaping (Error?, DatabaseReference) -> Void) {
        Database.instance.replies.append { completion(nil, self) }
    }
    func setValue(_ value: [String: Any]) {
        precondition(value.count == 2 && value["at"] as? [String: String] == ServerValue.timestamp())
        Database.instance.writes += 1
        Database.instance.published[path] = value["screen"] as? String
    }
    func removeValue(_ completion: ((Error?, DatabaseReference) -> Void)? = nil) {
        Database.instance.published[path] = nil
        completion?(nil, self)
    }
    func cancelDisconnectOperations() {}
}

@MainActor func testPublisher() async throws {
    let tracker = ScreenPresence.shared
    let auth = Auth.instance, db = Database.instance
    let home = UUID(), modal = UUID()
    tracker.update(home, screen: .home, depth: 0)
    tracker.setActive(true)
    precondition(db.status == nil)
    auth.currentUser = Auth.User(uid: "alice")
    try await Task.sleep(for: .milliseconds(30))
    db.status!.callback?(.init(value: true))
    try await Task.sleep(for: .milliseconds(30))
    precondition(db.published.isEmpty && db.replies.count == 1)
    tracker.setActive(false)
    db.replies.removeFirst()()
    try await Task.sleep(for: .milliseconds(30))
    precondition(db.published.isEmpty && db.status?.callback == nil)

    func connect() async throws {
        db.status!.callback?(.init(value: true))
        try await Task.sleep(for: .milliseconds(30))
        precondition(db.replies.count == 1)
        db.replies.removeFirst()()
        try await Task.sleep(for: .milliseconds(30))
    }
    tracker.setActive(true)
    try await connect()
    precondition(db.published.values.first == "home" && db.writes == 1)
    tracker.update(modal, screen: .videos, depth: 2)
    tracker.update(modal, screen: .video, depth: 2)
    try await Task.sleep(for: .milliseconds(350))
    precondition(db.published.values.first == "video" && db.writes == 2)
    tracker.update(modal, screen: nil, depth: 2)
    try await Task.sleep(for: .milliseconds(350))
    precondition(db.published.values.first == "home" && db.writes == 3)
    let previous = db.published.keys.first
    db.status!.callback?(.init(value: false))
    try await Task.sleep(for: .milliseconds(30))
    precondition(db.published.isEmpty)
    try await connect()
    precondition(db.published.keys.first != previous && db.published.count == 1)
    auth.currentUser = Auth.User(uid: "bob")
    try await Task.sleep(for: .milliseconds(30))
    precondition(db.published.isEmpty)
    try await connect()
    precondition(db.published.keys.first!.hasPrefix("/active/bob/"))
    for key in ["basicsQuestion:1", "basicsQuestion:2", "basicsClear:2", "basicsAreas"] {
        tracker.update(modal, destination: QuestDestination(courseKey: key), depth: 2)
        try await Task.sleep(for: .milliseconds(340))
        precondition(db.published.values.first == key)
    }
    tracker.update(modal, screen: .premium, depth: 2)
    tracker.setActive(false)
    try await Task.sleep(for: .milliseconds(350))
    precondition(db.published.isEmpty)
    print("PASS signed-out, late cleanup callbacks, navigation, coalescing, reconnect, account change and background")
}
