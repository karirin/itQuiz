#if DEBUG
import SwiftUI

/// Exercises the production renderers with an empty image cache, without a live account.
struct R2ArtworkQAPreview: View {
    @State private var result = "確認中"
    private let objects: [String: R2ArtworkObject] = {
        guard let data = NSDataAsset(name: "R2ArtworkManifest")?.data else { return [:] }
        return (try? JSONDecoder().decode([String: R2ArtworkObject].self, from: data)) ?? [:]
    }()
    private var banner: String {
        objects.keys.sorted().first { $0.hasPrefix("limited-banner-") } ?? "StandardGachaSceneBackground"
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("軽量画像の表示確認").font(.headline)
            Text(result).font(.caption).accessibilityIdentifier("qa.result")
            HStack {
                tile("ホーム") { HomeH1Background(anchorY: nil, isMotionEnabled: false) }
                tile("問題演習") {
                    ZStack {
                        QuizBackgroundView(imageName: "itBasicBattleBackground", isMotionEnabled: false)
                        R2Artwork("itBasicMonster1").scaledToFit().padding(20)
                    }
                }
            }
            HStack {
                tile("ストーリー") { R2Artwork("StoryChapter2Background").scaledToFill() }
                tile("ガチャ") { R2Artwork(banner).scaledToFit() }
            }
        }
        .padding()
        .background(Color(white: 0.12))
        .foregroundColor(.white)
        .task { await verify() }
    }

    private func tile<Content: View>(_ title: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        VStack {
            Text(title).font(.subheadline)
            GeometryReader { geometry in
                content().frame(width: geometry.size.width, height: geometry.size.height).clipped()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("qa.tile.\(title)")
    }

    @MainActor private func verify() async {
        let offline = ProcessInfo.processInfo.arguments.contains("-ForceOfflineMode")
        let stopped = ProcessInfo.processInfo.arguments.contains("-R2QAStopArtwork")
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ITQuestR2Artwork-v1")
        let cachedFiles = (try? FileManager.default.contentsOfDirectory(atPath: cache.path)) ?? []
        let names = ["HomeH1BackgroundMeadow", "itBasicBattleBackground", "itBasicMonster1",
                     "StoryChapter2Background", banner]
        var failures = names.filter { UIImage(named: $0)?.cgImage == nil }
        if objects.isEmpty { failures.append("manifest") }
        if !cachedFiles.isEmpty { failures.append("initial-cache-not-empty") }
        for name in names {
            // Already-small original images remain bundled and need no remote entry.
            guard let object = objects[name] else { continue }
            let downloaded = await R2ArtworkLoader.shared.imageData(for: object, allowsDownload: !offline)
            if offline || stopped {
                if downloaded != nil { failures.append("unexpected-download:\(name)") }
            } else if downloaded == nil {
                failures.append("online-download:\(name)")
            }
        }
        let report: [String: Any] = ["offline": offline, "stopped": stopped,
                                     "initialCacheFiles": cachedFiles.count, "images": names,
                                     "bundledOnlyImages": names.filter { objects[$0] == nil },
                                     "manifestCount": objects.count, "failures": failures]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? data.write(to: documents.appendingPathComponent("r2-artwork-qa.json"), options: .atomic)
        }
        result = failures.isEmpty ? "PASS: \(names.count)画像・キャッシュ0件" : "FAIL: \(failures.joined(separator: ","))"
        NSLog("R2_QA_RESULT %@", result)
    }
}
#endif
