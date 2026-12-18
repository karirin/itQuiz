import Foundation
import Combine

@MainActor
final class LearningVideoLibrary: ObservableObject {
    @Published private(set) var catalog: LearningVideoCatalog?
    @Published private(set) var isLoading = false
    @Published private(set) var message: String?
    private let session: URLSession
    private let cacheDirectory: URL
    init(session: URLSession = .shared, cacheDirectory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]) {
        self.session = session
        self.cacheDirectory = cacheDirectory
    }
    private var selectedExam: LearningVideoExam?
    private var loadID = UUID()

    func load(exam: LearningVideoExam = .itPassport) async {
        if selectedExam == exam && isLoading { return }
        let id = UUID()
        loadID = id
        if selectedExam != exam { catalog = nil }
        selectedExam = exam
        let cacheURL = cacheDirectory.appendingPathComponent("learning-videos-20261211-" + exam.rawValue + ".json")
        isLoading = true
        message = nil
        defer { if loadID == id { isLoading = false } }
        func decode(_ data: Data) throws -> LearningVideoCatalog {
            let value = try JSONDecoder().decode(LearningVideoCatalog.self, from: data).validated()
            guard value.exam == exam.title else { throw LearningVideoError.invalidCatalog }
            return value
        }
        if catalog == nil, let data = try? Data(contentsOf: cacheURL) {
            catalog = try? decode(data)
        }
        do {
            var request = URLRequest(url: LearningVideoDelivery.manifestURL(for: exam), cachePolicy: .reloadIgnoringLocalCacheData)
            request.timeoutInterval = 20
            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()
            guard loadID == id else { return }
            guard let response = response as? HTTPURLResponse, response.statusCode == 200,
                  data.count < 2_000_000 else { throw LearningVideoError.unavailable }
            catalog = try decode(data)
            try? data.write(to: cacheURL, options: .atomic)
        } catch {
            if Task.isCancelled || loadID != id { return }
            message = catalog == nil ? LearningVideoError.unavailable.localizedDescription
                : "保存済みの一覧を表示しています。動画の再生には通信が必要です。"
        }
    }

    func clear() {
        loadID = UUID()
        selectedExam = nil
        catalog = nil
        isLoading = false
        message = "この試験の動画はまだありません。試験を切り替えてください。"
    }
}

struct LearningVideoPracticeScore: Codable, Equatable {
    let correct: Int
    let total: Int

    var isValid: Bool { total > 0 && (0...total).contains(correct) }
    var fraction: Double { isValid ? Double(correct) / Double(total) : 0 }
    var percentage: Int { Int((fraction * 100).rounded()) }
}

/// Mirrors the account-scoped local stores. Intentionally separate from quiz scores,
/// rewards, daily completion and cloud-backup schemas.
@MainActor
final class LearningVideoProgressStore: ObservableObject {
    @Published private(set) var records: [String: LearningVideoProgress]
    @Published private(set) var practiceScores: [String: LearningVideoPracticeScore]
    private let defaults: UserDefaults
    private let key: String
    private let practiceKey: String

    // Keep viewing history when only the greeting is shortened. Old keys remain
    // available to older editions; a newer revision record is never overwritten.
    private static let revisionOffsets: [String: Double] = [
        "dns": 1.5,
        "raid": 1.3,
        "pubkey": 1.4,
        "signature": 1.6,
        "dhcp_nat": 1.4,
        "subnet": 1.5,
        "binary": 1.4,
        "backup": 1.6,
        "availability": 1.5,
        "cache": 1.5,
        "breakeven": 1.5,
        "cia": 1.6,
        "stackqueue": 1.5,
        "binsearch": 1.5,
        "malware": 1.5,
        "https": 1.4,
        "database": 1.4,
        "osi": 1.5,
        "cpu": 1.4,
        "swot": 1.4,
        "ppm": 1.4,
        "ipr": 1.4,
        "abc": 1.4,
        "roi": 1.6,
        "wbs": 1.6,
        "devmodel": 1.4,
        "sla": 1.5,
        "audit": 1.6,
        "boxtest": 1.4,
        "finance": 1.5,
        "privacy": 1.6,
        "labor": 1.4,
        "crm_scm": 1.5,
        "dx": 1.4,
        "mix4p": 1.5,
        "arrow": 1.5,
        "incident": 1.5,
        "internal": 1.5,
        "fp": 1.5,
        "logic": 1.4,
        "firewall": 1.4,
        "auth": 1.6,
        "cloud": 1.4,
        "er": 1.5,
        "isms": 1.4,
        "bsc": 1.5,
        "rfp": 1.5,
        "fintech": 1.6,
        "pmbok": 1.5,
        "facility": 1.6,
        "iot": 1.5,
        "ml": 1.5,
        "soceng": 1.5,
        "pseudo": 1.4,
        "sheet": 1.5,
    ]

    init(accountID: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let account = Data(accountID.utf8).base64EncodedString()
        key = "learningVideo.progress.v1." + account
        practiceKey = "learningVideo.practice.v1." + account
        practiceScores = defaults.data(forKey: practiceKey).flatMap {
            try? JSONDecoder().decode([String: LearningVideoPracticeScore].self, from: $0)
        }?.filter { $0.value.isValid } ?? [:]
        var restored = defaults.data(forKey: key).flatMap {
            try? JSONDecoder().decode([String: LearningVideoProgress].self, from: $0)
        } ?? [:]
        var migrated = false
        for (topic, offset) in Self.revisionOffsets {
            let revised = topic + "_r20261211.mp4"
            if restored[revised] == nil, var previous = restored[topic + ".mp4"] {
                previous.seconds = max(0, previous.seconds - offset)
                restored[revised] = previous
                migrated = true
            }
        }
        records = restored
        if migrated, let data = try? JSONEncoder().encode(restored) { defaults.set(data, forKey: key) }
    }

    func progress(for item: LearningVideoItem) -> LearningVideoProgress {
        records[item.id] ?? LearningVideoProgress()
    }

    func watchedCount(for topic: LearningVideoTopic) -> Int {
        ([topic.main] + topic.shorts).filter { records[$0.file]?.completed == true }.count
    }

    // The same topic can be opened from a short, the main video or the topic page.
    func recordPractice(topicID: String, correct: Int, total: Int) {
        let score = LearningVideoPracticeScore(correct: correct, total: total)
        guard !topicID.isEmpty, score.isValid else { return }
        practiceScores[topicID] = score
        if let data = try? JSONEncoder().encode(practiceScores) { defaults.set(data, forKey: practiceKey) }
    }

    /// Only offer a clip that the player can actually resume. Removed clips and
    /// completed/near-end records must not occupy the library's primary action.
    func mostRecentUnfinished(in catalog: LearningVideoCatalog) -> LearningVideoItem? {
        let items = catalog.topics.flatMap { $0.items(shorts: false) + $0.items(shorts: true) }
        return items.reduce(nil as LearningVideoItem?) { selected, item in
            let record = progress(for: item)
            guard record.resumePosition(duration: item.clip.seconds) > 0 else { return selected }
            guard let selected else { return item }
            let selectedDate = progress(for: selected).updatedAt ?? .distantPast
            return (record.updatedAt ?? .distantPast) > selectedDate ? item : selected
        }
    }

    func record(_ item: LearningVideoItem, seconds: Double, duration: Double, ended: Bool = false) {
        var progress = progress(for: item)
        progress.record(seconds: seconds, duration: duration, ended: ended)
        records[item.id] = progress
        if let data = try? JSONEncoder().encode(records) { defaults.set(data, forKey: key) }
    }
}
