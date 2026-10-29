import Foundation
import CryptoKit
import Compression

/// Separate from balances, rewards and the existing live learning-sync paths.
/// A conflict never changes either copy. Restoration is an explicit, cold-start operation.
enum LocalBackupSection: String, Codable, CaseIterable, Identifiable {
    case chapter1, chapter2, chapter3, chapter4, chapter5, reviews, glossary
    var id: String { rawValue }
    var title: String {
        switch self {
        case .chapter1: return "冒険 第1章"
        case .chapter2: return "冒険 第2章"
        case .chapter3: return "冒険 第3章"
        case .chapter4: return "冒険 第4章"
        case .chapter5: return "冒険 第5章"
        case .reviews: return "端末内の学習・復習記録"
        case .glossary: return "用語のブックマーク"
        }
    }

    /// Explicit allowlist: a cloud payload cannot select a defaults key or file path.
    var fields: Set<String> {
        switch self {
        case .reviews:
            return ["incorrect", "schedule", "days", "daily", "quick", "allowance", "activity", "initialPlan"]
        case .glossary: return ["terms"]
        default: return ["progress"]
        }
    }

    func defaultsKey(field: String, userID: String) -> String? {
        guard fields.contains(field) else { return nil }
        switch self {
        case .reviews:
            let prefixes = ["schedule": "localReviewSchedule.v1.", "days": "localReviewDays.v1.",
                            "daily": "dailyReviewState.v1.", "quick": "dailyQuickQuizState.v1.",
                            "allowance": "reviewAllowance.v1.", "activity": "reviewDailyActivity.v1.",
                            "initialPlan": "initialLearning.plan.v1."]
            return prefixes[field].map { $0 + userID }
        case .glossary: return "glossaryBookmarksV1.\(userID)"
        default:
            let suffix = Data(userID.utf8).base64EncodedString()
            if self == .chapter1 { return "storyAdventure.progress.v1.\(suffix)" }
            let number = [.chapter2, .chapter3, .chapter4, .chapter5].firstIndex(of: self)! + 2
            return "storyAdventure.chapter\(String(format: "%02d", number)).v1.\(suffix)"
        }
    }
}

enum LocalBackupError: LocalizedError {
    case invalid, tooLarge, conflict, accountChanged, pendingWork
    var errorDescription: String? {
        switch self {
        case .invalid: return "保存データを確認できませんでした。元の記録は変更していません。"
        case .tooLarge: return "記録が保存上限を超えています。元の記録は端末に残っています。"
        case .conflict: return "別の端末の保存があります。内容を確認して、引き継ぐ記録を選んでください。"
        case .accountChanged: return "アカウントが変更されました。画面を開き直してください。"
        case .pendingWork: return "送信待ちの学習記録があります。通信が安定してから、もう一度お試しください。"
        }
    }
}

struct LocalBackupPayload: Codable, Equatable {
    var fields: [String: Data]
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
    var digest: String { (try? encoded()).map(Self.hash) ?? "" }
    static func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    func validate(section: LocalBackupSection) throws {
        guard !fields.isEmpty, Set(fields.keys).isSubset(of: section.fields),
              fields.values.allSatisfy({ !$0.isEmpty }) else { throw LocalBackupError.invalid }
        guard try encoded().count <= LocalBackupEnvelope.maximumExpandedBytes else { throw LocalBackupError.tooLarge }
    }
}

struct LocalBackupEnvelope: Codable, Equatable {
    static let maximumBytes = 750_000
    static let maximumExpandedBytes = 12_000_000
    let schema: Int
    let userID: String
    let section: LocalBackupSection
    let revision: String
    let payload: LocalBackupPayload
    let checksum: String
    let savedAt: Double

    init(userID: String, section: LocalBackupSection, payload: LocalBackupPayload,
         revision: String = UUID().uuidString, savedAt: Double = Date().timeIntervalSince1970) throws {
        try payload.validate(section: section)
        guard try Self.compress(payload.encoded()).count <= Self.maximumBytes else { throw LocalBackupError.tooLarge }
        self.schema = 1; self.userID = userID; self.section = section
        self.revision = revision; self.payload = payload; self.checksum = payload.digest; self.savedAt = savedAt
    }

    func validate(userID: String, section: LocalBackupSection) throws {
        guard schema == 1, self.userID == userID, self.section == section,
              !revision.isEmpty, revision.utf8.count <= 100, savedAt.isFinite, savedAt > 0,
              checksum == payload.digest else { throw LocalBackupError.invalid }
        try payload.validate(section: section)
    }

    var remoteValue: [String: Any] {
        // Payload is opaque so Firebase cannot erase empty arrays/dictionaries.
        ["schema": schema, "userID": userID, "section": section.rawValue, "revision": revision,
         "encoding": "deflate", "payload": (try! Self.compress(payload.encoded())).base64EncodedString(), "checksum": checksum,
         "savedAt": savedAt]
    }

    static func decode(_ value: Any?, userID: String, section: LocalBackupSection) throws -> Self? {
        if value == nil || value is NSNull { return nil }
        guard let root = value as? [String: Any], root["schema"] as? Int == 1,
              root["userID"] as? String == userID, root["section"] as? String == section.rawValue,
              let revision = root["revision"] as? String, let checksum = root["checksum"] as? String,
              let date = root["savedAt"] as? Double, let encoded = root["payload"] as? String,
              root["encoding"] as? String == "deflate",
              encoded.utf8.count <= 1_000_000, let compressed = Data(base64Encoded: encoded),
              let bytes = try? decompress(compressed),
              let payload = try? JSONDecoder().decode(LocalBackupPayload.self, from: bytes) else {
            throw LocalBackupError.invalid
        }
        let result = try Self(userID: userID, section: section, payload: payload, revision: revision, savedAt: date)
        guard checksum == result.checksum else { throw LocalBackupError.invalid }
        try result.validate(userID: userID, section: section)
        return result
    }

    /// Bounded buffers also reject a compressed payload that expands beyond the cap.
    private static func compress(_ source: Data) throws -> Data {
        var output = Data(count: source.count + 1024)
        let size = output.count
        let count = output.withUnsafeMutableBytes { target in
            source.withUnsafeBytes { input in
                compression_encode_buffer(target.bindMemory(to: UInt8.self).baseAddress!, size,
                    input.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard count > 0 else { throw LocalBackupError.invalid }
        output.count = count
        return output
    }
    private static func decompress(_ source: Data) throws -> Data {
        guard !source.isEmpty, source.count <= maximumBytes else { throw LocalBackupError.invalid }
        var output = Data(count: maximumExpandedBytes + 1)
        let size = output.count
        let count = output.withUnsafeMutableBytes { target in
            source.withUnsafeBytes { input in
                compression_decode_buffer(target.bindMemory(to: UInt8.self).baseAddress!, size,
                    input.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard count > 0, count <= maximumExpandedBytes else { throw LocalBackupError.tooLarge }
        output.count = count
        return output
    }
}

enum LocalBackupConflictPolicy {
    /// Never use client clocks to decide which adventure is newer.
    static func mayWrite(remote: LocalBackupEnvelope?, proposed: LocalBackupEnvelope,
                         acknowledgedRevision: String?) -> Bool {
        guard let remote else { return acknowledgedRevision == nil }
        return remote.checksum == proposed.checksum || remote.revision == acknowledgedRevision
    }
}

/// A durable journal: restoration is retried after a crash, before views/services load.
/// Keep pre-migration and pre-restore copies on disk; never include execution outboxes.
final class LocalBackupDiskStore {
    let defaults: UserDefaults
    let directory: URL
    var validateContent: (LocalBackupPayload, LocalBackupSection) throws -> Void = { _, _ in }

    init(defaults: UserDefaults = .standard, directory: URL) {
        self.defaults = defaults; self.directory = directory
    }

    private func userDirectory(_ userID: String) -> URL {
        directory.appendingPathComponent(LocalBackupPayload.hash(Data(userID.utf8)), isDirectory: true)
    }
    func incorrectURL(_ userID: String) -> URL {
        directory.deletingLastPathComponent().appendingPathComponent("ITQuizReviewCache", isDirectory: true)
            .appendingPathComponent(userID.replacingOccurrences(of: "/", with: "_") + ".json")
    }
    private func journalURL(_ userID: String) -> URL { userDirectory(userID).appendingPathComponent("pending-restore.json") }
    func hasPendingRestore(userID: String) -> Bool { FileManager.default.fileExists(atPath: journalURL(userID).path) }

    func capture(section: LocalBackupSection, userID: String) throws -> LocalBackupPayload? {
        var values: [String: Data] = [:]
        for field in section.fields {
            if section == .reviews && field == "incorrect" {
                let url = incorrectURL(userID)
                if FileManager.default.fileExists(atPath: url.path) { values[field] = try Data(contentsOf: url) }
            } else if let key = section.defaultsKey(field: field, userID: userID), let value = defaults.object(forKey: key) {
                if field == "days" || field == "terms" {
                    guard let array = value as? [String] else { throw LocalBackupError.invalid }
                    values[field] = try JSONEncoder().encode(array)
                } else {
                    guard let data = value as? Data else { throw LocalBackupError.invalid }
                    values[field] = data
                }
            }
        }
        guard !values.isEmpty else { return nil }
        let result = LocalBackupPayload(fields: values)
        try result.validate(section: section)
        try validateContent(result, section)
        return result
    }

    func preserve(_ payload: LocalBackupPayload, section: LocalBackupSection, userID: String, name: String) throws {
        let folder = userDirectory(userID)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name)-\(section.rawValue).json")
        if !FileManager.default.fileExists(atPath: url.path) { try payload.encoded().write(to: url, options: .atomic) }
    }

    private struct RestoreJournal: Codable {
        let envelope: LocalBackupEnvelope
        let previous: LocalBackupPayload?
        var started = false
    }
    func stageRestore(_ envelope: LocalBackupEnvelope, userID: String) throws {
        try envelope.validate(userID: userID, section: envelope.section)
        try validateContent(envelope.payload, envelope.section)
        guard !hasPendingRestore(userID: userID) else { throw LocalBackupError.conflict }
        let previous = try capture(section: envelope.section, userID: userID)
        if let previous { try preserve(previous, section: envelope.section, userID: userID, name: "before-restore-\(UUID().uuidString)") }
        let folder = userDirectory(userID)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let journal = RestoreJournal(envelope: envelope, previous: previous)
        try JSONEncoder().encode(journal).write(to: journalURL(userID), options: .atomic)
    }

    /// Call only on cold start, and only for the Firebase-authenticated UID.
    func applyPendingRestore(userID: String) throws -> LocalBackupEnvelope? {
        guard hasPendingRestore(userID: userID) else { return nil }
        var journal = try JSONDecoder().decode(RestoreJournal.self, from: Data(contentsOf: journalURL(userID)))
        let envelope = journal.envelope
        try envelope.validate(userID: userID, section: envelope.section)
        try validateContent(envelope.payload, envelope.section)
        if !journal.started {
            guard try capture(section: envelope.section, userID: userID) == journal.previous else {
                throw LocalBackupError.conflict
            }
            journal.started = true
            try JSONEncoder().encode(journal).write(to: journalURL(userID), options: .atomic)
        }
        // Full validation and recovery copy happen before the first mutation.
        // Absent fields leave newer local data intact. A process crash replays the journal.
        for (field, bytes) in envelope.payload.fields {
            if field == "incorrect" {
                let url = incorrectURL(userID)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try bytes.write(to: url, options: .atomic)
            } else if let key = envelope.section.defaultsKey(field: field, userID: userID) {
                if field == "days" || field == "terms" {
                    let incoming = try JSONDecoder().decode([String].self, from: bytes)
                    // Review streak history is monotonic even during an explicit restore.
                    let result = field == "days" ? Set(incoming).union(defaults.stringArray(forKey: key) ?? []).sorted() : incoming
                    defaults.set(result, forKey: key)
                } else if field == "allowance", let current = defaults.data(forKey: key) {
                    defaults.set(try Self.mergeAllowance(current: current, incoming: bytes), forKey: key)
                } else { defaults.set(bytes, forKey: key) }
            }
        }
        // Persist all preferences before deleting the crash-recovery journal.
        guard defaults.synchronize() else { throw LocalBackupError.invalid }
        try FileManager.default.removeItem(at: journalURL(userID))
        return envelope
    }

    func cancelPendingRestore(userID: String) throws {
        guard hasPendingRestore(userID: userID) else { return }
        let journal = try JSONDecoder().decode(RestoreJournal.self, from: Data(contentsOf: journalURL(userID)))
        // Once application started, finish replay before opening any feature stores.
        guard !journal.started else { throw LocalBackupError.invalid }
        try FileManager.default.removeItem(at: journalURL(userID))
    }

    static func mergeAllowance(current: Data, incoming: Data) throws -> Data {
        struct Usage: Codable { var day: String; var answeredKeys: Set<String>; var consumedCount: Int? }
        let local = try JSONDecoder().decode(Usage.self, from: current)
        var remote = try JSONDecoder().decode(Usage.self, from: incoming)
        if local.day > remote.day { return current }
        if local.day == remote.day {
            remote.answeredKeys.formUnion(local.answeredKeys)
            remote.consumedCount = max(remote.answeredKeys.count, max(local.consumedCount ?? 0, remote.consumedCount ?? 0))
        }
        return try JSONEncoder().encode(remote)
    }
}
