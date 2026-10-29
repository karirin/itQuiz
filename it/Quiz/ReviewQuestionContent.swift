import Foundation
import CryptoKit

/// Matches complete known editions, never a similar-looking prompt. Review IDs
/// belong to storage; bank IDs are used only inside this immutable index.
struct ReviewQuestionRevisionIndex {
    struct Entry {
        let sourceLevel: String
        let question: QuizQuestion
        var key: String { sourceLevel + ":" + question.id! }
    }
    struct Alias {
        let identity: String
        let snapshot: String
        let target: String
    }
    private let entries: [String: Entry]
    private let bankIDs: [String: Set<String>]
    private let identities: [String: Set<String>]
    private let snapshots: [String: Set<String>]

    init(entries: [Entry], aliases: [Alias] = []) {
        var byKey: [String: Entry] = [:]
        var bankIDs: [String: Set<String>] = [:]
        var identities: [String: Set<String>] = [:]
        var snapshots: [String: Set<String>] = [:]
        func add(_ identity: String, _ snapshot: String, _ target: String) {
            identities[identity, default: []].insert(target)
            snapshots[snapshot, default: []].insert(target)
        }
        for entry in entries {
            precondition(entry.question.id != nil)
            if let existing = byKey[entry.key] {
                precondition(existing.question == entry.question, "Conflicting bank identity")
                continue
            }
            byKey[entry.key] = entry
            bankIDs[entry.question.id!, default: []].insert(entry.key)
            add(Self.digest(Self.rawKey(entry.question)), Self.snapshotDigest(entry.question), entry.key)
        }
        for alias in aliases {
            precondition(byKey[alias.target] != nil, "Revision points to a missing bank question")
            add(alias.identity, alias.snapshot, alias.target)
        }
        self.entries = byKey
        self.bankIDs = bankIDs
        self.identities = identities
        self.snapshots = snapshots
    }

    static func rawKey(_ question: QuizQuestion) -> String {
        ([question.question] + question.choices + [String(question.correctAnswerIndex)]).joined(separator: "\u{1F}")
    }
    static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    static func snapshotDigest(_ question: QuizQuestion) -> String {
        digest(rawKey(question) + "\u{1F}" + question.explanation)
    }
    static func exam(for source: String) -> String? {
        switch source {
        case "itBasic", "itTechnology", "itStrategy", "itManagement": return "it"
        case "infoBasic", "infoTechnology", "infoStrategy", "infoManagement": return "info"
        case "appliedBasic", "appliedTechnology", "appliedStrategy", "appliedManagement": return "applied"
        default: return nil
        }
    }

    func updated(_ saved: QuizQuestion, exam: String? = nil) -> QuizQuestion {
        // A different qualification must never be inferred from shared wording.
        if let source = saved.sourceQuizLevel, Self.exam(for: source) == nil { return saved }
        let candidates = candidates(for: saved, exam: exam)
        guard let first = candidates.first else { return saved }
        // Exact legacy duplicates may point at equivalent live data. Ambiguous
        // replacements with different answers/content are deliberately retained.
        guard candidates.allSatisfy({ Self.rawKey($0.question) == Self.rawKey(first.question) }) else { return saved }
        var current = first.question
        current.id = saved.id
        let levels = Set(candidates.map(\.sourceLevel))
        current.sourceQuizLevel = saved.sourceQuizLevel ?? (levels.count == 1 ? first.sourceLevel : nil)
        return current
    }

    func canonicalKey(_ savedKey: String) -> String {
        let candidates = (identities[Self.digest(savedKey)] ?? []).compactMap { entries[$0] }
        let keys = Set(candidates.map { Self.rawKey($0.question) })
        return keys.count == 1 ? keys.first! : savedKey
    }

    private func candidates(for saved: QuizQuestion, exam: String?) -> [Entry] {
        func scoped(_ keys: Set<String>) -> [Entry] {
            keys.sorted().compactMap { entries[$0] }.filter { entry in
                (exam == nil || Self.exam(for: entry.sourceLevel) == exam)
                    && (saved.sourceQuizLevel == nil || saved.sourceQuizLevel == entry.sourceLevel)
            }
        }
        if let id = saved.id {
            let known = scoped(bankIDs[id] ?? [])
            if !known.isEmpty { return known }
        }
        let exact = scoped(snapshots[Self.snapshotDigest(saved)] ?? [])
        if !exact.isEmpty { return exact }
        return scoped(identities[Self.digest(Self.rawKey(saved))] ?? [])
    }

}

/// Installed before persistence/sync starts. The bank index is loaded lazily and
/// once, so pure persistence tests do not have to link UI or the entire catalog.
enum ReviewQuestionContent {
    private static let lock = NSLock()
    private static var provider: (() -> ReviewQuestionRevisionIndex)?
    private static var loaded: ReviewQuestionRevisionIndex?

    static func install(_ provider: @escaping () -> ReviewQuestionRevisionIndex) {
        lock.lock(); defer { lock.unlock() }
        self.provider = provider
        loaded = nil
    }
    private static func index() -> ReviewQuestionRevisionIndex? {
        lock.lock(); defer { lock.unlock() }
        if let loaded { return loaded }
        guard let provider else { return nil }
        let index = provider()
        loaded = index
        return index
    }
    static func updated(_ question: QuizQuestion, exam: String? = nil) -> QuizQuestion {
        index()?.updated(question, exam: exam) ?? question
    }
    static func canonicalKey(_ key: String) -> String { index()?.canonicalKey(key) ?? key }
}
