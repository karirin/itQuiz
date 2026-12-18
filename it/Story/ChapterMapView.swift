import SwiftUI

// MARK: - Theme

/// Colors and landmark symbols for one chapter's map.
struct ChapterMapStyle {
    let ground: Color
    let patch: Color
    let highlight: Color
    let water: Color
    let wave: Color
    let trail: Color
    let edge: Color
    let badge: Color
    let accent: Color
    let villageSymbol: String
    let shrineSymbol: String
    let exitSymbol: String

    static func style(for theme: ChapterMapTheme) -> ChapterMapStyle {
        let a = AdventurePalette.adaptive
        switch theme {
        case .islands:
            return .init(ground: a(0x7EC3CE, 0x2D5F6B), patch: a(0xF1E2B6, 0x8E8160), highlight: a(0xA9CB8A, 0x5D7E4C),
                         water: a(0x5FAFC0, 0x22505D), wave: a(0xD7F0F2, 0x6A9AA3), trail: a(0xF8ECCB, 0xB4A47C),
                         edge: a(0xB98F5E, 0x7A6040), badge: Color(hex: "2F7F95"), accent: Color(hex: "E8B24A"),
                         villageSymbol: "house.lodge.fill", shrineSymbol: "water.waves", exitSymbol: "sailboat.fill")
        case .desert:
            return .init(ground: a(0xE8CD95, 0x7D6842), patch: a(0xDDB874, 0x6E5A36), highlight: a(0xF4E3B6, 0x8F7C55),
                         water: a(0x6FC0BC, 0x2F6967), wave: a(0xCDEDE7, 0x6E9F99), trail: a(0xFFF4D8, 0xB9A783),
                         edge: a(0xB3874C, 0x6D5230), badge: Color(hex: "A8683A"), accent: Color(hex: "F2C66B"),
                         villageSymbol: "tent.2.fill", shrineSymbol: "hourglass", exitSymbol: "figure.hiking")
        case .mountains:
            return .init(ground: a(0xB9C3A7, 0x4D5948), patch: a(0x8E8A80, 0x55524B), highlight: a(0xF4F6F4, 0x9EA6A2),
                         water: a(0x86B9CF, 0x3A6577), wave: a(0xDCEEF4, 0x7FA1AE), trail: a(0xF0E6CF, 0xAA9F86),
                         edge: a(0x8A7759, 0x5B4E39), badge: Color(hex: "6C6A8E"), accent: Color(hex: "D9AE4F"),
                         villageSymbol: "hammer.fill", shrineSymbol: "gearshape.2.fill", exitSymbol: "road.lanes")
        case .capital:
            return .init(ground: a(0xDCD0BB, 0x5E574B), patch: a(0xC4A98A, 0x725F4B), highlight: a(0xA6C08F, 0x55704A),
                         water: a(0x87B8D0, 0x355F75), wave: a(0xDDEFF6, 0x7AA0B2), trail: a(0xF8F0DF, 0xB3A88F),
                         edge: a(0xA08868, 0x67563F), badge: Color(hex: "8C4F6B"), accent: Color(hex: "E5BE5C"),
                         villageSymbol: "building.2.fill", shrineSymbol: "books.vertical.fill", exitSymbol: "envelope.fill")
        }
    }

    func symbol(for kind: AdventureNodeKind, cleared: Bool) -> String {
        switch kind {
        case .village: return villageSymbol
        case .camp: return "tent.fill"
        case .shrine: return cleared ? "key.fill" : shrineSymbol
        case .bridge: return cleared ? "lock.open.fill" : "lock.fill"
        case .port: return exitSymbol
        case .road: return "circle.fill"
        case .treasure: return "shippingbox.fill"
        case .monster: return "bolt.fill"
        case .boss: return "crown.fill"
        }
    }
}

// MARK: - Screen

/// A later chapter, presented with the same map, events, battles, story and
/// rewards as the forest.
struct ChapterMapScreen: View {
    @StateObject private var store: ChapterMapStore
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var connectivity = ConnectivityMonitor.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mapCommand: AdventureMapCommand?
    @State private var isBattlePresented = false
    @State private var pendingBattle = false
    @State private var pendingChapter: Int?
    @State private var pendingForest = false
    let avatarName: String
    let defaults: UserDefaults
    let onOpenChapter: (Int) -> Void

    init(world: ChapterMapWorld, accountID: String, avatarName: String, isPreview: Bool = false,
         defaults: UserDefaults = .standard, onOpenChapter: @escaping (Int) -> Void = { _ in }) {
        _store = StateObject(wrappedValue: ChapterMapStore(world: world, accountID: accountID, defaults: defaults, isPreview: isPreview))
        self.avatarName = avatarName
        self.defaults = defaults
        self.onOpenChapter = onOpenChapter
    }

    private var world: ChapterMapWorld { store.world }
    private var style: ChapterMapStyle { .style(for: world.theme) }
    private var selectedCompanion: Avatar? { authManager.avatars.first(where: { $0.usedFlag == 1 }) }
    private var currentPlayerStats: AdventurePlayerStats {
        if store.isPreview {
            return AdventurePlayerStats(level: 1, companionName: avatarName, companionHP: 20, companionAttack: 20)
        }
        return AdventurePlayerStats(level: authManager.level, companionName: selectedCompanion?.name,
                                    companionHP: selectedCompanion?.effectiveHealth ?? 0,
                                    companionAttack: selectedCompanion?.effectiveAttack ?? 0,
                                    companionLevel: selectedCompanion?.otomoProgress.level ?? 1)
    }
    private var companionName: String { store.progress.playerStats?.companionName ?? avatarName }
    private var coinLabel: String {
        store.isPreview ? store.progress.earnedCoins.formatted() : AuthManager.coinBalanceText(authManager.availableMoney)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let error = store.loadError {
                VStack(spacing: 20) {
                    Image(systemName: "book.closed").font(.system(size: 42)).foregroundColor(AdventurePalette.muted)
                    Text(error).multilineTextAlignment(.center)
                    AdventurePrimaryButton("読み込みをやり直す", symbol: "arrow.clockwise") { store.reload() }
                }
                .padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ChapterMapCanvasView(store: store, style: style, avatarName: companionName, command: mapCommand)
                footer
            }
        }
        .foregroundColor(AdventurePalette.ink)
        .background(AdventurePalette.paper.ignoresSafeArea())
        .navigationBarHidden(true)
        .questScreen(.story)
        .interactiveSwipeBackEnabled(onBack: { store.cancelMovement(); dismiss() })
        .sheet(item: sheetBinding, onDismiss: sheetDidDismiss) { item in
            ChapterMapEventSheet(store: store, initialPresentation: item.presentation, style: style,
                                 avatarName: companionName, coinLabel: coinLabel, defaults: defaults,
                                 onBattleStart: { pendingBattle = true },
                                 onOpenChapter: { number in pendingChapter = number; store.presentation = nil },
                                 onReturnToForest: { pendingForest = true; store.presentation = nil },
                                 onMapAction: { mapCommand = AdventureMapCommand(action: $0) })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $isBattlePresented, onDismiss: battleDidDismiss) {
            ChapterMapBattleView(store: store, avatarName: companionName)
                .questScreen(.storyBattle)
                .interactiveDismissDisabled(store.progress.battle != nil)
        }
        .fullScreenCover(item: $store.storyPlayback, onDismiss: store.storyDidDismiss) { playback in
            let current = store.storyPlayback ?? playback
            StoryDialogueView(
                chapterLabel: world.chapterLabel, title: current.scene.title, location: current.scene.location,
                lines: current.scene.lines, page: current.page, isReplay: current.isReplay,
                artwork: current.scene.monster.map { "StoryChapter\(world.id)Monster_\($0)" },
                fallbackSymbol: world.symbol, background: world.background, backgroundAnchor: .center,
                finalTitle: "物語を進める", avatarName: companionName,
                onAdvance: store.advanceStory, onPrevious: store.previousStoryPage, onSkip: store.finishStory)
            .interactiveDismissDisabled()
        }
        .onAppear {
            if store.isPreview { store.syncPlayerStats(currentPlayerStats) } else { store.loadPlayerStats() }
            store.syncRewards()
            if store.progress.battle != nil { isBattlePresented = true } else { store.presentStoryIfNeeded() }
        }
        .onChange(of: currentPlayerStats) { stats in
            if store.hasLoadedPlayerStats { store.syncPlayerStats(stats) }
        }
        .onDisappear { store.cancelMovement() }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                if store.isPreview { store.syncPlayerStats(currentPlayerStats) } else { store.loadPlayerStats() }
                store.syncRewards()
            } else { store.cancelMovement() }
        }
        .onChange(of: connectivity.isConnected) { connected in if connected { store.syncRewards() } }
    }

    private var sheetBinding: Binding<ChapterMapSheetItem?> {
        Binding(
            get: { isBattlePresented ? nil : store.presentation.map(ChapterMapSheetItem.init) },
            set: { item in store.presentation = item?.presentation }
        )
    }

    /// Battles, chapter changes and story scenes wait for the sheet to close,
    /// so two full-screen presentations never overlap.
    private func sheetDidDismiss() {
        if let chapter = pendingChapter {
            pendingChapter = nil
            DispatchQueue.main.async { onOpenChapter(chapter) }
            return
        }
        if pendingForest {
            pendingForest = false
            dismiss()
            return
        }
        if pendingBattle {
            pendingBattle = false
            if store.progress.battle != nil {
                DispatchQueue.main.async { isBattlePresented = true }
                return
            }
        }
        store.eventDidDismiss()
    }

    private func battleDidDismiss() {
        if store.progress.battle == nil { store.eventDidDismiss() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button { store.cancelMovement(); dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 30, height: 44)
            }
            .accessibilityLabel("森の地図に戻る").accessibilityIdentifier("chapterMap.close")
            VStack(alignment: .leading, spacing: 4) {
                Text(String(format: "STORY QUEST · CHAPTER %02d", world.id))
                    .font(.system(size: 9, weight: .bold)).tracking(1.3).foregroundColor(AdventurePalette.muted)
                Text(world.title).font(.system(size: 21, weight: .bold, design: .serif)).lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                Image(systemName: "circle.fill").foregroundColor(AdventurePalette.gold)
                    .overlay(Text("G").font(.system(size: 9, weight: .bold)).foregroundColor(Color(hex: "775324")))
                Text(coinLabel).font(.system(size: 12, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
            .accessibilityLabel("所持コイン \(coinLabel)")
            Button { store.presentation = .world } label: {
                Image(systemName: "globe.asia.australia").font(.system(size: 20)).frame(width: 36, height: 44)
            }
            .disabled(store.isMoving).accessibilityLabel("世界地図を開く").accessibilityIdentifier("chapterMap.world")
            Button { store.presentation = .journal } label: {
                Image(systemName: "book.closed").font(.system(size: 19)).frame(width: 36, height: 44)
            }
            .disabled(store.isMoving || store.progress.battle != nil)
            .accessibilityLabel("旅の物語を読む").accessibilityIdentifier("chapterMap.journal")
        }
        .buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.selectedNode.name).font(.system(size: 17, weight: .bold))
                    Text(destinationDetail).font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Text(store.progress.clearedNodeIDs.contains(store.selectedNodeID) ? "探索済み" : store.selectedNode.kind.title)
                    .font(.system(size: 10, weight: .medium)).padding(6)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(AdventurePalette.line))
            }
            AdventurePrimaryButton(moveTitle, symbol: store.progress.battle != nil ? "bolt.shield.fill" : "figure.walk", action: performMove)
                .disabled((!store.canMove || !canInspectCurrentNode) && store.progress.battle == nil)
                .accessibilityIdentifier("chapterMap.move")
            HStack(spacing: 9) {
                Image(otomo: companionName).resizable().scaledToFit().frame(width: 33, height: 33)
                VStack(spacing: 4) {
                    HStack {
                        Text("Lv.\(store.progress.playerStats?.level ?? 1) · \(companionName) · 攻撃\(store.progress.playerAttack)")
                            .font(.system(size: 10, weight: .semibold))
                        Spacer()
                        Text("\(store.progress.hp) / \(store.progress.maximumHP)").font(.system(size: 10)).monospacedDigit()
                    }
                    AdventureHPBar(value: store.progress.hp, maximum: store.progress.maximumHP)
                }
                Button { store.presentation = .inventory } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "backpack").font(.system(size: 19))
                        Text("もちもの").font(.system(size: 9))
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .overlay(alignment: .topTrailing) {
                        if store.progress.potions > 0 {
                            Text("\(store.progress.potions)").font(.system(size: 9, weight: .bold)).foregroundColor(.white)
                                .frame(minWidth: 16, minHeight: 16).background(style.badge, in: Circle())
                        }
                    }
                }
                .buttonStyle(.plain).disabled(store.isMoving).accessibilityIdentifier("chapterMap.inventory")
            }
            if !store.isPreview && !store.progress.pendingRewardIDs.isEmpty {
                Button { store.syncRewards() } label: {
                    Label(store.isDeliveringRewards ? "コイン報酬を受取中…" : "保管中のコイン報酬を受け取る", systemImage: "tray.and.arrow.down")
                        .font(.system(size: 11)).foregroundColor(AdventurePalette.muted)
                }
                .disabled(store.isDeliveringRewards)
            }
        }
        .padding(.horizontal, 18).padding(.top, 13).padding(.bottom, 12)
        .background(AdventurePalette.paper)
    }

    private var destinationDetail: String {
        if store.progress.battle != nil { return "戦闘を中断しています。続きから再開できます。" }
        if let reason = store.blockedReason(for: store.selectedNodeID) { return reason }
        return store.selectedNode.detail
    }

    private var moveTitle: String {
        if store.progress.battle != nil { return "戦闘を再開する" }
        if store.isMoving { return "移動中…" }
        if !store.canMove { return "道をつないで進もう" }
        if store.selectedNodeID == store.progress.currentNodeID {
            return canInspectCurrentNode ? "この場所を調べる" : "次の行き先を選ぼう"
        }
        return store.progress.clearedNodeIDs.contains(store.selectedNodeID) ? "ここへ戻る" : "ここへ進む"
    }

    private var canInspectCurrentNode: Bool {
        store.selectedNodeID != store.progress.currentNodeID || store.progress.currentNode.kind != .road
    }

    private func performMove() {
        if store.progress.battle != nil { isBattlePresented = true }
        else { AudioManager.shared.playKetteiSound(); store.move(reduceMotion: reduceMotion) }
    }
}

private struct ChapterMapSheetItem: Identifiable {
    let presentation: ChapterMapPresentation
    /// Content changes inside one sheet instead of re-presenting it.
    let id = "chapter-map-event"
}

// MARK: - Map

private struct ChapterMapPinch: Equatable {
    let magnification: CGFloat
    let anchor: UnitPoint
}

struct ChapterMapCanvasView: View {
    @ObservedObject var store: ChapterMapStore
    let style: ChapterMapStyle
    let avatarName: String
    var command: AdventureMapCommand?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var camera = CGPoint(x: 380, y: 900)
    @State private var zoom: CGFloat = 0.82
    @State private var interaction: AdventureMapInteraction?
    @GestureState private var isInteracting = false

    private var worldSize: CGSize { CGSize(width: ChapterMapWorld.width, height: ChapterMapWorld.height) }

    var body: some View {
        VStack(spacing: 0) {
            questCard.padding(.horizontal, 12).padding(.bottom, 8)
            GeometryReader { reader in
                let size = CGSize(width: reader.size.width, height: max(1, reader.size.height - 56))
                let geometry = AdventureMapGeometry(worldSize: worldSize, viewportSize: size, maximumAllowedScale: 1.6)
                let scale = interaction?.scale ?? geometry.clampedScale(zoom)
                VStack(spacing: 0) {
                    viewport(geometry: geometry, scale: scale)
                        .frame(width: size.width, height: size.height)
                        .clipped()
                    controls(geometry: geometry, scale: scale).frame(height: 56)
                }
                .onAppear { locate(geometry: geometry, resetZoom: true, animated: false) }
                .onChange(of: store.visualNodeID) { _ in locate(geometry: geometry) }
                .onChange(of: size) { _ in
                    interaction = nil
                    zoom = geometry.clampedScale(zoom)
                    camera = geometry.clampedCamera(camera, scale: zoom)
                }
                .onChange(of: isInteracting) { active in if !active { finishInteraction(geometry: geometry) } }
                .onChange(of: command) { command in
                    guard let command, !store.isMoving else { return }
                    switch command.action {
                    case .zoomIn: changeZoom(to: scale * 1.5, geometry: geometry)
                    case .zoomOut: changeZoom(to: scale / 1.5, geometry: geometry)
                    case .overview: overview(geometry: geometry)
                    case .locate: locate(geometry: geometry, resetZoom: true)
                    }
                }
            }
        }
    }

    private var questCard: some View {
        HStack(spacing: 10) {
            Image(systemName: store.progress.isChapterComplete ? "flag.checkered" : store.progress.hasKey ? "key.fill" : "scope")
                .font(.system(size: 17)).foregroundColor(style.accent).frame(width: 34, height: 38)
                .background(style.badge, in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(store.questTitle).font(.system(size: 13, weight: .bold)).lineLimit(2)
                Text(store.questDetail).font(.system(size: 10)).foregroundColor(AdventurePalette.muted).lineLimit(2)
            }
            Spacer(minLength: 2)
            Text("\(store.progress.clearedNodeIDs.count) / \(store.world.nodes.count)")
                .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundColor(AdventurePalette.muted)
                .accessibilityLabel("探索 \(store.progress.clearedNodeIDs.count) / \(store.world.nodes.count)")
        }
        .padding(11)
        .background(AdventurePalette.paper, in: RoundedRectangle(cornerRadius: 15))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chapterMap.quest")
    }

    private func viewport(geometry: AdventureMapGeometry, scale: CGFloat) -> some View {
        let effectiveCamera = interaction?.camera ?? geometry.clampedCamera(camera, scale: scale)
        let hero = store.world.node(store.visualNodeID) ?? store.world.nodes[0]
        return ChapterMapContents(store: store, style: style, avatarName: avatarName, camera: effectiveCamera,
                                  hero: CGPoint(x: hero.x, y: hero.y), scale: scale, size: geometry.viewportSize) { point in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                zoom = geometry.clampedScale(min(0.9, geometry.maximumScale * 0.8))
                camera = geometry.clampedCamera(point, scale: zoom)
            }
        }
        .background(style.ground)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("冒険マップ")
        .accessibilityValue("拡大率 \(Int((scale * 100).rounded()))パーセント")
        .accessibilityIdentifier("chapterMap.map")
        .highPriorityGesture(DragGesture(minimumDistance: 8).simultaneously(with: pinch)
            .updating($isInteracting) { _, state, _ in state = true }
            .onChanged { value in update(translation: value.first?.translation, pinch: value.second, geometry: geometry) }
            .onEnded { value in
                guard interaction != nil else { return }
                update(translation: value.first?.translation, pinch: value.second, geometry: geometry)
                finishInteraction(geometry: geometry)
            })
    }

    private var pinch: AnyGesture<ChapterMapPinch> {
        if #available(iOS 17.0, *) {
            return AnyGesture(MagnifyGesture(minimumScaleDelta: 0.005).map { ChapterMapPinch(magnification: $0.magnification, anchor: $0.startAnchor) })
        }
        return AnyGesture(MagnificationGesture(minimumScaleDelta: 0.005).map { ChapterMapPinch(magnification: $0, anchor: .center) })
    }

    private func update(translation: CGSize?, pinch: ChapterMapPinch?, geometry: AdventureMapGeometry) {
        guard !store.isMoving else { return }
        var current = interaction ?? AdventureMapInteraction(camera: geometry.clampedCamera(camera, scale: zoom),
                                                             scale: geometry.clampedScale(zoom))
        let anchor = pinch.map { CGPoint(x: $0.anchor.x * geometry.viewportSize.width, y: $0.anchor.y * geometry.viewportSize.height) }
        current.update(translation: translation, magnification: pinch?.magnification, anchor: anchor, geometry: geometry)
        interaction = current
    }

    private func finishInteraction(geometry: AdventureMapGeometry) {
        guard let current = interaction else { return }
        zoom = geometry.clampedScale(current.scale)
        camera = geometry.clampedCamera(current.camera, scale: zoom)
        interaction = nil
    }

    private func controls(geometry: AdventureMapGeometry, scale: CGFloat) -> some View {
        HStack(spacing: 6) {
            mapButton("縮小する", symbol: "minus") { changeZoom(to: scale / 1.5, geometry: geometry) }
                .disabled(scale <= geometry.minimumScale * 1.01)
            Text("\(Int((scale * 100).rounded()))%").font(.system(size: 11, weight: .semibold)).monospacedDigit().frame(width: 38)
                .accessibilityLabel("地図の拡大率 \(Int((scale * 100).rounded()))パーセント")
            mapButton("拡大する", symbol: "plus") { changeZoom(to: scale * 1.5, geometry: geometry) }
                .disabled(scale >= geometry.maximumScale * 0.99)
            Spacer(minLength: 4)
            mapButton("マップ全体を見る", symbol: "arrow.up.left.and.arrow.down.right", caption: "全体") { overview(geometry: geometry) }
            mapButton("現在地に戻る", symbol: "location.fill", caption: "現在地") { locate(geometry: geometry, resetZoom: true) }
        }
        .padding(.horizontal, 12)
        .background(AdventurePalette.paper)
        .disabled(store.isMoving)
    }

    private func mapButton(_ title: String, symbol: String, caption: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                if let caption { Text(caption).font(.system(size: 8, weight: .semibold)) }
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain).accessibilityLabel(title)
    }

    private func changeZoom(to scale: CGFloat, geometry: AdventureMapGeometry) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            zoom = geometry.clampedScale(scale)
            camera = geometry.clampedCamera(camera, scale: zoom)
        }
    }

    private func overview(geometry: AdventureMapGeometry) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) {
            zoom = geometry.minimumScale
            camera = geometry.worldCenter
        }
    }

    private func locate(geometry: AdventureMapGeometry, resetZoom: Bool = false, animated: Bool = true) {
        guard let node = store.world.node(store.visualNodeID) else { return }
        withAnimation(animated && !reduceMotion ? .easeInOut(duration: 0.38) : nil) {
            if resetZoom { zoom = geometry.clampedScale(min(0.82, geometry.maximumScale * 0.75)) }
            let scale = geometry.clampedScale(zoom)
            // Keep the player low on screen so the road ahead is visible.
            let y = node.y - geometry.viewportSize.height / scale * 0.2
            camera = geometry.clampedCamera(CGPoint(x: node.x, y: y), scale: scale)
        }
    }
}

private struct ChapterMapContents: View, Animatable {
    @ObservedObject var store: ChapterMapStore
    let style: ChapterMapStyle
    let avatarName: String
    var camera: CGPoint
    var hero: CGPoint
    var scale: CGFloat
    let size: CGSize
    let focus: (CGPoint) -> Void

    private var isOverview: Bool { scale < 0.55 }
    private var showsAllNames: Bool { scale >= 0.95 }

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat>> {
        get { AnimatablePair(AnimatablePair(camera.x, camera.y), AnimatablePair(AnimatablePair(hero.x, hero.y), scale)) }
        set {
            camera = CGPoint(x: newValue.first.first, y: newValue.first.second)
            hero = CGPoint(x: newValue.second.first.first, y: newValue.second.first.second)
            scale = newValue.second.second
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                var painter = ChapterMapPainter(context: context, world: store.world, style: style)
                painter.context.translateBy(x: size.width / 2, y: size.height / 2)
                painter.context.scaleBy(x: scale, y: scale)
                painter.context.translateBy(x: -camera.x, y: -camera.y)
                painter.terrain()
                painter.paths(cleared: store.progress.clearedNodeIDs, active: store.mapRoutes)
            }
            .allowsHitTesting(false)
            ForEach(store.world.nodes) { node in
                let point = position(CGPoint(x: node.x, y: node.y))
                let visible = point.x > -40 && point.x < size.width + 40 && point.y > -10 && point.y < size.height + 30
                nodeButton(node).position(point)
                    .opacity(visible ? 1 : 0).allowsHitTesting(visible && !store.isMoving).accessibilityHidden(!visible)
            }
            // Stand beside the stop so neither its marker nor the next stop's name is hidden.
            if !isOverview {
                AdventurePawn(avatarName: avatarName)
                    .position(x: position(hero).x + 38, y: position(hero).y - 30)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func position(_ point: CGPoint) -> CGPoint {
        CGPoint(x: size.width / 2 + (point.x - camera.x) * scale, y: size.height / 2 + (point.y - camera.y) * scale)
    }

    private func nodeButton(_ node: ChapterMapNode) -> some View {
        let cleared = store.progress.clearedNodeIDs.contains(node.id)
        let reachable = store.route(to: node.id) != nil
        let selected = node.id == store.selectedNodeID
        let current = node.id == store.progress.currentNodeID
        let showsName = showsAllNames || selected || current
        return Button {
            store.selectedNodeID = node.id
            UISelectionFeedbackGenerator().selectionChanged()
            if isOverview { focus(CGPoint(x: node.x, y: node.y)) }
        } label: {
            VStack(spacing: 2) {
                ChapterMapMarker(node: node, world: store.world, style: style, cleared: cleared,
                                 compact: isOverview, current: current && isOverview, avatarName: avatarName)
                    .overlay {
                        if !isOverview {
                            if selected {
                                Circle().stroke(.white, style: StrokeStyle(lineWidth: 2.5, dash: [5, 3]))
                                    .frame(width: markerRing(node), height: markerRing(node))
                            } else if reachable && !cleared {
                                Circle().stroke(style.accent, lineWidth: 2).frame(width: markerRing(node), height: markerRing(node))
                            }
                        }
                    }
                if !isOverview {
                    HStack(spacing: 3) {
                        if cleared { Image(systemName: "checkmark").foregroundColor(AdventurePalette.leaf) }
                        Text(node.name)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(AdventurePalette.ink).padding(.horizontal, 6).padding(.vertical, 3)
                    .background(AdventurePalette.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: 5))
                    .fixedSize()
                    .opacity(showsName ? 1 : 0)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(node.name)\(current ? "、現在地" : "")\(cleared ? "、探索済み" : "")")
        .accessibilityHint(isOverview ? "この地点を拡大します" : reachable ? "行き先に選びます" : store.blockedReason(for: node.id) ?? "行き先に選びます")
        .accessibilityIdentifier("chapterMap.node.\(node.id)")
    }

    private func markerRing(_ node: ChapterMapNode) -> CGFloat {
        switch node.kind {
        case .boss: return 86
        case .road: return 38
        default: return 62
        }
    }
}

/// One stop on the map. Monsters use the chapter's own artwork.
struct ChapterMapMarker: View {
    let node: ChapterMapNode
    let world: ChapterMapWorld
    let style: ChapterMapStyle
    let cleared: Bool
    var compact = false
    var current = false
    var avatarName = ""

    var body: some View {
        Group {
            if compact {
                ZStack {
                    Circle().fill(AdventurePalette.paper)
                    if current {
                        Image(otomo: avatarName).resizable().scaledToFit().padding(3)
                    } else {
                        Image(systemName: style.symbol(for: node.kind, cleared: cleared))
                            .font(.system(size: node.kind == .road ? 7 : 14, weight: .bold))
                            .foregroundColor(node.isBattle ? Color(hex: "B5523B") : style.badge)
                    }
                }
                .frame(width: 30, height: 30)
                .overlay(Circle().stroke(current ? AdventurePalette.gold : .white, lineWidth: 2))
                .overlay(alignment: .bottomTrailing) {
                    if cleared && !current {
                        Image(systemName: "checkmark").font(.system(size: 7, weight: .bold)).foregroundColor(.white)
                            .frame(width: 12, height: 12).background(AdventurePalette.deep, in: Circle())
                    }
                }
                .frame(width: 44, height: 44).contentShape(Circle())
            } else if node.isBattle, let artwork = world.artwork(for: node) {
                Image(artwork).resizable().scaledToFit()
                    .frame(width: node.kind == .boss ? 84 : 62, height: node.kind == .boss ? 84 : 62)
                    .saturation(cleared ? 0.15 : 1).opacity(cleared ? 0.75 : 1)
                    .background(Ellipse().fill(.black.opacity(0.16)).frame(height: 14).offset(y: node.kind == .boss ? 38 : 28))
                    .overlay(alignment: .topTrailing) {
                        if node.kind == .boss && !cleared {
                            Image(systemName: "crown.fill").font(.system(size: 13, weight: .bold)).foregroundColor(AdventurePalette.gold)
                                .padding(5).background(AdventurePalette.deep, in: Circle())
                        }
                    }
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
            } else if node.kind == .treasure {
                AdventureIllustration(kind: .treasure, completed: cleared).frame(width: 56, height: 56)
            } else if node.kind == .road {
                Circle().fill(style.trail).frame(width: 22, height: 22)
                    .overlay(Circle().stroke(style.edge, lineWidth: 3))
                    .overlay(Circle().fill(cleared ? style.edge : style.edge.opacity(0.35)).frame(width: 8, height: 8))
                    .frame(width: 44, height: 44)
            } else {
                Image(systemName: style.symbol(for: node.kind, cleared: cleared))
                    .font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                    .frame(width: 50, height: 50)
                    .background(node.kind == .bridge && !cleared ? Color(hex: "5C5A66") : style.badge, in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .overlay(alignment: .bottomTrailing) {
                        if node.kind == .shrine && !cleared {
                            Image(systemName: "key.fill").font(.system(size: 10, weight: .bold)).foregroundColor(AdventurePalette.deep)
                                .padding(4).background(AdventurePalette.gold, in: Circle())
                        }
                    }
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                    .frame(width: 60, height: 60)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Terrain

struct ChapterMapPainter {
    var context: GraphicsContext
    let world: ChapterMapWorld
    let style: ChapterMapStyle
    private var mirrored: Bool { world.isMirrored }

    init(context: GraphicsContext, world: ChapterMapWorld, style: ChapterMapStyle) {
        self.context = context
        self.world = world
        self.style = style
    }

    private func mx(_ x: Double) -> Double { mirrored ? ChapterMapWorld.width - x : x }
    private mutating func ellipse(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: Color) {
        context.fill(Path(ellipseIn: CGRect(x: mx(x) - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(color))
    }
    private mutating func polygon(_ points: [(Double, Double)], _ color: Color) {
        var path = Path()
        for (index, point) in points.enumerated() {
            let p = CGPoint(x: mx(point.0), y: point.1)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }
    private mutating func label(_ text: String, _ x: Double, _ y: Double) {
        context.draw(Text(text).font(.system(size: 14, design: .serif)).foregroundColor(AdventurePalette.ink.opacity(0.45)),
                     at: CGPoint(x: mx(x), y: y))
    }

    mutating func terrain() {
        context.fill(Path(CGRect(x: -800, y: -800, width: 2400, height: 2800)), with: .color(style.ground))
        switch world.theme {
        case .islands: islands()
        case .desert: desert()
        case .mountains: mountains()
        case .capital: capital()
        }
        for (a, b) in ChapterMapWorld.edges {
            guard let start = world.node(a), let end = world.node(b) else { continue }
            var road = Path()
            road.move(to: CGPoint(x: start.x, y: start.y))
            road.addLine(to: CGPoint(x: end.x, y: end.y))
            context.stroke(road, with: .color(style.edge), style: StrokeStyle(lineWidth: 20, lineCap: .round))
            context.stroke(road, with: .color(style.trail), style: StrokeStyle(lineWidth: 14, lineCap: .round))
            context.stroke(road, with: .color(style.edge.opacity(0.45)), style: StrokeStyle(lineWidth: 2, dash: [1, 17]))
        }
    }

    /// Highlights the routes the player can take next, or one guide to a locked stop.
    mutating func paths(cleared: Set<Int>, active: [[Int]]) {
        var routes = Path()
        for route in active {
            for (a, b) in zip(route, route.dropFirst()) {
                guard let start = world.node(a), let end = world.node(b) else { continue }
                routes.move(to: CGPoint(x: start.x, y: start.y))
                routes.addLine(to: CGPoint(x: end.x, y: end.y))
            }
        }
        let dots: [CGFloat] = [0.1, 22]
        context.stroke(routes, with: .color(Color(hex: "072D65").opacity(0.7)), style: StrokeStyle(lineWidth: 12, lineCap: .round, dash: dots))
        context.stroke(routes, with: .color(Color(hex: "28B7FF")), style: StrokeStyle(lineWidth: 9, lineCap: .round, dash: dots))
        context.stroke(routes, with: .color(Color(hex: "EFFBFF")), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: dots))
    }

    private mutating func islands() {
        for point in ChapterMapScatter.points(world: world, count: 70, seed: 21, clearance: 30) {
            var wave = Path()
            wave.move(to: CGPoint(x: point.x - 9, y: point.y))
            wave.addQuadCurve(to: CGPoint(x: point.x + 9, y: point.y), control: CGPoint(x: point.x, y: point.y - 7))
            context.stroke(wave, with: .color(style.wave.opacity(0.75)), lineWidth: 2)
        }
        let isles: [(Double, Double, Double, Double)] = [
            (380, 990, 250, 135), (130, 790, 120, 160), (410, 650, 170, 200), (180, 470, 160, 175),
            (640, 600, 95, 85), (600, 930, 95, 70), (430, 290, 210, 135), (630, 190, 110, 130), (330, 110, 260, 95)
        ]
        for isle in isles { ellipse(isle.0, isle.1, isle.2 + 14, isle.3 + 14, style.wave.opacity(0.65)) }
        for isle in isles { ellipse(isle.0, isle.1, isle.2, isle.3, style.patch) }
        for isle in isles { ellipse(isle.0 - isle.2 * 0.12, isle.1 - isle.3 * 0.1, isle.2 * 0.62, isle.3 * 0.55, style.highlight) }
        for point in ChapterMapScatter.points(world: world, count: 40, seed: 5, clearance: 40, within: isles) { palm(point) }
        label("貝殻の浜", 560, 820)
        label("霧の海", 600, 420)
    }

    private mutating func palm(_ p: CGPoint) {
        context.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y + 2, width: 18, height: 6)), with: .color(.black.opacity(0.12)))
        context.fill(Path(roundedRect: CGRect(x: p.x - 1.5, y: p.y - 16, width: 3, height: 19), cornerRadius: 1), with: .color(Color(hex: "8A6B45")))
        for angle in stride(from: 0.0, to: 360.0, by: 72.0) {
            let r = angle * .pi / 180
            context.fill(Path(ellipseIn: CGRect(x: p.x + cos(r) * 7 - 6, y: p.y - 18 + sin(r) * 4 - 3, width: 12, height: 6)),
                         with: .color(Color(hex: "5E8F4F")))
        }
    }

    private mutating func desert() {
        for (index, point) in ChapterMapScatter.points(world: world, count: 55, seed: 33, clearance: 36).enumerated() {
            let w = 26 + Double(index % 5) * 9
            var dune = Path()
            dune.move(to: CGPoint(x: point.x - w, y: point.y + 6))
            dune.addQuadCurve(to: CGPoint(x: point.x + w, y: point.y + 6), control: CGPoint(x: point.x, y: point.y - 16))
            dune.closeSubpath()
            context.fill(dune, with: .color(index % 2 == 0 ? style.patch : style.highlight))
        }
        // Oasis beside the camp and the town.
        ellipse(220, 300, 70, 42, style.water)
        ellipse(220, 300, 52, 28, style.wave)
        ellipse(520, 1050, 60, 28, style.water)
        for point in ChapterMapScatter.points(world: world, count: 14, seed: 9, clearance: 44,
                                              within: [(220, 300, 110, 75), (520, 1050, 100, 60)]) { palm(point) }
        for point in ChapterMapScatter.points(world: world, count: 16, seed: 61, clearance: 46) { pillar(point) }
        label("忘れ砂の大砂丘", 560, 760)
        label("王墓の谷", 600, 420)
    }

    private mutating func pillar(_ p: CGPoint) {
        context.fill(Path(ellipseIn: CGRect(x: p.x - 10, y: p.y + 1, width: 20, height: 6)), with: .color(.black.opacity(0.12)))
        context.fill(Path(roundedRect: CGRect(x: p.x - 5, y: p.y - 24, width: 10, height: 26), cornerRadius: 2), with: .color(Color(hex: "D8C3A0")))
        context.fill(Path(roundedRect: CGRect(x: p.x - 8, y: p.y - 28, width: 16, height: 5), cornerRadius: 1), with: .color(Color(hex: "BFA67E")))
    }

    private mutating func mountains() {
        for (index, point) in ChapterMapScatter.points(world: world, count: 34, seed: 47, clearance: 50).enumerated() {
            let w = 34 + Double(index % 4) * 10, h = 40 + Double(index % 3) * 14
            let snow = point.y < 420
            var peak = Path()
            peak.move(to: CGPoint(x: point.x - w, y: point.y + 10))
            peak.addLine(to: CGPoint(x: point.x, y: point.y - h))
            peak.addLine(to: CGPoint(x: point.x + w, y: point.y + 10))
            peak.closeSubpath()
            context.fill(peak, with: .color(style.patch))
            var shade = Path()
            shade.move(to: CGPoint(x: point.x, y: point.y - h))
            shade.addLine(to: CGPoint(x: point.x + w, y: point.y + 10))
            shade.addLine(to: CGPoint(x: point.x + w * 0.25, y: point.y + 10))
            shade.closeSubpath()
            context.fill(shade, with: .color(.black.opacity(0.12)))
            if snow {
                var cap = Path()
                cap.move(to: CGPoint(x: point.x - w * 0.35, y: point.y - h * 0.6))
                cap.addLine(to: CGPoint(x: point.x, y: point.y - h))
                cap.addLine(to: CGPoint(x: point.x + w * 0.35, y: point.y - h * 0.6))
                cap.closeSubpath()
                context.fill(cap, with: .color(style.highlight))
            }
        }
        var river = Path()
        river.move(to: CGPoint(x: mx(-40), y: 700))
        river.addCurve(to: CGPoint(x: mx(800), y: 600), control1: CGPoint(x: mx(250), y: 760), control2: CGPoint(x: mx(520), y: 540))
        context.stroke(river, with: .color(style.water), style: StrokeStyle(lineWidth: 30, lineCap: .round))
        context.stroke(river, with: .color(style.wave.opacity(0.7)), style: StrokeStyle(lineWidth: 2, dash: [8, 10]))
        for point in ChapterMapScatter.points(world: world, count: 10, seed: 71, clearance: 46) { gear(point) }
        label("風車の尾根", 600, 860)
        label("万年雪の峰", 560, 380)
    }

    private mutating func gear(_ p: CGPoint) {
        let color = style.accent.opacity(0.75)
        for tooth in 0..<8 {
            let r = Double(tooth) * .pi / 4
            context.fill(Path(ellipseIn: CGRect(x: p.x + cos(r) * 11 - 3.5, y: p.y + sin(r) * 11 - 3.5, width: 7, height: 7)), with: .color(color))
        }
        context.fill(Path(ellipseIn: CGRect(x: p.x - 10, y: p.y - 10, width: 20, height: 20)), with: .color(color))
        context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(style.ground))
    }

    private mutating func capital() {
        var canal = Path()
        canal.move(to: CGPoint(x: mx(-40), y: 590))
        canal.addCurve(to: CGPoint(x: mx(800), y: 520), control1: CGPoint(x: mx(220), y: 520), control2: CGPoint(x: mx(520), y: 640))
        context.stroke(canal, with: .color(style.edge.opacity(0.5)), style: StrokeStyle(lineWidth: 40, lineCap: .round))
        context.stroke(canal, with: .color(style.water), style: StrokeStyle(lineWidth: 32, lineCap: .round))
        context.stroke(canal, with: .color(style.wave.opacity(0.7)), style: StrokeStyle(lineWidth: 2, dash: [10, 12]))
        ellipse(380, 1020, 110, 60, style.trail)
        ellipse(320, 330, 70, 50, style.trail)
        ellipse(320, 330, 22, 16, style.water)
        for (index, point) in ChapterMapScatter.points(world: world, count: 60, seed: 87, clearance: 40).enumerated() {
            let w = 22 + Double(index % 3) * 7, h = 16 + Double(index % 4) * 4
            context.fill(Path(CGRect(x: point.x - w / 2 + 3, y: point.y - h / 2 + 4, width: w, height: h)), with: .color(.black.opacity(0.1)))
            context.fill(Path(CGRect(x: point.x - w / 2, y: point.y - h / 2, width: w, height: h)), with: .color(Color(hex: "EFE3CC")))
            var roof = Path()
            roof.move(to: CGPoint(x: point.x - w / 2 - 2, y: point.y - h / 2))
            roof.addLine(to: CGPoint(x: point.x, y: point.y - h / 2 - 10))
            roof.addLine(to: CGPoint(x: point.x + w / 2 + 2, y: point.y - h / 2))
            roof.closeSubpath()
            context.fill(roof, with: .color(index % 3 == 0 ? Color(hex: "4F6E8C") : Color(hex: "B5694E")))
        }
        for point in ChapterMapScatter.points(world: world, count: 18, seed: 13, clearance: 34) {
            context.fill(Path(ellipseIn: CGRect(x: point.x - 8, y: point.y - 8, width: 16, height: 16)), with: .color(style.highlight))
        }
        label("記録院の丘", 600, 420)
        label("運河通り", 560, 640)
    }
}

/// Deterministic decoration points that stay clear of roads and stops.
/// Computed once per chapter; the canvas redraws on every animation frame.
private enum ChapterMapScatter {
    private static var cache: [String: [CGPoint]] = [:]
    private static let lock = NSLock()

    static func points(world: ChapterMapWorld, count: Int, seed: Int64, clearance: Double,
                       within areas: [(Double, Double, Double, Double)] = []) -> [CGPoint] {
        let key = "\(world.id)-\(seed)-\(count)"
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[key] { return cached }
        let result = generate(world: world, count: count, seed: seed, clearance: clearance, within: areas)
        cache[key] = result
        return result
    }

    private static func generate(world: ChapterMapWorld, count: Int, seed: Int64, clearance: Double,
                                 within areas: [(Double, Double, Double, Double)]) -> [CGPoint] {
        var state = seed
        func random() -> Double { state = state * 16807 % 2147483647; return Double(state - 1) / 2147483646 }
        var result: [CGPoint] = []
        var attempts = 0
        while result.count < count && attempts < count * 25 {
            attempts += 1
            var x: Double, y: Double
            if areas.isEmpty {
                x = random() * ChapterMapWorld.width
                y = random() * ChapterMapWorld.height
            } else {
                let area = areas[Int(random() * Double(areas.count)) % areas.count]
                let angle = random() * 2 * .pi, radius = sqrt(random()) * 0.85
                x = area.0 + cos(angle) * area.2 * radius
                y = area.1 + sin(angle) * area.3 * radius
                if world.isMirrored { x = ChapterMapWorld.width - x }
            }
            let clear = ChapterMapWorld.edges.allSatisfy { a, b in
                guard let start = world.node(a), let end = world.node(b) else { return true }
                let dx = end.x - start.x, dy = end.y - start.y
                let t = max(0, min(1, ((x - start.x) * dx + (y - start.y) * dy) / (dx * dx + dy * dy)))
                return hypot(x - start.x - t * dx, y - start.y - t * dy) > clearance
            } && world.nodes.allSatisfy { hypot($0.x - x, $0.y - y) > clearance + 14 }
            if clear { result.append(CGPoint(x: x, y: y)) }
        }
        return result.sorted { $0.y < $1.y }
    }
}
