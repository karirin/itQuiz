import Foundation

final class VideoCatalogProtocol: URLProtocol {
    static var manifests: [String: Data] = [:]
    static var fail = false
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let name = request.url!.path.components(separatedBy: "/").last!
        let failure = Self.fail
        let data = Self.manifests[name]!
        DispatchQueue.global().asyncAfter(deadline: .now() + (name == "manifest.json" ? 0.15 : 0.01)) {
            if failure { self.client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
            self.client?.urlProtocol(self, didReceive: HTTPURLResponse(url: self.request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            self.client?.urlProtocol(self, didLoad: data)
            self.client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}

@main enum LearningVideoExamTests {
    static func testIndependentExamSelections() {
        let suite = "exam-selection-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let learningKey = "learning.qualification"
        let videoKey = LearningVideoExam.selectionKey
        for previous in [nil, "strategy", "basicInfo", "appliedInfo", "embedded"] {
            defaults.removeObject(forKey: videoKey)
            defaults.set(previous, forKey: learningKey)
            LearningVideoExam.migrateSelectionIfNeeded(from: learningKey, defaults: defaults)
            let expected = ["basicInfo", "appliedInfo", "strategy"].contains(previous) ? previous : "itPassport"
            precondition(defaults.string(forKey: videoKey) == expected)
            precondition(defaults.string(forKey: learningKey) == previous)

            defaults.set("embedded", forKey: learningKey)
            LearningVideoExam.migrateSelectionIfNeeded(from: learningKey, defaults: defaults)
            precondition(defaults.string(forKey: videoKey) == expected)
            defaults.set("basicInfo", forKey: videoKey)
            let reopened = UserDefaults(suiteName: suite)!
            LearningVideoExam.migrateSelectionIfNeeded(from: learningKey, defaults: reopened)
            precondition(reopened.string(forKey: learningKey) == "embedded")
            precondition(reopened.string(forKey: videoKey) == "basicInfo")
        }
    }

    @MainActor static func main() async throws {
        testIndependentExamSelections()
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let itData = try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/learning-videos-access-manifest.json"))
        let feData = try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/learning-videos-fe-access-manifest.json"))
        let apData = try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/learning-videos-ap-access-manifest.json"))
        let stData = try Data(contentsOf: root.appendingPathComponent("Tests/Fixtures/learning-videos-st-access-manifest.json"))
        let st = try JSONDecoder().decode(LearningVideoCatalog.self, from: stData).validated()
        let stSource = try JSONDecoder().decode(LearningVideoCatalog.self, from: Data(contentsOf:
            root.appendingPathComponent("Tests/Fixtures/learning-videos-st-manifest.json"))).validated()
        // ITストラテジスト(試作4テーマ)。企画・設計・開発・運用保守の順で、試作中は全クリップ無料
        precondition(st.exam == "ITストラテジスト試験" && st.exam == LearningVideoExam.strategy.title && stSource.exam == st.exam)
        precondition(st.topics.map(\.id) == ["st_governance", "st_ea", "st_requirement", "st_sla"] && st.shorts.count == 12)
        precondition(st.categories == ["企画", "設計", "開発", "運用保守"])
        precondition(LearningVideoExam(rawValue: "strategy") == .strategy && LearningVideoExam(identifier: "st_ea") == .strategy)
        let stURL = LearningVideoDelivery.manifestURL(for: .strategy)
        precondition(stURL.path.hasSuffix("/access-v1/manifest-st.json") && stURL.query == LearningVideoDelivery.manifestURL.query)
        for (topic, original) in zip(st.topics, stSource.topics) {
            precondition(topic.title == original.title && topic.category == original.category && topic.shorts.count == 3)
            precondition(([topic.main] + topic.shorts).allSatisfy { $0.access == "free" } && topic.main.preview == nil)
            for (clip, raw) in zip([topic.main] + topic.shorts, [original.main] + original.shorts) {
                precondition(clip.file == raw.file && clip.title == raw.title && clip.seconds == raw.seconds)
                precondition(LearningVideoExam(identifier: clip.file) == .strategy)
                precondition(LearningVideoDelivery.url(for: clip.file).path.hasSuffix("/access-v1/" + clip.file))
            }
            // 1分野1テーマなので、視聴後の候補は近いテーマから出る
            let choices = LearningVideoEndSuggestions.choices(after: topic.items(shorts: false)[0], in: st, records: [:])
            precondition(choices.count == 2 && choices.allSatisfy { $0.item.topicID.hasPrefix("st_") && $0.item.topicID != topic.id })
        }
        let ap = try JSONDecoder().decode(LearningVideoCatalog.self, from: apData).validated()
        let source = try JSONDecoder().decode(LearningVideoCatalog.self, from: Data(contentsOf:
            root.appendingPathComponent("Tests/Fixtures/learning-videos-ap-manifest.json"))).validated()
        precondition(ap.topics.count == 58 && ap.shorts.count == 174 && ap.shorts.filter(\.isFree).count == 58)
        precondition(ap.exam == LearningVideoExam.appliedInfo.title && source.exam == ap.exam)
        precondition(ap.categories.count == 10 && ap.categories.first == "基礎理論" && ap.categories.last == "午後対策")
        precondition(ap.topics.map(\.id) == source.topics.map(\.id))
        precondition(LearningVideoExam(rawValue: "appliedInfo") == .appliedInfo)
        precondition(LearningVideoExam(identifier: "ap_amdahl") == .appliedInfo)
        precondition(LearningVideoExam(identifier: "fe_complement") == .basicInfo)
        precondition(LearningVideoExam(identifier: "dns") == .itPassport)
        let apURL = LearningVideoDelivery.manifestURL(for: .appliedInfo)
        precondition(apURL.path.hasSuffix("/access-v1/manifest-ap.json") && apURL.query == LearningVideoDelivery.manifestURL.query)
        for (topic, original) in zip(ap.topics, source.topics) {
            precondition(topic.title == original.title && topic.category == original.category)
            precondition(topic.main.access == "premium" && topic.main.preview?.file == topic.id + "_preview.mp4")
            precondition(topic.shorts.map(\.access) == ["free", "premium", "premium"])
            for (clip, raw) in zip([topic.main] + topic.shorts, [original.main] + original.shorts) {
                precondition(clip.file == raw.file && clip.title == raw.title && clip.seconds == raw.seconds)
                precondition(LearningVideoExam(identifier: clip.file) == .appliedInfo)
                precondition(LearningVideoDelivery.url(for: clip.file).path.hasSuffix("/access-v1/" + clip.file))
            }
            let peers = Set(ap.topics.filter { $0.category == topic.category && $0.id != topic.id }.map(\.id))
            let choices = LearningVideoEndSuggestions.choices(after: topic.items(shorts: false)[0], in: ap, records: [:])
            let shorts = LearningVideoEndSuggestions.choices(after: topic.items(shorts: true)[0], in: ap, records: [:])
            let picks = LearningVideoRecommendations.make(in: ap, records: [topic.main.file: LearningVideoProgress(completed: true)])
            guard !peers.isEmpty else {
                // A one-topic field (午後対策) still offers the nearest lessons after playback.
                precondition(choices.count == 2 && choices.allSatisfy { $0.item.topicID.hasPrefix("ap_") && $0.item.topicID != topic.id })
                precondition(shorts[0].id == topic.shorts[1].file && shorts.count == 2 && picks == nil)
                continue
            }
            precondition(choices.count == 2 && choices.allSatisfy { peers.contains($0.item.topicID) })
            precondition(shorts[0].id == topic.shorts[1].file && peers.contains(shorts[1].item.topicID))
            precondition(picks?.topics.allSatisfy { peers.contains($0.id) } == true)
        }
        let it = try JSONDecoder().decode(LearningVideoCatalog.self, from: itData).validated()
        let fe = try JSONDecoder().decode(LearningVideoCatalog.self, from: feData).validated()
        for a in [it, fe, ap, st] {
            for b in [it, fe, ap, st] where a.exam != b.exam {
                let mixed = LearningVideoCatalog(exam: a.exam, topics: [b.topics[0]])
                precondition((try? mixed.validated()) == nil)
            }
        }
        precondition(it.topics.count == 72 && fe.topics.count == 69 && fe.shorts.count == 207)
        precondition(fe.topics.allSatisfy { $0.id.hasPrefix("fe_") && $0.shorts.count == 3 && $0.main.preview != nil })
        precondition(fe.categories.first == "基礎理論" && fe.categories.count == 12)
        precondition(fe.shorts.filter(\.isFree).count == 69)
        precondition(it.topics[0].main.seconds == 83.5 && it.topics[1].main.seconds == 87.9)
        precondition(it.topics.allSatisfy { $0.main.file == $0.id + "_r20261211.mp4" })
        let feURL = LearningVideoDelivery.manifestURL(for: .basicInfo)
        precondition(feURL.path.hasSuffix("/access-v1/manifest-fe.json"))
        precondition(LearningVideoDelivery.url(for: fe.shorts[0].id).path.hasSuffix("/access-v1/fe_complement_short1.mp4"))
        precondition(feURL.query == LearningVideoDelivery.manifestURL.query)
        precondition(Set(it.topics.flatMap { [$0.main.file] + $0.shorts.map(\.file) }).isDisjoint(with: Set(fe.topics.flatMap { [$0.main.file] + $0.shorts.map(\.file) })))
        for topic in fe.topics {
            let current = topic.items(shorts: false)[0]
            let choices = LearningVideoEndSuggestions.choices(after: current, in: fe, records: [:])
            precondition(choices.count == 2 && choices.allSatisfy { $0.item.topicID.hasPrefix("fe_") && $0.item.topicID != current.topicID })
        }
        let defaultsName = "video-revision-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: defaultsName)!
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let progressKey = "learningVideo.progress.v1." + Data("revision".utf8).base64EncodedString()
        let previous = ["dns.mp4": LearningVideoProgress(seconds: 42, updatedAt: Date(timeIntervalSince1970: 1)),
                        "raid.mp4": LearningVideoProgress(completed: true)]
        defaults.set(try JSONEncoder().encode(previous), forKey: progressKey)
        let migrated = LearningVideoProgressStore(accountID: "revision", defaults: defaults)
        precondition(migrated.progress(for: it.topics[0].items(shorts: false)[0]).seconds == 40.5)
        precondition(migrated.progress(for: it.topics[1].items(shorts: false)[0]).completed)
        migrated.record(it.topics[0].items(shorts: false)[0], seconds: 10, duration: 83.5)
        precondition(LearningVideoProgressStore(accountID: "revision", defaults: defaults).progress(for: it.topics[0].items(shorts: false)[0]).seconds == 10)
        precondition(migrated.progress(for: fe.topics[0].items(shorts: false)[0]).seconds == 0)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [VideoCatalogProtocol.self]
        VideoCatalogProtocol.manifests = ["manifest.json": itData, "manifest-fe.json": feData, "manifest-ap.json": apData, "manifest-st.json": stData]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = URLSession(configuration: config)
        let library = LearningVideoLibrary(session: session, cacheDirectory: directory)
        let old = Task { await library.load(exam: .itPassport) }
        try await Task.sleep(nanoseconds: 20_000_000)
        await library.load(exam: .basicInfo)
        await old.value
        precondition(library.catalog?.exam == fe.exam && library.catalog?.topics.count == 69)
        await library.load(exam: .itPassport)
        precondition(library.catalog?.exam == it.exam)
        await library.load(exam: .appliedInfo)
        precondition(library.catalog?.exam == ap.exam && library.catalog?.topics.count == 58)
        await library.load(exam: .strategy)
        precondition(library.catalog?.exam == st.exam && library.catalog?.topics.count == 4)
        VideoCatalogProtocol.fail = true
        let offline = LearningVideoLibrary(session: session, cacheDirectory: directory)
        await offline.load(exam: .appliedInfo)
        precondition(offline.catalog?.exam == ap.exam && offline.message != nil)
        await offline.load(exam: .strategy)
        precondition(offline.catalog?.exam == st.exam && offline.message != nil)
        await offline.load(exam: .basicInfo)
        precondition(offline.catalog?.exam == fe.exam && offline.message != nil)
        await offline.load(exam: .itPassport)
        precondition(offline.catalog?.exam == it.exam && offline.message != nil)
        // A cache containing the other exam must never appear after a failed load.
        try itData.write(to: directory.appendingPathComponent("learning-videos-20261211-basicInfo.json"))
        let corrupt = LearningVideoLibrary(session: session, cacheDirectory: directory)
        await corrupt.load(exam: .basicInfo)
        precondition(corrupt.catalog == nil)
        corrupt.clear()
        precondition(corrupt.catalog == nil && !corrupt.isLoading)
        print("PASS: 203 topics (st 4), exam URLs, scoped recommendations, concurrent switches and isolated offline caches")
    }
}
