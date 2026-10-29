import Foundation

@main
struct LocalCloudBackupTests {
    static func main() throws {
        var checks = 0
        func check(_ value: @autoclosure () -> Bool, _ message: String) {
            checks += 1; precondition(value(), message)
        }
        func rejects(_ message: String, _ work: () throws -> Void) {
            checks += 1
            do { try work(); preconditionFailure(message) } catch {}
        }
        let suite = "LocalCloudBackupTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: temporary) }
        let disk = LocalBackupDiskStore(defaults: defaults, directory: temporary.appendingPathComponent("Recovery"))
        let owner = "alice", other = "bob"
        let old = Data("{\"position\":3,\"hp\":80}".utf8)
        let newer = Data("{\"position\":5,\"hp\":60}".utf8)
        let key = LocalBackupSection.chapter1.defaultsKey(field: "progress", userID: owner)!
        let otherKey = LocalBackupSection.chapter1.defaultsKey(field: "progress", userID: other)!
        defaults.set(old, forKey: key)
        defaults.set(newer, forKey: otherKey)
        defaults.set(9999, forKey: "userMoney")
        defaults.set(Data("pending rewards".utf8), forKey: "progressionRewards.v1.alice")
        let captured = try disk.capture(section: .chapter1, userID: owner)!
        check(captured.fields == ["progress": old], "Capture only allowlisted, owner-scoped values")
        let absent = try disk.capture(section: .chapter2, userID: owner)
        check(absent == nil, "Never upload an empty default over a real save")
        let envelope = try LocalBackupEnvelope(userID: owner, section: .chapter1, payload: captured, revision: "revision1")
        let decoded = try LocalBackupEnvelope.decode(envelope.remoteValue, userID: owner, section: .chapter1)
        check(decoded == envelope, "Codec round trip preserves exact bytes, empty values and dates")
        rejects("Wrong UID") { _ = try LocalBackupEnvelope.decode(envelope.remoteValue, userID: other, section: .chapter1) }
        rejects("Wrong section") { _ = try LocalBackupEnvelope.decode(envelope.remoteValue, userID: owner, section: .chapter2) }
        var corrupt = envelope.remoteValue; corrupt["checksum"] = "broken"
        rejects("Checksum mismatch") { _ = try LocalBackupEnvelope.decode(corrupt, userID: owner, section: .chapter1) }
        corrupt = envelope.remoteValue; corrupt["schema"] = 2
        rejects("Future schema") { _ = try LocalBackupEnvelope.decode(corrupt, userID: owner, section: .chapter1) }
        corrupt = envelope.remoteValue; corrupt["payload"] = "AA=="
        rejects("Damaged compressed bytes") { _ = try LocalBackupEnvelope.decode(corrupt, userID: owner, section: .chapter1) }
        corrupt = envelope.remoteValue; corrupt["encoding"] = "unknown"
        rejects("Unknown compression") { _ = try LocalBackupEnvelope.decode(corrupt, userID: owner, section: .chapter1) }
        let large = LocalBackupPayload(fields: ["progress": Data(repeating: 65, count: 1_000_000)])
        let compressed = try LocalBackupEnvelope(userID: owner, section: .chapter1, payload: large)
        let expanded = try LocalBackupEnvelope.decode(compressed.remoteValue, userID: owner, section: .chapter1)
        check(expanded?.payload == large && (compressed.remoteValue["payload"] as! String).count < 10_000,
              "Large text snapshots preserve every original byte while reducing transfer size")
        rejects("Unallowlisted field") {
            _ = try LocalBackupEnvelope(userID: owner, section: .chapter1, payload: .init(fields: ["userMoney": old]))
        }
        rejects("Oversized payload") {
            _ = try LocalBackupEnvelope(userID: owner, section: .chapter1,
                payload: .init(fields: ["progress": Data(repeating: 1, count: 12_000_001)]))
        }
        let proposed = try LocalBackupEnvelope(userID: owner, section: .chapter1,
            payload: .init(fields: ["progress": newer]), revision: "revision2")
        check(LocalBackupConflictPolicy.mayWrite(remote: nil, proposed: proposed, acknowledgedRevision: nil), "First migration")
        check(!LocalBackupConflictPolicy.mayWrite(remote: envelope, proposed: proposed, acknowledgedRevision: nil), "Do not guess on first migration conflict")
        check(LocalBackupConflictPolicy.mayWrite(remote: envelope, proposed: proposed, acknowledgedRevision: "revision1"), "CAS for known base")
        check(!LocalBackupConflictPolicy.mayWrite(remote: envelope, proposed: proposed, acknowledgedRevision: "other"), "Stale device cannot overwrite")
        check(!LocalBackupConflictPolicy.mayWrite(remote: nil, proposed: proposed, acknowledgedRevision: "revision1"), "Remote deletion is not new installation")
        check(LocalBackupConflictPolicy.mayWrite(remote: envelope, proposed: envelope, acknowledgedRevision: nil), "Lost response retry is idempotent")
        try disk.preserve(captured, section: .chapter1, userID: owner, name: "before-migration")
        try disk.stageRestore(proposed, userID: owner)
        check(defaults.data(forKey: key) == old, "Staging never alters a running feature")
        check(disk.hasPendingRestore(userID: owner) && !disk.hasPendingRestore(userID: other), "Journal UID isolation")
        let noOtherRestore = try disk.applyPendingRestore(userID: other)
        check(noOtherRestore == nil && defaults.data(forKey: otherKey) == newer, "Other account cannot apply journal")
        _ = try disk.applyPendingRestore(userID: owner)
        check(defaults.data(forKey: key) == newer && !disk.hasPendingRestore(userID: owner), "Cold-start restore")
        check(defaults.integer(forKey: "userMoney") == 9999, "Never modify balances")
        check(defaults.data(forKey: "progressionRewards.v1.alice") == Data("pending rewards".utf8), "Never copy or modify reward outboxes")
        _ = try disk.applyPendingRestore(userID: owner)
        check(defaults.data(forKey: key) == newer, "Restore can only be consumed once")
        try disk.stageRestore(envelope, userID: owner)
        let playedAfterStaging = Data("{\"position\":9}".utf8)
        defaults.set(playedAfterStaging, forKey: key)
        rejects("New play after confirmation must not be rolled back") { _ = try disk.applyPendingRestore(userID: owner) }
        check(defaults.data(forKey: key) == playedAfterStaging, "A failed validation changes nothing")
        try disk.cancelPendingRestore(userID: owner)
        check(!disk.hasPendingRestore(userID: owner), "Cancel an unapplied restore")
        disk.validateContent = { _, _ in throw LocalBackupError.invalid }
        rejects("Invalid feature model") { try disk.stageRestore(envelope, userID: owner) }
        check(!disk.hasPendingRestore(userID: owner), "No partial staging for unreadable records")
        disk.validateContent = { _, _ in }
        let currentAllowance = Data("{\"day\":\"2026-10-29\",\"answeredKeys\":[\"one\"],\"consumedCount\":4}".utf8)
        let oldAllowance = Data("{\"day\":\"2026-10-29\",\"answeredKeys\":[\"two\"],\"consumedCount\":1}".utf8)
        let merged = try LocalBackupDiskStore.mergeAllowance(current: currentAllowance, incoming: oldAllowance)
        let usage = try JSONSerialization.jsonObject(with: merged) as! [String: Any]
        check(usage["consumedCount"] as? Int == 4, "Restoring cannot refund today's free usage")
        check(Set(usage["answeredKeys"] as! [String]) == ["one", "two"], "Merge consumed question identities")
        let lastDay = Data("{\"day\":\"2026-10-28\",\"answeredKeys\":[]}".utf8)
        let kept = try LocalBackupDiskStore.mergeAllowance(current: currentAllowance, incoming: lastDay)
        check(kept == currentAllowance, "Old day cannot reset today's allowance")
        // A durable started journal is replayable even after a crash between mutations.
        defaults.set(newer, forKey: key)
        try disk.stageRestore(envelope, userID: owner)
        let journalURL = temporary.appendingPathComponent("Recovery")
            .appendingPathComponent(LocalBackupPayload.hash(Data(owner.utf8))).appendingPathComponent("pending-restore.json")
        var journal = try JSONSerialization.jsonObject(with: Data(contentsOf: journalURL)) as! [String: Any]
        journal["started"] = true
        try JSONSerialization.data(withJSONObject: journal).write(to: journalURL)
        defaults.set(old, forKey: key) // first mutation completed before simulated process death
        _ = try disk.applyPendingRestore(userID: owner)
        check(defaults.data(forKey: key) == old && !disk.hasPendingRestore(userID: owner), "Crash journal replays to completion")
        let preserved = try FileManager.default.subpathsOfDirectory(atPath: temporary.path)
        check(preserved.contains { $0.contains("before-migration-chapter1") }
            && preserved.contains { $0.contains("before-restore-") }, "Migration and restore recovery copies survive")
        print("LocalCloudBackupTests passed (\(checks) checks)")
    }
}
