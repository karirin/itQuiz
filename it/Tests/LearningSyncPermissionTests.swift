import Foundation

/// Real Realtime Database rule checks against a localhost-only demo emulator.
/// Production hosts and non-demo namespaces cannot be supplied to this test.
@main
struct LearningSyncPermissionTests {
    @MainActor static func main() async throws {
        let namespace = "demo-itquiz-sync-permissions-default-rtdb"
        let origin = "http://127.0.0.1:9977"
        var checks = 0
        func check(_ value: @autoclosure () -> Bool, _ message: String) {
            checks += 1
            precondition(value(), message)
        }
        func token(_ uid: String) throws -> String {
            func part(_ value: [String: Any]) throws -> String {
                try JSONSerialization.data(withJSONObject: value).base64EncodedString()
                    .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
                    .replacingOccurrences(of: "=", with: "")
            }
            let now = Int(Date().timeIntervalSince1970)
            return try part(["alg": "none", "typ": "JWT"]) + "." + part([
                "iss": "https://securetoken.google.com/demo-itquiz-sync-permissions",
                "aud": "demo-itquiz-sync-permissions", "auth_time": now, "iat": now, "exp": now + 3600,
                "sub": uid, "user_id": uid,
                "firebase": ["sign_in_provider": "custom", "identities": [:]]
            ]) + "."
        }
        let alice = try token("alice")
        let bob = try token("bob")
        func request(_ method: String, _ path: String, credential: String = "owner", value: Any? = nil,
                     etag: String? = nil) async throws -> (Int, Any, String?) {
            var url = URLComponents(string: origin + path + ".json")!
            url.queryItems = [URLQueryItem(name: "ns", value: namespace)]
            if credential != "owner" { url.queryItems!.append(URLQueryItem(name: "auth", value: credential)) }
            var req = URLRequest(url: url.url!)
            req.httpMethod = method
            if credential == "owner" { req.setValue("Bearer owner", forHTTPHeaderField: "Authorization") }
            if method == "GET" { req.setValue("true", forHTTPHeaderField: "X-Firebase-ETag") }
            if let etag { req.setValue(etag, forHTTPHeaderField: "if-match") }
            if let value {
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
            }
            let (data, response) = try await URLSession.shared.data(for: req)
            let http = response as! HTTPURLResponse
            let result = (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) ?? NSNull()
            return (http.statusCode, result, http.value(forHTTPHeaderField: "Etag"))
        }
        func rules(ratesWritable: Bool, answersWritable: Bool, ratesReadable: Bool = true,
                   rejectReceipts: Bool = false) async throws {
            let selfOnly = "auth != null && auth.uid == $uid"
            func node(_ writable: Bool, readable: Bool) -> [String: Any] {
                var value: [String: Any] = [".read": readable ? selfOnly : "false"]
                if writable { value[".write"] = selfOnly }
                else {
                    // Legacy child writes can still work while a parent transaction is denied.
                    value["itBasic"] = [".write": selfOnly]
                    value["_analysisDays"] = [".write": selfOnly]
                }
                value[LearningStatsMutation.receiptsKey] = ["$receipt": [".validate": rejectReceipts
                    ? "false" : "newData.isNumber() && newData.val() == 1"]]
                return ["$uid": value]
            }
            let fixture: [String: Any] = ["rules": [
                ".read": false, ".write": false,
                "rates": node(ratesWritable, readable: ratesReadable),
                "answers": node(answersWritable, readable: true)
            ]]
            let result = try await request("PUT", "/.settings/rules", value: fixture)
            check(result.0 == 200, "Local fixture rules are installed only in the demo emulator")
        }
        let reset = try await request("PUT", "/", value: NSNull())
        check(reset.0 == 200, "The localhost demo namespace starts empty")
        let suite = "learning-sync-permissions-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let event = LearningStatsEvent(id: "permission-session", userID: "alice", quizType: "itBasic",
                                        answers: 5, correct: 3, completedAt: Date(timeIntervalSince1970: 1_700_000_000))!
        check(LearningStatsOutbox.enqueue(event, defaults: defaults), "Session is saved before any permission check")
        var denied = 0
        let batch = LearningSyncBatch(defaults: defaults, isActive: { true }, isSubscribed: { false },
            uploadReview: { _, _ in false }, uploadDay: { _, _, _ in false },
            uploadStats: { event, destination in
                let path = "/\(destination == .rates ? "rates" : "answers")/\(event.userID)"
                do {
                    let read = try await request("GET", path, credential: alice)
                    guard read.0 == 200 else { denied += 1; return false }
                    guard let next = LearningStatsMutation.apply(event, to: read.1, destination: destination) else { return false }
                    // Same parent read + conditional parent write required by the native SDK transaction.
                    let write = try await request("PUT", path, credential: alice, value: next, etag: read.2)
                    if write.0 != 200 { denied += 1 }
                    return write.0 == 200
                } catch { return false }
            })

        try await rules(ratesWritable: false, answersWritable: false)
        let oldChild = try await request("PUT", "/rates/alice/itBasic", credential: alice,
                                         value: ["answer": 0, "correct": 0])
        check(oldChild.0 == 200, "A legacy child write can be allowed without parent write permission")
        let parentDenied = await batch.drain(userID: "alice")
        check(parentDenied == .retry && denied == 1, "Insufficient parent permission rejects the transaction")
        let reopened = UserDefaults(suiteName: suite)!
        check(LearningStatsOutbox.pending(userID: "alice", defaults: reopened) == [event], "Denied write is retained across reopen")
        let before = try await request("GET", "/rates/alice")
        check((before.1 as! [String: Any])[LearningStatsMutation.receiptsKey] == nil,
              "A rejected transaction cannot leave a receipt without the counters")

        try await rules(ratesWritable: true, answersWritable: false)
        let partial = await batch.drain(userID: "alice")
        check(partial == .retry && LearningStatsOutbox.pending(userID: "alice", defaults: reopened).count == 1,
              "One destination succeeding cannot clear the queued session")
        let first = try await request("GET", "/rates/alice")
        check(((first.1 as! [String: Any])["itBasic"] as! [String: Int])["answer"] == 5,
              "Allowed destination commits counters and receipt together")

        try await rules(ratesWritable: true, answersWritable: true)
        let delivered = await batch.drain(userID: "alice")
        check(delivered == .complete && LearningStatsOutbox.pending(userID: "alice", defaults: reopened).isEmpty,
              "Restored permissions allow the original queue to drain")
        let rates = try await request("GET", "/rates/alice")
        let answers = try await request("GET", "/answers/alice")
        check(((rates.1 as! [String: Any])["itBasic"] as! [String: Int])["answer"] == 5,
              "Retry does not add the already-committed rates twice")
        check(((answers.1 as! [String: Any])["itBasic"] as! [String: Int])[event.day] == 5,
              "Delayed answers retain the original learning day")
        let otherAccount = try await request("GET", "/rates/alice", credential: bob)
        check(otherAccount.0 == 401 || otherAccount.0 == 403, "Another UID cannot read the protected owner subtree")
        let wrongWrite = try await request("PUT", "/answers/alice", credential: bob, value: [:])
        check(wrongWrite.0 == 401 || wrongWrite.0 == 403, "Another UID cannot write the protected owner subtree")

        check(LearningStatsOutbox.enqueue(event, defaults: defaults), "Simulate a lost local acknowledgement")
        _ = await batch.drain(userID: "alice")
        let replay = try await request("GET", "/answers/alice")
        check(((replay.1 as! [String: Any])["itBasic"] as! [String: Int])[event.day] == 5,
              "A lost-response replay remains idempotent in the real rule engine")

        let second = LearningStatsEvent(id: "receipt-validator", userID: "alice", quizType: "itBasic",
                                         answers: 2, correct: 1, completedAt: event.completedAt)!
        _ = LearningStatsOutbox.enqueue(second, defaults: defaults)
        try await rules(ratesWritable: true, answersWritable: true, rejectReceipts: true)
        let invalidReceipt = await batch.drain(userID: "alice")
        check(invalidReceipt == .retry && LearningStatsOutbox.pending(userID: "alice", defaults: reopened) == [second],
              "A receipt validation rejection preserves the entire session for retry")
        try await rules(ratesWritable: true, answersWritable: true, ratesReadable: false)
        let noRead = await batch.drain(userID: "alice")
        check(noRead == .retry && LearningStatsOutbox.pending(userID: "alice", defaults: reopened) == [second],
              "Transactions also require parent read permission")
        try await rules(ratesWritable: true, answersWritable: true)
        _ = await batch.drain(userID: "alice")
        let finalRates = try await request("GET", "/rates/alice")
        check(((finalRates.1 as! [String: Any])["itBasic"] as! [String: Int])["answer"] == 7,
              "After permission recovery each distinct session is applied exactly once")
        check(LearningStatsOutbox.pending(userID: "alice", defaults: reopened).isEmpty, "Queue clears only after both successful commits")
        print("Learning sync emulator permission checks passed (\(checks) checks)")
    }
}
