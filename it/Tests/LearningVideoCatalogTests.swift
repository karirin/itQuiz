import Foundation

@main
enum LearningVideoCatalogTests {
    @MainActor static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let catalog = try JSONDecoder().decode(LearningVideoCatalog.self, from: data).validated()
        precondition(catalog.topics.count == 72 && catalog.shorts.count == 216)
        precondition(catalog.categories == ["テクノロジ系", "ストラテジ系", "マネジメント系"])
        precondition(catalog.categories.map { category in catalog.topics.filter { $0.category == category }.count } == [39, 22, 11])
        precondition(catalog.topics.allSatisfy { $0.shorts.count == 3 })
        let extended = LearningVideoCatalog(exam: catalog.exam, topics: catalog.topics + [
            LearningVideoTopic(id: "future", title: "追加テーマ", category: "追加分野", main:
                LearningVideoClip(file: "future.mp4", title: nil, seconds: 10), shorts: [])
        ])
        let extendedCategories = try extended.validated().categories
        precondition(extendedCategories.last == "追加分野")
        precondition(catalog.topics[0].items(shorts: false)[0].title == "DNSのしくみ")
        let continuations = catalog.topics.map { $0.items(shorts: false)[0].premiumContinuation }
        precondition(Set(continuations).count == 72)
        precondition(zip(catalog.topics, continuations).allSatisfy { topic, text in
            text != "この先では、\(topic.title)を詳しく解説します。"
        }, "Every published topic must describe the explanation after its preview")
        precondition(extended.topics.last!.items(shorts: false)[0].premiumContinuation ==
            "この先では、追加テーマを詳しく解説します。")
        precondition(catalog.shorts[0].title == "DNSって何？")
        precondition(catalog.topics[0].main.durationLabel == "1:24")
        precondition(catalog.shorts[0].id == "dns_short1.mp4")
        let url = LearningVideoDelivery.url(for: "dns_short1.mp4")
        precondition(url.absoluteString.contains("learning%2Dvideos%2Faccess%2Dv1%2Fdns%5Fshort1%2Emp4"))
        precondition(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains {
            $0.name == "alt" && $0.value == "media"
        } == true)
        let oldManifest = URL(string: "https://firebasestorage.googleapis.com/v0/b/example/o/learning-videos%2Fv1%2Fmanifest.json?alt=media&token=old")!
        let oldURL = LearningVideoDelivery.url(for: "dns.mp4", relativeTo: oldManifest)
        precondition(oldURL.path.hasSuffix("/o/learning-videos/v1/dns.mp4"))
        precondition(oldURL.query == "alt=media&token=old")
        if CommandLine.arguments.count > 2 {
            let accessData = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
            let edition = try JSONDecoder().decode(LearningVideoCatalog.self, from: accessData).validated()
            precondition(edition.topics.count == 72)
            for (source, published) in zip(catalog.topics, edition.topics) {
                precondition(source.id == published.id && source.title == published.title && source.category == published.category)
                let originalClips = [source.main] + source.shorts
                let publishedClips = [published.main] + published.shorts
                precondition(originalClips.count == publishedClips.count)
                for (original, clip) in zip(originalClips, publishedClips) {
                    precondition((original.file == clip.file || (original.file == source.id + ".mp4" && clip.file == source.id + "_r20261211.mp4")) && original.title == clip.title && original.seconds == clip.seconds)
                }
            }
            precondition(edition.shorts.filter(\.isFree).count == 72)
            precondition(edition.shorts.filter { !$0.isFree }.count == 144)
            precondition(edition.topics.allSatisfy { topic in
                !topic.items(shorts: false)[0].isFree && topic.main.preview != nil &&
                topic.items(shorts: true)[0].isFree && topic.items(shorts: true).dropFirst().allSatisfy { !$0.isFree }
            })
            var malformed = edition
            var badTopics = malformed.topics
            var main = badTopics[0].main
            main.preview = LearningVideoPreview(file: "../private.mp4", seconds: 20)
            badTopics[0] = LearningVideoTopic(id: badTopics[0].id, title: badTopics[0].title,
                                             category: badTopics[0].category, main: main, shorts: badTopics[0].shorts)
            malformed = LearningVideoCatalog(exam: malformed.exam, topics: badTopics)
            precondition((try? malformed.validated()) == nil)
            var unfinished = LearningVideoProgress()
            unfinished.record(seconds: 29.8, duration: 85)
            precondition(!unfinished.completed && unfinished.resumePosition(duration: 85) == 29.8)
        }
        for name in ["../private.mp4", "nested/a.mp4", "https://example.com/a.mp4", "a\\b.mp4", ".mp4", "a.mp4\n"] {
            precondition(!LearningVideoCatalog.validFilename(name), name)
        }
        for variant in 0...1 { // Invalid duration and duplicate identity are rejected independently.
            var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            var topics = json["topics"] as! [[String: Any]]
            if variant == 0 { topics.append(topics[0]) }
            else { var main = topics[0]["main"] as! [String: Any]; main["seconds"] = -1; topics[0]["main"] = main }
            json["topics"] = topics
            let malformed = try JSONSerialization.data(withJSONObject: json)
            precondition((try? JSONDecoder().decode(LearningVideoCatalog.self, from: malformed).validated()) == nil)
        }
        var progress = LearningVideoProgress()
        precondition(progress.watchedFraction(duration: 85) == 0)
        progress.record(seconds: 30, duration: 85)
        precondition(abs(progress.watchedFraction(duration: 85) - 30.0 / 85) < 0.0001)
        precondition(progress.resumePosition(duration: 85) == 30 && !progress.completed)
        progress.record(seconds: 84.5, duration: 85)
        precondition(!progress.completed && progress.resumePosition(duration: 85) == 0)
        progress.record(seconds: .nan, duration: 85)
        precondition(progress.seconds == 84.5)
        progress.record(seconds: 85, duration: 85, ended: true)
        precondition(progress.completed && progress.resumePosition(duration: 85) == 0)
        precondition(progress.seconds == 0 && progress.watchedFraction(duration: 85) == 1)
        progress.record(seconds: 10, duration: 85)
        precondition(progress.completed)
        precondition(progress.watchedFraction(duration: 85) == 1)
        precondition(progress.watchedFraction(duration: 0) == 0)
        precondition(progress.watchedFraction(duration: .nan) == 0)
        precondition(LearningVideoProgress(seconds: .nan).watchedFraction(duration: 85) == 0)
        precondition(LearningVideoProgress(seconds: -10).watchedFraction(duration: 85) == 0)
        precondition(LearningVideoProgress(seconds: 100).watchedFraction(duration: 85) == 1)
        let restored = try JSONDecoder().decode(LearningVideoProgress.self, from: JSONEncoder().encode(progress))
        precondition(restored == progress)
        let legacy = try JSONDecoder().decode(LearningVideoProgress.self,
            from: Data("{\"seconds\":12,\"completed\":false}".utf8))
        precondition(legacy.updatedAt == nil && legacy.resumePosition(duration: 85) == 12)
        let suiteName = "learning-video-tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let item = catalog.topics[0].items(shorts: false)[0]
        let accountA = LearningVideoProgressStore(accountID: "account-a", defaults: defaults)
        let topic = catalog.topics[0]
        precondition(accountA.practiceScores[topic.id] == nil)
        precondition(accountA.watchedCount(for: topic) == 0)
        accountA.recordPractice(topicID: topic.id, correct: 4, total: 5)
        accountA.recordPractice(topicID: "fe_complement", correct: 0, total: 5)
        accountA.recordPractice(topicID: topic.id, correct: 6, total: 5)
        accountA.recordPractice(topicID: topic.id, correct: 0, total: 0)
        precondition(accountA.records.isEmpty)
        accountA.record(item, seconds: 42, duration: 85)
        let reloaded = LearningVideoProgressStore(accountID: "account-a", defaults: defaults)
        precondition(reloaded.watchedCount(for: topic) == 0)
        precondition(reloaded.practiceScores[topic.id]?.percentage == 80)
        precondition(reloaded.practiceScores[topic.id]?.fraction == 0.8)
        precondition(reloaded.practiceScores["fe_complement"]?.percentage == 0)
        precondition(reloaded.practiceScores[catalog.topics[1].id] == nil)
        precondition(reloaded.progress(for: item).seconds == 42)
        let accountB = LearningVideoProgressStore(accountID: "account-b", defaults: defaults)
        precondition(accountB.practiceScores.isEmpty)
        precondition(accountB.progress(for: item).seconds == 0)
        precondition(accountB.mostRecentUnfinished(in: catalog) == nil)
        precondition(reloaded.mostRecentUnfinished(in: catalog)?.id == item.id)
        reloaded.record(item, seconds: 85, duration: 85, ended: true)
        precondition(reloaded.watchedCount(for: topic) == 1)
        let clips = topic.items(shorts: true)
        for clip in clips.prefix(2) {
            reloaded.record(clip, seconds: clip.clip.seconds, duration: clip.clip.seconds, ended: true)
        }
        precondition(reloaded.watchedCount(for: topic) == 3)
        reloaded.recordPractice(topicID: clips[0].topicID, correct: 5, total: 5)
        let afterShort = LearningVideoProgressStore(accountID: "account-a", defaults: defaults)
        precondition(afterShort.practiceScores[topic.id]?.percentage == 100)
        precondition(afterShort.practiceScores["fe_complement"]?.percentage == 0)
        precondition(afterShort.watchedCount(for: topic) == 3)
        precondition(afterShort.watchedCount(for: catalog.topics[1]) == 0)
        print("PASS: watched totals and previous practice results, 0/80/100%, reload, topic and account isolation")
        precondition(LearningVideoProgressStore(accountID: "account-a", defaults: defaults).progress(for: item).completed)
        precondition(reloaded.mostRecentUnfinished(in: catalog) == nil)

        // Resume selection is based on dates, not the order of manifest topics.
        let laterMain = catalog.topics[1].items(shorts: false)[0]
        let short = catalog.shorts[0]
        var records: [String: LearningVideoProgress] = [
            item.id: legacy,
            laterMain.id: LearningVideoProgress(seconds: 20, completed: false, updatedAt: Date(timeIntervalSince1970: 100)),
            short.id: LearningVideoProgress(seconds: 8, completed: false, updatedAt: Date(timeIntervalSince1970: 200)),
            "removed.mp4": LearningVideoProgress(seconds: 10, completed: false, updatedAt: Date(timeIntervalSince1970: 300))
        ]
        let resumeKey = "learningVideo.progress.v1." + Data("resume-selection".utf8).base64EncodedString()
        func selectedResume() throws -> String? {
            defaults.set(try JSONEncoder().encode(records), forKey: resumeKey)
            return LearningVideoProgressStore(accountID: "resume-selection", defaults: defaults)
                .mostRecentUnfinished(in: catalog)?.id
        }
        let newest = try selectedResume()
        precondition(newest == short.id)
        records[short.id]?.completed = true
        let afterCompletion = try selectedResume()
        precondition(afterCompletion == laterMain.id)
        records[laterMain.id]?.seconds = laterMain.clip.seconds - 0.5
        let legacyFallback = try selectedResume()
        precondition(legacyFallback == item.id)
        records[item.id]?.seconds = 0
        let noResumableClips = try selectedResume()
        precondition(noResumableClips == nil)
        print("PASS: catalog, safe URLs, resume ordering, legacy records, completion, persistence and account isolation")
    }
}
