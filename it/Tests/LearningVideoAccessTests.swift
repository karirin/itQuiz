import Foundation

// The production client is compiled with deterministic StoreKit/Firebase doubles.
// URLProtocol captures requests; no purchase, Firebase account or network is used.
enum Fixture {
    static var override: Bool?
    static var purchase: StoreKit.Transaction?
    static var entitlementReads = 0
    static var payload: [String: Any]?
    static var status = 200
    static var responseURL = "https://storage.googleapis.com/private/video.mp4?signature=test"
    static var beforeResponse: (() -> Void)?
}
@MainActor final class AppState {
    static let shared = AppState()
#if DEBUG
    var debugSubscriptionOverride: Bool? { Fixture.override }
#endif
}
struct TestUser {
    let uid: String
    func getIDToken() async throws -> String { "test-firebase-token" }
}
final class Auth {
    static let shared = Auth()
    static func auth() -> Auth { shared }
    var currentUser: TestUser? = TestUser(uid: "developer")
}
struct FirebaseApp {
    struct Options { let projectID: String? }
    let options = Options(projectID: "test-project")
    static func app() -> FirebaseApp? { FirebaseApp() }
}
struct LearningVideoItem { let id = "dns_short2.mp4" }
enum LearningVideoError: Error { case membershipUnconfirmed }
enum TestVerification<T> {
    case verified(T), unverified
    var jwsRepresentation: String { "signed-purchase-proof" }
}
enum StoreKit {
    struct Transaction {
        let productID = "it_premium_monthly_980"
        var isUpgraded = false
        var revocationDate: Date?
        var expirationDate: Date? = .distantFuture
        var subscriptionGroupID: String? = "group"
        let originalID = 123
        static var currentEntitlements: AsyncStream<TestVerification<Transaction>> {
            Fixture.entitlementReads += 1
            return AsyncStream { stream in
                if let purchase = Fixture.purchase { stream.yield(.verified(purchase)) }
                stream.finish()
            }
        }
    }
}
enum Product {
    enum SubscriptionInfo {
        enum State { case inGracePeriod }
        struct Status {
            let state = State.inGracePeriod
            let transaction = TestVerification.verified(StoreKit.Transaction())
            let renewalInfo = TestVerification.verified(true)
        }
        static func status(for group: String) async throws -> [Status] { [] }
    }
}
final class VideoRequestProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.url?.absoluteString == "https://us-central1-test-project.cloudfunctions.net/learningVideoAccess")
        precondition(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-firebase-token")
        precondition(request.httpMethod == "POST")
        let body: Data
        if let data = request.httpBody { body = data }
        else {
            let stream = request.httpBodyStream!
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(contentsOf: buffer.prefix(count))
            }
            body = data
        }
        Fixture.payload = (try! JSONSerialization.jsonObject(with: body) as! [String: Any])["data"] as? [String: Any]
        Fixture.beforeResponse?()
        let response = HTTPURLResponse(url: request.url!, statusCode: Fixture.status, httpVersion: nil, headerFields: nil)!
        let data = try! JSONSerialization.data(withJSONObject: ["result": ["url": Fixture.responseURL]])
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@main enum LearningVideoAccessTests {
    @MainActor static func rejected() async throws {
        do {
            _ = try await LearningVideoAccess.fullVideoURL(for: LearningVideoItem())
            preconditionFailure("Access should have been rejected")
        } catch LearningVideoError.membershipUnconfirmed {}
    }
    @MainActor static func main() async throws {
        URLProtocol.registerClass(VideoRequestProtocol.self)
        defer { URLProtocol.unregisterClass(VideoRequestProtocol.self) }
        Auth.shared.currentUser = nil
        try await rejected()
        precondition(Fixture.payload == nil)
        Auth.shared.currentUser = TestUser(uid: "developer")
        Fixture.override = true
#if DEBUG
        _ = try await LearningVideoAccess.fullVideoURL(for: LearningVideoItem())
        precondition(Fixture.entitlementReads == 0, "Debug override must work without a StoreKit purchase")
        precondition(Fixture.payload?["developerMode"] as? Bool == true)
        precondition(Fixture.payload?["signedTransaction"] == nil)
#else
        try await rejected()
        precondition(Fixture.payload == nil, "Release must ignore developer overrides")
#endif
        Fixture.purchase = StoreKit.Transaction()
        for override in [false, nil] as [Bool?] {
            Fixture.override = override
            _ = try await LearningVideoAccess.fullVideoURL(for: LearningVideoItem())
            precondition(Fixture.payload?["file"] as? String == "dns_short2.mp4")
            precondition(Fixture.payload?["signedTransaction"] as? String == "signed-purchase-proof")
            precondition(Fixture.payload?["developerMode"] == nil)
        }
        Fixture.override = true
#if !DEBUG
        _ = try await LearningVideoAccess.fullVideoURL(for: LearningVideoItem())
        precondition(Fixture.payload?["developerMode"] == nil, "Release always sends a signed purchase")
#endif
        Fixture.status = 403
        try await rejected()
        Fixture.status = 200
        Fixture.responseURL = "https://untrusted.example/video.mp4"
        try await rejected()
        Fixture.responseURL = "https://storage.googleapis.com/private/video.mp4?signature=test"
        Fixture.beforeResponse = { Auth.shared.currentUser = TestUser(uid: "another-account") }
        try await rejected()
        print("PASS: developer routing, real purchase routing, Release exclusion, authentication, denial and account switching")
    }
}
