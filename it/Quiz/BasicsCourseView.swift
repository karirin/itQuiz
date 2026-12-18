#if DEBUG || BASICS_COURSE
import SwiftUI
import WebKit

#if DEBUG
@MainActor
private final class CourseSceneryPreview: ObservableObject {
    static let shared = CourseSceneryPreview()
    @Published var base = ""
    @Published var theme = ""
    @Published var time = ""

    var values: [String: String] { ["base": base, "theme": theme, "time": time] }

    func reset() {
        base = ""
        theme = ""
        time = ""
    }
}

struct CourseSceneryMenu: View {
    @ObservedObject private var preview = CourseSceneryPreview.shared

    var body: some View {
        Menu {
            Picker("背景", selection: $preview.base) {
                Text("現在のエリア").tag("")
                Text("赤い風車の丘").tag("windmill")
                Text("森の小道").tag("forest")
                Text("砦").tag("fortress")
                Text("鉱山").tag("mine")
                Text("水の都").tag("canal")
                Text("魔法の図書館").tag("library")
                Text("工房").tag("workshop")
                Text("城下町").tag("castleTown")
                Text("商人の街").tag("market")
                Text("王国").tag("kingdom")
                Text("未来都市").tag("future")
                Text("天空の城").tag("skyCastle")
            }
            Picker("季節とイベント", selection: $preview.theme) {
                Text("自動").tag("")
                Text("春").tag("spring")
                Text("夏").tag("summer")
                Text("秋").tag("autumn")
                Text("冬").tag("winter")
                Text("正月").tag("newYear")
                Text("夏祭り").tag("summerFestival")
                Text("ハロウィン").tag("halloween")
                Text("クリスマス").tag("christmas")
            }
            Picker("時間帯", selection: $preview.time) {
                Text("自動").tag("")
                Text("朝").tag("morning")
                Text("昼").tag("day")
                Text("夕方").tag("evening")
                Text("夜").tag("night")
            }
            Button("自動に戻す") { preview.reset() }
        } label: {
            Label("背景", systemImage: "sun.max")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .padding(8)
                .background(.black.opacity(0.72), in: Capsule())
                .frame(minHeight: 44)
        }
        .pickerStyle(.menu)
        .accessibilityLabel("背景を確認")
        .padding(.trailing, 8)
        .padding(.top, 64)
    }
}
#endif

private func basicsProgressKey(_ userID: String?) -> String {
    if let userID { return "basics.course.hardware.v1." + userID }
#if DEBUG
    return "basics.course.hardware.debug.guest.v1"
#else
    return "basics.course.hardware.guest.v1"
#endif
}

#if DEBUG
// Mirrors areaLessons and topicVersion in ITBasics.bundle/course.js.
private struct DebugBasicsProgress {
    static let areas = ["赤い風車の丘", "森の小道", "砦", "鉱山", "水の都",
                        "魔法の図書館", "工房", "城下町", "商人の街", "王国", "未来都市", "天空の城"]
    static let unlimitedKey = "basics.debug.unlimited"
    static let revisionKey = "basics.debug.revision"
    let area: Int
    private var groups: Range<Int> {
        let meadow = BasicsTreasure.meadow.count
        if area == 0 { return 0..<meadow }
        let count = (BasicsTreasure.rewards.count - meadow) / (Self.areas.count - 1)
        let start = meadow + (area - 1) * count
        return start..<(start + count)
    }
    private var openingCount: Int { area == 0 ? 1 : 0 }
    private static let openingGroup = 1000 // course.js openingGroup
    var count: Int { groups.count * 2 + openingCount }
    private var version: Int { area == 0 ? 7 : 8 }
    private typealias Object = [String: Any]
    private let key: String
    private var saved: Object
    private var topics: Object { saved["progress"] as? Object ?? [:] }

    init(userID: String?, selecting selection: Int? = nil) {
        key = basicsProgressKey(userID)
        let value = UserDefaults.standard.string(forKey: key) ?? "{}"
        let data = try? JSONSerialization.jsonObject(with: Data(value.utf8)) as? Object
        saved = data ?? [:]
        let index = selection ?? saved["area"] as? Int ?? 0
        area = Self.areas.indices.contains(index) ? index : 0
    }

    var position: Int {
        if area == 0, (topics[String(Self.openingGroup)] as? Object)?["done"] as? Int != 1 { return 1 }
        for (offset, group) in groups.enumerated() {
            let topic = topics[String(group)] as? Object
            let done = topic?["done"] as? Int ?? 0
            let completed = topic?["v"] as? Int == version - 1 ? (done == 5 ? 2 : done >= 3 ? 1 : 0) : done
            if completed < 2 { return openingCount + offset * 2 + max(0, completed) + 1 }
        }
        return count
    }

    mutating func move(to position: Int) -> Bool {
        guard saved.isEmpty || saved["version"] as? String == "hardware-1",
              (1...count).contains(position) else { return false }
        var progress = topics
        let offsetInPairs = max(0, position - 1 - openingCount)
        if area == 0 {
            progress[String(Self.openingGroup)] = ["v": 1, "done": position > 1 ? 1 : 0]
        }
        for (offset, group) in groups.enumerated() {
            let old = progress[String(group)] as? Object
            let done = min(2, max(0, offsetInPairs - offset * 2))
            progress[String(group)] = ["v": version, "done": done,
                                       "claimed": old?["claimed"] as? Bool == true,
                                       "reviewed": done == 2 && old?["reviewed"] as? Bool == true]
        }
        // Re-entering a reset lesson should test the normal stamina charge.
        if var stamina = saved["stamina"] as? Object, let started = stamina["started"] as? [Int] {
            let first = BasicsTreasure.meadow.count * 2
            let base = area == 0 ? 0 : first + (groups.lowerBound - BasicsTreasure.meadow.count) * 5
            let stride = area == 0 ? 2 : 5
            let secondLesson = area == 0 ? 1 : 3
            let start = base + offsetInPairs / 2 * stride + offsetInPairs % 2 * secondLesson
            stamina["started"] = started.filter { $0 < start || $0 >= base + groups.count * stride }
            saved["stamina"] = stamina
        }
        saved["version"] = "hardware-1"
        saved["area"] = area
        saved["chapter"] = area == 0 && position == 1 ? Self.openingGroup : groups.lowerBound + offsetInPairs / 2
        saved["progress"] = progress
        guard let data = try? JSONSerialization.data(withJSONObject: saved), data.count < 65536 else { return false }
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: key)
        return true
    }
}

struct DebugBasicsSettings: View {
    let userID: String?
    @AppStorage(DebugBasicsProgress.unlimitedKey) private var unlimited = true
    @AppStorage(DebugBasicsProgress.revisionKey) private var revision = 0
    @State private var area = 0
    @State private var position = 1
    @State private var message: String?

    var body: some View {
        let areas = DebugBasicsProgress.areas
        let progress = DebugBasicsProgress(userID: userID, selecting: area)
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink {
                BasicsCourseView(userID: userID)
            } label: {
                Label("基礎から学ぶ", systemImage: "leaf.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("settings.debug.basics")
            Divider()
            Toggle("スタミナ無制限", isOn: $unlimited)
                .accessibilityIdentifier("settings.debug.basics.unlimited")
            Picker("エリア", selection: Binding(get: { area }, set: { index in
                area = index
                position = DebugBasicsProgress(userID: userID, selecting: index).position
                message = nil
            })) {
                ForEach(areas.indices, id: \.self) { index in
                    Text(areas[index]).tag(index)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Stepper("現在地　\(position) / \(progress.count) コマ", value: $position, in: 1...progress.count)
                .onChange(of: position) { _ in message = nil }
            Text("選んだエリアでは、指定したコマより前はクリア済み、指定したコマ以降は未挑戦になります。宝箱の受け取り履歴は残ります。")
                .font(.caption)
                .foregroundColor(.secondary)
            Button {
                var latest = DebugBasicsProgress(userID: userID, selecting: area)
                if latest.move(to: position) {
                    revision += 1
                    message = "\(areas[area])の\(position)コマ目に移動しました"
                } else {
                    message = "現在地を保存できませんでした"
                }
            } label: {
                Text("現在地を設定").frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("settings.debug.basics.move")
            if let message { Text(message).font(.caption) }
        }
        .padding(20)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .onAppear {
            let current = DebugBasicsProgress(userID: userID)
            area = current.area
            position = current.position
            message = nil
        }
    }
}
#endif

/// Lesson progress is local. Treasure uses the account’s reward queue.
struct BasicsCourseView: View {
    @Environment(\.dismiss) private var dismiss
    let userID: String?
    var otomoName = ""
    var otomoAttack = 0
    var otomoHP = 100
    var home: BasicsHomeSession? = nil
    var homeExpanded = false
    var homeLoading = false
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var appState = AppState.shared

#if DEBUG
    @AppStorage(DebugBasicsProgress.unlimitedKey) private var unlimited = true
    @AppStorage(DebugBasicsProgress.revisionKey) private var revision = 0
#else
    private var unlimited: Bool {
        // Do not charge a subscriber while StoreKit is still resolving the plan.
        return appState.isSubscribed || !appState.hasResolvedSubscriptionState
    }
#endif

    @State private var failed = false
    @State private var inBattle = false
    @State private var destination = QuestDestination(.basicsAreas)
    @Environment(\.basicsBattlePresented) private var tabBattle
    @State private var backdrop: CourseBackdrop?
    @State private var showStaminaPremium = false
    @State private var treasure: BasicsTreasureSession?
    @State private var skillEffect: CourseSkillEffect?

    private var companion: CourseCompanion {
        if !otomoName.isEmpty { return CourseCompanion(name: otomoName, attack: otomoAttack, maxHP: otomoHP) }
        // The developer settings entry can open the course before the home profile loads.
        let selected = authManager.avatars.first { $0.usedFlag == 1 }
            ?? authManager.cachedOwnedAvatars?.first { $0.usedFlag == 1 }
        return CourseCompanion(name: selected?.name ?? "", attack: selected?.effectiveAttack ?? 20,
                               maxHP: 100 + max(0, authManager.level - 1) * 10 + (selected?.effectiveHealth ?? 0))
    }

    var body: some View {
        if home != nil {
            course
                .toolbar(.hidden, for: .navigationBar)
        } else {
            navigationCourse
        }
    }

    private var course: some View {
        Group {
            if !failed, let folder = Bundle.main.url(forResource: "ITBasics", withExtension: "bundle") {
                BasicsCoursePage(home: home, folder: folder, userID: userID, companion: companion, unlimited: unlimited,
                                 failed: $failed, inBattle: $inBattle, destination: $destination, backdrop: $backdrop, treasure: $treasure, showStaminaPremium: $showStaminaPremium, skillEffect: $skillEffect)
#if DEBUG
                    .id(revision)
#endif
                    .overlay {
                        if let skillEffect { skillEffect.allowsHitTesting(false) }
                    }
                    // The map scrolls behind the navigation bar. WebKit keeps its controls in the safe area.
                    .ignoresSafeArea(.container, edges: home != nil || inBattle || backdrop != nil ? .vertical : .bottom)
                    .overlay {
                        if homeLoading { SlimeFullScreenLoadingView() }
                    }
            } else {
                VStack(spacing: 16) {
                    Text("教材を開けませんでした")
                    Button("もう一度開く") {
                        generateHapticFeedback()
                        AudioManager.shared.playSound()
                        failed = false
                    }
                }
            }
        }
        .background {
            if let backdrop {
                // Use a single crop behind both the navigation bar and the scrolling path.
                GeometryReader { proxy in
                    Image(uiImage: backdrop.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
                .ignoresSafeArea(edges: .vertical)
                .allowsHitTesting(false)
            }
        }
#if DEBUG
        .overlay(alignment: .topTrailing) {
            if home == nil || homeExpanded { CourseSceneryMenu() }
        }
#endif
        .questDestination(home != nil && !homeExpanded ? QuestDestination(.home) : destination)
        .sheet(isPresented: $showStaminaPremium) {
            PreView(audioManager: .shared, source: .quiz)
                .environmentObject(appState)
        }
        .fullScreenCover(item: $treasure) { BasicsTreasureScreen(session: $0) }
        .onChange(of: failed) { if $0 { destination = QuestDestination(.basicsAreas); backdrop = nil; inBattle = false; skillEffect = nil } }
        .onChange(of: inBattle) { if home == nil { tabBattle.wrappedValue = $0 } }
        .onChange(of: failed) { if $0 { home?.reset() } }
        .onAppear {
            if home == nil { tabBattle.wrappedValue = inBattle }
            if userID != nil && companion.name.isEmpty { authManager.fetchAvatars {} }
        }
        .onDisappear { if home == nil { tabBattle.wrappedValue = false } }
    }

    private var navigationCourse: some View {
        course
        .navigationTitle(backdrop?.title ?? "基礎から学ぶ")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            if let backdrop {
                ToolbarItem(placement: .principal) {
                    Text(backdrop.title)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .accessibilityAddTraits(.isHeader)
                }
            }
            if !inBattle {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        generateHapticFeedback()
                        AudioManager.shared.playSound()
                        if let backdrop { backdrop.showAreas() } else { dismiss() }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel(backdrop == nil ? "戻る" : "エリア一覧に戻る")
                    .accessibilityIdentifier(backdrop == nil ? "basics.back" : "basics.backToAreas")
                }
            }
        }
        .interactiveSwipeBackEnabled(!inBattle, onBack: backdrop?.showAreas)
        .toolbarBackground(backdrop == nil ? .automatic : .hidden, for: .navigationBar)
        .toolbarColorScheme(backdrop?.barScheme, for: .navigationBar)
        .toolbar(inBattle ? .hidden : .visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .accessibilityIdentifier("basics.course")
    }
}

private struct CourseBackdrop {
    let title: String
    let image: UIImage
    let barScheme: ColorScheme
    let showAreas: () -> Void

    init?(path: [String: String], folder: URL, webView: WKWebView) {
        guard let title = path["title"], let file = path["art"],
              file == (file as NSString).lastPathComponent, file.hasSuffix(".jpeg"),
              let image = UIImage(contentsOfFile: folder.appendingPathComponent(file).path) else { return nil }
        self.title = title
        self.image = image
        showAreas = { [weak webView] in
            webView?.evaluateJavaScript("window.showCourseAreas()")
        }
        let night = file.hasSuffix("-night.jpeg") && !file.hasPrefix("forest-") && !file.hasPrefix("windmill-")
        let dark = night || file.hasPrefix("mine-") || file.hasPrefix("library-") || file.hasPrefix("kingdom-")
        barScheme = dark ? .dark : .light
    }
}

/// Use the same two overlays as QuizView, anchored to the live WebKit battle layout.
private struct CourseSkillEffect: View {
    let event: OtomoSkillActivation
    let enemy: CGRect
    let player: CGRect

    init?(event: OtomoSkillActivation, layout: [String: Any]) {
        // The course viewport is fixed at scale 1. CSS pixels map to WebView points.
        func frame(_ key: String) -> CGRect? {
            guard let values = layout[key] as? [Double], values.count == 4,
                  values.allSatisfy({ $0.isFinite }), values[2] > 0, values[3] > 0 else { return nil }
            return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
        }
        guard let enemy = frame("enemy"), let player = frame("player") else { return nil }
        self.event = event
        self.enemy = enemy
        self.player = player
    }

    var body: some View {
        GeometryReader { _ in
            OtomoSkillOverlay(activation: event, placement: .enemy, showsFollowupDamage: false, feedbackBackdrop: true)
                .frame(width: enemy.width, height: enemy.height)
                .position(x: enemy.midX, y: enemy.midY)
            OtomoSkillOverlay(activation: event, placement: .player, feedbackBackdrop: true)
                .frame(width: player.width, height: player.height)
                .position(x: player.midX, y: player.midY)
        }
    }
}

private struct CourseCompanion: Equatable {
    let name: String
    let attack: Int
    let maxHP: Int

    var skill: OtomoSkill? { OtomoSkill(companionName: name.isEmpty ? "ピョン吉" : name) }

    // Replay the short lesson so resuming preserves streaks and per-battle limits.
    // One normal hit is 100 units, so the queued follow-up gives its percentage
    // without applying extra damage to the lesson's only enemy.
    func battleResult(_ body: Any) -> (values: [String: Int], event: OtomoSkillActivation?)? {
        guard let skill, let request = body as? [String: Any],
              request["skill"] as? String == skill.rawValue,
              let total = request["total"] as? Int, (1...100).contains(total),
              let turns = request["turns"] as? [[Int]], (1...24).contains(turns.count) else { return nil }
        // Keep the starting HP for replay even if the profile changes mid-lesson.
        let startingHP = request["maxHealth"] as? Int ?? maxHP
        guard (1...1_000_000).contains(startingHP) else { return nil }
        var battle = OtomoBattle(skill: skill, maxHP: startingHP)
        var latest: OtomoBattleOutcome?
        var event: OtomoSkillActivation?
        var reduction = 0
        for (index, entry) in turns.enumerated() {
            // The fourth value records a tap after this answer, before the next one.
            // Older three-value saves already spent each charge automatically.
            let legacy = entry.count == 3
            guard legacy || (entry.count == 4 && (0...1).contains(entry[3])),
                  (1...startingHP).contains(entry[0]), (1...total).contains(entry[1]) else { return nil }
            let turn = OtomoBattleTurn(hp: entry[0], maxHP: startingHP, attack: 100,
                                       enemyHP: entry[1] * 100, enemyMaxHP: total * 100, enemyID: 0)
            let result: OtomoBattleOutcome
            switch entry[2] {
            case (-startingHP)...0:
                result = battle.miss(turn, damage: -entry[2])
                reduction = 0
            case 1, 3:
                result = battle.correct(turn, damage: entry[2] * 100, storesSkillCharge: true)
            default: return nil
            }
            latest = result
            event = battle.activation
            if legacy ? battle.canUseChargedAttack : entry[3] == 1 {
                guard result.hp > 0, result.enemyHP > 0, let charge = battle.takeChargedAttack() else { return nil }
                reduction = max(reduction, min(10, max(1, (charge.damage + 5) / 10)))
                // A tap must not replay healing, shield or other effects from the answer.
                var visual = OtomoBattleOutcome(hp: result.hp, enemyHP: result.enemyHP)
                visual.followup = charge.damage
                visual.hitCount = charge.hitCount
                event = visual.activation(for: skill, step: index + 1, phase: charge.phase)
            }
        }
        guard let result = latest else { return nil }
        var values = ["hp": result.hp, "shield": battle.shield, "incoming": result.incoming,
                      "recovered": result.recovered, "prevented": result.prevented,
                      "shieldGained": result.shieldGained, "survived": result.survived ? 1 : 0,
                      "reduction": reduction, "ready": battle.canUseChargedAttack && result.enemyHP > 0 && result.hp > 0 ? 1 : 0]
        values["gauge"] = battle.attackGaugeProgress.map { Int($0 * 100) }
        return (values, event)
    }

    // Only send the two poses used by the course. Never put artwork into saved progress.
    @MainActor
    func payload() -> [String: Any] {
        let asset = OtomoArtwork.imageName(for: name)
        var data: [String: Any] = ["name": name, "attack": attack, "maxHealth": maxHP]
        if let skill {
            data["skill"] = skill.rawValue
            data["skillTitle"] = skill.details.title
            let initial = OtomoBattle(skill: skill, maxHP: maxHP)
            data["initialShield"] = initial.shield
            data["hasGauge"] = initial.attackGaugeProgress != nil
        }
        for (key, imageName) in [("idle", asset), ("strike", asset + "-attack")] {
            guard !asset.isEmpty, let image = UIImage(named: imageName) else { continue }
            let size = CGSize(width: 224, height: 224)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let png = UIGraphicsImageRenderer(size: size, format: format).pngData { _ in
                let scale = size.width / max(image.size.width, image.size.height)
                let width = image.size.width * scale, height = image.size.height * scale
                image.draw(in: CGRect(x: (size.width - width) / 2, y: size.height - height, width: width, height: height))
            }
            data[key] = "data:image/png;base64," + png.base64EncodedString()
        }
        return data
    }
}

private struct BasicsCoursePage: UIViewRepresentable {
#if DEBUG
    @ObservedObject var preview = CourseSceneryPreview.shared
#endif
    let home: BasicsHomeSession?
    let folder: URL
    let userID: String?
    let companion: CourseCompanion
    let unlimited: Bool
    @Binding var failed: Bool
    @Binding var inBattle: Bool
    @Binding var destination: QuestDestination
    @Binding var backdrop: CourseBackdrop?
    @Binding var treasure: BasicsTreasureSession?
    @Binding var showStaminaPremium: Bool
    @Binding var skillEffect: CourseSkillEffect?

    func makeCoordinator() -> Coordinator {
        Coordinator(page: folder.appendingPathComponent("index.html"), userID: userID, companion: companion, unlimited: unlimited,
                    failed: $failed, inBattle: $inBattle, destination: $destination, backdrop: $backdrop, skillEffect: $skillEffect, treasure: $treasure, showStaminaPremium: $showStaminaPremium)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let coordinator = context.coordinator
        if let home {
            coordinator.home = home
            configuration.userContentController.add(coordinator, name: "courseHome")
        }
        configuration.userContentController.add(coordinator, name: "courseScreen")
        configuration.userContentController.add(coordinator, name: "courseProgress")
        configuration.userContentController.add(coordinator, name: "courseHaptics")
        configuration.userContentController.add(coordinator, name: "coursePath")
        configuration.userContentController.add(coordinator, name: "coursePremium")
        configuration.userContentController.add(coordinator, name: "courseFullscreen")
        configuration.userContentController.add(coordinator, name: "courseSkill")
        configuration.userContentController.addScriptMessageHandler(coordinator, contentWorld: .page, name: "courseBattle")
        if userID != nil && !InitialTutorialLaunchGate.previewLesson {
            configuration.userContentController.addScriptMessageHandler(coordinator, contentWorld: .page, name: "courseClear")
        }
        configuration.userContentController.addScriptMessageHandler(coordinator, contentWorld: .page, name: "courseReward")
        configuration.userContentController.addScriptMessageHandler(coordinator, contentWorld: .page, name: "courseTreasure")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.alwaysBounceVertical = false
        view.navigationDelegate = coordinator
        coordinator.load(view)
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if #available(iOS 26.0, *) {
            uiView.scrollView.topEdgeEffect.isHidden = home != nil || backdrop != nil
        }
#if DEBUG
        context.coordinator.updateScenery(preview.values, in: uiView)
#endif
        context.coordinator.update(companion, unlimited: unlimited, in: uiView)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.configuration.userContentController.removeAllScriptMessageHandlers()
        uiView.navigationDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply {
        weak var home: BasicsHomeSession?
        private let page: URL
        private let pathFeedback = UISelectionFeedbackGenerator()
        private let showStaminaPremium: Binding<Bool>
        private let treasure: Binding<BasicsTreasureSession?>
        private let userID: String?
        private let progressKey: String
#if DEBUG
        private let revision = UserDefaults.standard.integer(forKey: DebugBasicsProgress.revisionKey)
#endif
        private var progress: String?
        private var failed: Binding<Bool>
        private let inBattle: Binding<Bool>
        private let destination: Binding<QuestDestination>
        private let backdrop: Binding<CourseBackdrop?>
        private let skillEffect: Binding<CourseSkillEffect?>
        private var pendingEffect: OtomoSkillActivation?
        private var companion: CourseCompanion
        private var delivered: CourseCompanion?
        private var unlimited: Bool
#if DEBUG
        private var deliveredScenery: [String: String]?

        func updateScenery(_ scenery: [String: String], in webView: WKWebView) {
            guard !webView.isLoading, isCourse(webView.url), deliveredScenery != scenery else { return }
            deliveredScenery = scenery
            webView.callAsyncJavaScript("window.setCourseScenery(scenery)",
                                        arguments: ["scenery": scenery], in: nil, in: .page, completionHandler: nil)
        }
#endif
        private var deliveredUnlimited: Bool?
        private lazy var reward = Reward()
        private var showingReward = false

        init(page: URL, userID: String?, companion: CourseCompanion, unlimited: Bool, failed: Binding<Bool>,
             inBattle: Binding<Bool>, destination: Binding<QuestDestination>, backdrop: Binding<CourseBackdrop?>, skillEffect: Binding<CourseSkillEffect?>,
             treasure: Binding<BasicsTreasureSession?>, showStaminaPremium: Binding<Bool>) {
            self.showStaminaPremium = showStaminaPremium
            self.userID = userID
            self.treasure = treasure
            self.page = page
            self.companion = companion
            self.unlimited = unlimited
            // Keep the former photo course intact. Stage numbers now refer to different material.
            let key = basicsProgressKey(userID)
            progressKey = key
            progress = InitialTutorialLaunchGate.previewLesson ? nil : UserDefaults.standard.string(forKey: key)
            self.failed = failed
            self.inBattle = inBattle
            self.destination = destination
            self.backdrop = backdrop
            self.skillEffect = skillEffect
        }

        private func saveProgress(_ value: String) {
#if DEBUG
            // A replaced WebView may still deliver a queued save.
            guard revision == UserDefaults.standard.integer(forKey: DebugBasicsProgress.revisionKey) else { return }
#endif
            progress = value
            if !InitialTutorialLaunchGate.previewLesson { UserDefaults.standard.set(value, forKey: progressKey) }
        }

        func load(_ webView: WKWebView) {
            let controller = webView.configuration.userContentController
            controller.removeAllUserScripts()
            deliveredUnlimited = unlimited
            controller.addUserScript(WKUserScript(source: "window.courseUnlimited = \(unlimited)",
                                                   injectionTime: .atDocumentStart, forMainFrameOnly: true))
            let chests = BasicsTreasure.rewards.enumerated().map { group, kind in
                let variant = BasicsTreasure.variant(at: group)
                return ["art": variant?.rawValue ?? kind.rawValue, "title": variant?.title ?? kind.title]
            }
            if let json = try? JSONSerialization.data(withJSONObject: chests) {
                let source = "window.courseChests = " + String(decoding: json, as: UTF8.self)
                controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            }
            if let json = try? JSONSerialization.data(withJSONObject: companion.payload()) {
                let source = "window.courseCompanion = " + String(decoding: json, as: UTF8.self)
                controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
                delivered = companion
            }
            if let progress {
                let encoded = Data(progress.utf8).base64EncodedString()
                let source = "window.courseState = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('\(encoded)'), c => c.charCodeAt(0))))"
                controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            }
            webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }

        func update(_ selection: CourseCompanion, unlimited: Bool, in webView: WKWebView) {
            companion = selection
            self.unlimited = unlimited
            guard !webView.isLoading, isCourse(webView.url) else { return }
            if deliveredUnlimited != unlimited {
                deliveredUnlimited = unlimited
                webView.evaluateJavaScript("window.setCourseUnlimited(\(unlimited))")
            }
            guard delivered != selection else { return }
            delivered = selection
            webView.callAsyncJavaScript("window.setCourseCompanion(selection)", arguments: ["selection": selection.payload()],
                                        in: nil, in: .page, completionHandler: nil)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
#if DEBUG
            deliveredScenery = nil
            updateScenery(CourseSceneryPreview.shared.values, in: webView)
#endif
            update(companion, unlimited: unlimited, in: webView)
        }

        private func isCourse(_ url: URL?) -> Bool {
            guard let url, url.isFileURL else { return false }
            return url.standardizedFileURL.path == page.standardizedFileURL.path
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(isCourse(navigationAction.request.url) ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { failed.wrappedValue = true }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            backdrop.wrappedValue = nil
            inBattle.wrappedValue = false
            skillEffect.wrappedValue = nil
            treasure.wrappedValue?.finish()
            treasure.wrappedValue = nil
            load(webView)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                   replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
            guard message.frameInfo.isMainFrame, isCourse(message.webView?.url) else {
                replyHandler(nil, "Invalid course page")
                return
            }
            if message.name == "courseClear" {
                let auth = AuthManager.shared
                guard !InitialTutorialLaunchGate.previewLesson, let userID, userID == auth.currentUserId,
                      let data = message.body as? [String: Any],
                      let session = data["session"] as? String, UUID(uuidString: session) != nil,
                      let tier = data["tier"] as? Int, (0...2).contains(tier),
                      let correct = data["correct"] as? Int, (0...100).contains(correct),
                      let missed = data["missed"] as? Int, (0...100).contains(missed) else {
                    replyHandler(nil, "Invalid lesson reward")
                    return
                }
                let coins = (10 + tier * 10) * auth.rewardFlag
                let experience = (20 + tier * 10) * auth.rewardFlag
                let points = correct * OtomoExperienceAward.experience(forCorrectAnswer: true)
                    + missed * OtomoExperienceAward.experience(forCorrectAnswer: false)
                let award = OtomoExperienceAward(name: companion.name, experience: points)
                guard auth.enqueueQuizReward(sessionID: "basics-" + session, userID: userID,
                                             experience: experience, coins: coins, otomoAward: award) else {
                    replyHandler(nil, "Could not save lesson reward")
                    return
                }
                replyHandler(["coins": coins, "experience": experience, "otomo": award?.experience ?? 0], nil)
                return
            }
            if message.name == "courseTreasure" {
                guard let userID, userID == AuthManager.shared.currentUserId else {
                    replyHandler(nil, "Sign-in required")
                    return
                }
                guard treasure.wrappedValue == nil, !showingReward,
                      message.webView?.window?.windowScene?.activationState == .foregroundActive,
                      let group = message.body as? Int,
                      let claimed = BasicsTreasure.claiming(group, progress: progress),
                      let chest = BasicsTreasure(group: group, userID: userID) else {
                    replyHandler(false, nil)
                    return
                }
                treasure.wrappedValue = BasicsTreasureSession(chest: chest, folder: page.deletingLastPathComponent()) { [weak self] opened in
                    // Persist before returning to WebKit, even if its process is interrupted during the reveal.
                    if opened { self?.saveProgress(claimed) }
                    replyHandler(opened, nil)
                }
                return
            }
            if message.name == "courseReward" {
                guard !unlimited, !showingReward, AppState.shared.shouldShowAds, !AppState.shared.isSubscribed,
                      message.webView?.window?.windowScene?.activationState == .foregroundActive,
                      let action = message.body as? String else { replyHandler(false, nil); return }
                if action == "prepare" {
                    reward.LoadReward()
                    replyHandler(false, nil)
                } else if action == "watch" {
                    showingReward = true
                    reward.showCourseReward { [weak self] earned in
                        self?.showingReward = false
                        replyHandler(earned, nil)
                    }
                } else { replyHandler(false, nil) }
                return
            }
            guard message.name == "courseBattle" else { replyHandler(nil, "Unknown request"); return }
            let result = companion.battleResult(message.body)
            pendingEffect = result?.event
            replyHandler(result?.values ?? [:], nil)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let webView = message.webView, isCourse(webView.url) else { return }
            if message.name == "coursePremium" {
                guard !unlimited, !showingReward, treasure.wrappedValue == nil else { return }
                showStaminaPremium.wrappedValue = true
                return
            }
            if message.name == "courseScreen" {
                guard let key = message.body as? String, let value = QuestDestination(courseKey: key) else { return }
                destination.wrappedValue = value
                return
            }
            if message.name == "courseFullscreen", let active = message.body as? Bool {
                inBattle.wrappedValue = active
                return
            }
            if message.name == "courseSkill" {
                let layout = message.body as? [String: Any] ?? [:]
                let phase = layout["phase"] as? String
                var effect = phase == "impact" ? pendingEffect : nil
                pendingEffect = nil
                if phase == "opening", let skill = companion.skill,
                   let opening = OtomoBattle(skill: skill, maxHP: companion.maxHP).activation {
                    effect = opening
                }
                guard let effect, effect.skill == companion.skill,
                      webView.window?.windowScene?.activationState == .foregroundActive else {
                    skillEffect.wrappedValue = nil
                    return
                }
                skillEffect.wrappedValue = CourseSkillEffect(event: effect, layout: layout)
                return
            }
            if message.name == "courseHome" {
                home?.receive(message.body, in: webView)
                return
            }
            if message.name == "coursePath" {
                backdrop.wrappedValue = (message.body as? [String: String]).flatMap {
                    CourseBackdrop(path: $0, folder: page.deletingLastPathComponent(), webView: webView)
                }
                return
            }
            guard let value = message.body as? String else { return }
            if message.name == "courseProgress" {
                guard value.utf8.count < 65536,
                      (try? JSONSerialization.jsonObject(with: Data(value.utf8))) is [String: Any] else { return }
                saveProgress(value)
                return
            }
            guard message.webView?.window?.windowScene?.activationState == .foregroundActive else { return }
            switch value {
            case "tap": AudioManager.shared.playSound()
            case "correct", "battleCorrect": AudioManager.shared.playCorrectSound()
            case "miss", "battleMiss": AudioManager.shared.playUnCorrectSound()
            case "attack", "special": AudioManager.shared.playAttackSound()
            case "hurt": AudioManager.shared.playMonsterAttackSound()
            case "victory": AudioManager.shared.playGameClearSound()
            case "gameOver": AudioManager.shared.playGameOverSound()
            default: break
            }
            switch value {
            case "pathTick":
                pathFeedback.selectionChanged()
                pathFeedback.prepare()
            case "tap", "correct": UIImpactFeedbackGenerator(style: .light).impactOccurred()
            case "attack": UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.75)
            case "special": UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            case "hurt", "miss": UINotificationFeedbackGenerator().notificationOccurred(.warning)
            case "victory": UINotificationFeedbackGenerator().notificationOccurred(.success)
            default: break
            }
        }
    }
}

struct BasicsCoursePreview: PreviewProvider {
    static var previews: some View {
        NavigationStack { BasicsCourseView(userID: nil) }
    }
}
#endif
