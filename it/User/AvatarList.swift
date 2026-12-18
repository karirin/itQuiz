//
//  AvatarList.swift
//  it
//
//  おとも一覧（ステージ型）。上はホームと同じ草原で選んだおともを見せ、下のグリッドから選ぶ。
//

import SwiftUI
import Firebase

struct AvatarListView: View {
    private typealias Rarity = IllustratedView.Rarity

    enum SortOrder: String, CaseIterable, Identifiable {
        case rarity = "レア度順"
        case attack = "攻撃順"
        case health = "HP順"
        var id: String { rawValue }
    }

    @ObservedObject var authManager = AuthManager.shared
    @ObservedObject var audioManager = AudioManager.shared
    @Binding var isPresenting: Bool
    /// ステージに出しているおともの名前。nilなら使用中のおともを出す。
    @State private var previewName: String?
    @State private var selectedTab = 0
    @State private var sortOrder: SortOrder = .rarity
    @State private var isSwitching = false
    @State private var isPresentingCatalog = false
    @State private var showsMonthlyBenefits = false

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 10)]

    init(isPresenting: Binding<Bool>) {
        _isPresenting = isPresenting
    }

    @EnvironmentObject private var connectivity: ConnectivityMonitor

    private func stageAvatar(in avatars: [Avatar]) -> Avatar? {
        if let previewName, let avatar = avatars.first(where: { $0.name == previewName }) {
            return avatar
        }
        return avatars.first { $0.usedFlag == 1 } ?? avatars.first
    }

    private func sortedAvatars(_ avatars: [Avatar]) -> [Avatar] {
        // 使用中は常に先頭。残りは選んだ順で並べ、同じなら名前順。
        avatars.sorted { lhs, rhs in
            if (lhs.usedFlag == 1) != (rhs.usedFlag == 1) { return lhs.usedFlag == 1 }
            let (l, r): (Int, Int)
            switch sortOrder {
            case .rarity: (l, r) = (Self.rarityRank(lhs.name), Self.rarityRank(rhs.name))
            case .attack: (l, r) = (lhs.effectiveAttack, rhs.effectiveAttack)
            case .health: (l, r) = (lhs.effectiveHealth, rhs.effectiveHealth)
            }
            return l != r ? l > r : lhs.name < rhs.name
        }
    }

    var body: some View {
        let avatars = connectivity.isConnected ? authManager.avatars : authManager.offlineOwnedAvatars
        return VStack(spacing: 12) {
            header

            if !connectivity.isConnected && avatars == nil {
                OfflineUnavailableView(featureName: "おとも一覧")
            } else if selectedTab == 0 || !connectivity.isConnected {
                otomoTab(avatars ?? [])
                    .transition(.opacity)
            } else {
                InventoryView(showsNavigationTitle: false, showsOwnBackground: false)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .background(HomeH1Palette.subtleSurface.ignoresSafeArea())
        .onAppear {
            if connectivity.isConnected { authManager.fetchAvatars {} }
        }
        .onChange(of: connectivity.isConnected) { isConnected in
            if isConnected {
                authManager.fetchAvatars {}
            } else {
                isPresentingCatalog = false
            }
        }
        .fullScreenCover(isPresented: $isPresentingCatalog) {
            NavigationView {
                IllustratedView(isPresenting: $isPresentingCatalog)
            }
            .navigationViewStyle(.stack)
        }
        .sheet(isPresented: $showsMonthlyBenefits) {
            let accountID = authManager.currentUserId ?? ""
            MonthlyCompanionBenefitsView(
                accountID: accountID,
                avatarName: avatars?.first(where: { $0.usedFlag == 1 })?.name ?? "ライム"
            )
            .id(accountID)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 6) {
            Text(selectedTab == 0 || !connectivity.isConnected ? "おとも一覧" : "持ち物")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeH1Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if selectedTab == 0 || !connectivity.isConnected {
                Button {
                    generateHapticFeedback()
                    showsMonthlyBenefits = true
                } label: {
                    ViewThatFits(in: .horizontal) {
                        Label("会員特典", systemImage: "gift.fill").fixedSize()
                        Image(systemName: "gift.fill").font(.body)
                    }
                    .font(.caption.bold())
                    .foregroundStyle(HomeH1Palette.ink)
                    .padding(.horizontal, 8)
                    .frame(minWidth: 40, minHeight: 32)
                    .background(HomeH1Palette.primaryButton, in: Capsule())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("今月の会員特典")
                .accessibilityIdentifier("companions.monthlyBenefits")
            }

            Spacer(minLength: 0)

            HStack(spacing: 0) {
                tabButton(title: "おとも", index: 0)
                tabButton(title: "持ち物", index: 1).disabled(!connectivity.isConnected)
            }
            .padding(3)
            .background(HomeH1Palette.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(HomeH1Palette.ink, lineWidth: 2))
        }
    }

    private func tabButton(title: String, index: Int) -> some View {
        Button {
            guard selectedTab != index else { return }
            generateHapticFeedback()
            audioManager.playSound()
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedTab = index
            }
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(selectedTab == index ? .white : HomeH1Palette.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 30)
                .background {
                    if selectedTab == index {
                        Capsule().fill(HomeH1Palette.ink)
                    }
                }
                // 選ばれていないタブは背景が無いので、文字の外側も押せるようにする。
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedTab == index ? .isSelected : [])
    }

    // MARK: - Otomo Tab

    private func otomoTab(_ avatars: [Avatar]) -> some View {
        let onStage = stageAvatar(in: avatars)
        return VStack(spacing: 12) {
            if let avatar = onStage {
                let rarity = Self.rarity(for: avatar.name)
                OtomoStatusStage(
                    avatar: avatar,
                    rarityTitle: rarity.map(Self.shortLabel(for:)),
                    rarityDescription: rarity?.displayString,
                    rarityColor: rarity.map(Self.frameColor(for:)) ?? HomeH1Palette.ink
                )
                switchButton(for: avatar)
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    gridHeader(count: avatars.count)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(sortedAvatars(avatars), id: \.name) { avatar in
                            gridItem(avatar, isOnStage: onStage?.name == avatar.name)
                        }
                        catalogItem
                    }
                }
                // ステージに出しているカードは少し大きくなるので、スクロールの端で枠が切れないよう余白を取る。
                .padding(.horizontal, 4)
                .padding(.bottom, 20)
            }
            // 上の余白の分だけ外に広げ、カードの端をステージの端にそろえる。
            .padding(.horizontal, -4)
        }
    }

    private func avatarAccessibilityLabel(_ avatar: Avatar) -> String {
        var parts = [avatar.name]
        if let rarity = Self.rarity(for: avatar.name) { parts.append(rarity.displayString) }
        let growth = avatar.otomoProgress
        parts.append("レベル\(growth.level)")
        parts.append(growth.remaining == 0 ? "レベルMAX" : "次のレベルまで\(growth.remaining)EXP")
        parts.append("HP\(avatar.effectiveHealth)")
        parts.append("攻撃\(avatar.effectiveAttack)")
        if avatar.count > 1 { parts.append("\(avatar.count)体") }
        return parts.joined(separator: "、")
    }

    // MARK: - Switch Button

    @ViewBuilder
    private func switchButton(for avatar: Avatar) -> some View {
        if avatar.usedFlag == 1 {
            Label("いっしょに冒険中", systemImage: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(HomeH1Palette.ink.opacity(0.7))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(HomeH1Palette.experienceTrack, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.bottom, HomeH1Palette.buttonDepth)
        } else {
            Button {
                switchAvatar(to: avatar)
            } label: {
                HStack(spacing: 8) {
                    if isSwitching {
                        ProgressView().tint(HomeH1Palette.ink)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    }
                    Text("このおともにする")
                }
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(HomeH1Palette.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(HomeH1PressableStyle(fill: HomeH1Palette.primaryButton))
            .disabled(isSwitching || !connectivity.isConnected)
        }
    }

    private func switchAvatar(to avatar: Avatar) {
        guard connectivity.isConnected else { return }
        generateHapticFeedback()
        isSwitching = true
        authManager.switchAvatar(to: avatar) { success in
            DispatchQueue.main.async {
                isSwitching = false
                guard success else { return }
                audioManager.playChangeSound()
                authManager.fetchAvatars {
                    previewName = nil
                }
            }
        }
    }

    // MARK: - Grid

    private func gridHeader(count: Int) -> some View {
        HStack {
            Text("もっているおとも \(count)体")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(HomeH1Palette.ink.opacity(0.75))

            Spacer()

            Menu {
                Picker("並び替え", selection: $sortOrder) {
                    ForEach(SortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(sortOrder.rawValue)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(HomeH1Palette.ink)
                .padding(.horizontal, 10)
                .frame(minHeight: 28)
                .background(HomeH1Palette.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(HomeH1Palette.ink.opacity(0.25), lineWidth: 1))
            }
        }
        .padding(.top, 2)
    }

    private func gridItem(_ avatar: Avatar, isOnStage: Bool) -> some View {
        let rarity = Self.rarity(for: avatar.name)
        let frameColor = rarity.map(Self.frameColor(for:)) ?? Self.frameColor(for: .normal)

        return Button {
            guard !isOnStage else { return }
            generateHapticFeedback()
            audioManager.playSound()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                previewName = avatar.name
            }
        } label: {
            VStack(spacing: 4) {
                Image(otomo: avatar.name)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 54, height: 54)

                Text("Lv.\(avatar.otomoProgress.level)")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(HomeH1Palette.ink)

                HStack(spacing: 6) {
                    miniStat(symbol: "heart.fill", value: avatar.effectiveHealth, color: HomeH1Palette.hp)
                    miniStat(symbol: "bolt.fill", value: avatar.effectiveAttack, color: HomeH1Palette.attack)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 8)
            .background(HomeH1Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isOnStage ? HomeH1Palette.ink : frameColor, lineWidth: isOnStage ? 3 : 2.5)
            }
            .overlay(alignment: .topLeading) {
                if let rarity {
                    Text(Self.shortLabel(for: rarity))
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(minHeight: 15)
                        .background(frameColor, in: Capsule())
                        .padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if avatar.usedFlag == 1 {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white, Color.green)
                        .padding(4)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if avatar.count > 1 {
                    Text("×\(avatar.count)")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(minHeight: 16)
                        .background(HomeH1Palette.ink, in: Capsule())
                        .offset(x: 4, y: 4)
                }
            }
            .scaleEffect(isOnStage ? 1.04 : 1)
        }
        .buttonStyle(ScaleButtonStyle())
        .accessibilityLabel(avatarAccessibilityLabel(avatar) + (avatar.usedFlag == 1 ? "、使用中" : ""))
        .accessibilityAddTraits(isOnStage ? .isSelected : [])
    }

    private func miniStat(symbol: String, value: Int, color: Color) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(color)
            Text("\(value)")
                .font(.system(size: value >= 100 ? 10 : 11, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeH1Palette.ink)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    /// 最後のマス。まだ持っていないおともを図鑑で見られるようにする。
    private var catalogItem: some View {
        Button {
            guard connectivity.isConnected else { return }
            generateHapticFeedback()
            audioManager.playSound()
            isPresentingCatalog = true
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 22, weight: .bold))
                Text("図鑑を見る")
                    .font(.system(size: 11, weight: .heavy))
            }
            .foregroundStyle(HomeH1Palette.ink.opacity(0.6))
            .frame(maxWidth: .infinity, minHeight: 92)
            .background(HomeH1Palette.surface.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(HomeH1Palette.ink.opacity(0.3), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
            }
        }
        .buttonStyle(ScaleButtonStyle())
    }

    // MARK: - Rarity

    private static func rarity(for name: String) -> Rarity? {
        IllustratedView.rarityByName[name]
    }

    /// 高いレア度ほど大きい。ガチャに無いおともは一番下。
    private static func rarityRank(_ name: String) -> Int {
        guard let rarity = rarity(for: name) else { return -1 }
        return Rarity.allCases.firstIndex(of: rarity) ?? -1
    }

    /// 白いカードの上で見分けられる枠の色。図鑑の色はゴットレアが白に近いので、ここでは別の色にする。
    private static func frameColor(for rarity: Rarity) -> Color {
        switch rarity {
        case .mythic: return Color(hex: "8E7CC3")
        case .legendRare: return Color(hex: "E0B000")
        default: return rarity.color
        }
    }

    private static func shortLabel(for rarity: Rarity) -> String {
        switch rarity {
        case .normal: return "N"
        case .rare: return "R"
        case .superRare: return "SR"
        case .ultraRare: return "UR"
        case .legendRare: return "LR"
        case .mythic: return "GR"
        case .ultimateRare: return "ULT"
        }
    }
}

private struct OtomoStatusStage: View {
    let avatar: Avatar
    let rarityTitle: String?
    let rarityDescription: String?
    let rarityColor: Color

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var stageFeetY: CGFloat?
    @State private var showsDetails = false

    private let panelColor = Color(hex: "FFFCF5")
    private let inset: CGFloat = 8
    private let portraitBottomInset: CGFloat = 28
    private let ringSize: CGFloat = 48

    private var growth: OtomoProgress { avatar.otomoProgress }
    private var skill: OtomoSkill.Details? { OtomoSkill(companionName: avatar.name)?.details }
    private var stageHeight: CGFloat { verticalSizeClass == .compact ? 154 : 248 }
    private var portraitMaxSize: CGFloat { verticalSizeClass == .compact ? 112 : 196 }

    var body: some View {
        GeometryReader { proxy in
            let contentWidth = min(proxy.size.width, 460)
            let statsWidth = min(68, max(56, contentWidth * 0.18))
            let portraitSize = min(portraitMaxSize, max(1, contentWidth - 2 * inset))

            ZStack(alignment: .bottom) {
                portrait(size: portraitSize)
                    .padding(.bottom, portraitBottomInset)

                skillRibbon
                    .padding(inset)
                    .padding(.leading, verticalSizeClass == .compact ? statsWidth + inset : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    levelBadge
                        .padding(.leading, (statsWidth - ringSize) / 2)
                    statsPanel
                        .frame(width: statsWidth)
                }
                .padding(.top, 4)
                .padding(.horizontal, inset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: contentWidth)
            .frame(maxWidth: .infinity)
        }
        .frame(height: stageHeight)
        .background {
            HomeH1Background(anchorY: stageFeetY)
                .allowsHitTesting(false)
        }
        .foregroundStyle(HomeH1Palette.ink)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(HomeH1Palette.ink, lineWidth: HomeH1Palette.borderWidth)
                .allowsHitTesting(false)
        }
        .onPreferenceChange(HomeStageFeetKey.self) { stageFeetY = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("otomo.status.stage")
        .sheet(isPresented: $showsDetails) {
            OtomoStatusDetailSheet(name: avatar.name, growth: growth, skill: skill)
        }
    }

    private func portrait(size: CGFloat) -> some View {
        HomeStageView(avatarName: avatar.name, size: size)
            .id(avatar.name)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: HomeStageFeetKey.self,
                        value: proxy.frame(in: .global).maxY - size * 0.025
                    )
                }
            }
    }

    private var levelBadge: some View {
        Button {
            showsDetails = true
        } label: {
            HStack(alignment: .top, spacing: 2) {
                ZStack {
                    Circle().fill(panelColor.opacity(0.88))
                    Circle().stroke(HomeH1Palette.experienceTrack, lineWidth: 5)
                    Circle().trim(from: 0, to: growth.fraction)
                        .stroke(HomeH1Palette.experienceFill, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("Lv.\(growth.level)")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(HomeH1Palette.experienceFill)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(5)
                }
                .padding(3)
                .frame(width: ringSize, height: ringSize)

                HStack(spacing: 5) {
                    Text(avatar.name)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let rarityTitle {
                        Text(rarityTitle)
                            .foregroundStyle(rarityColor)
                            .fixedSize()
                    }
                    if avatar.count > 1 {
                        Text("×\(avatar.count)")
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .padding(.trailing, 7)
                .frame(height: 18)
                .padding(.top, 2)
            }
            .background(alignment: .topLeading) {
                Capsule()
                    .fill(panelColor.opacity(0.88))
                    .frame(height: 18)
                    .padding(.leading, ringSize / 2)
                    .padding(.top, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("otomo.status.progress")
        .accessibilityLabel([
            avatar.name, rarityDescription, "所持\(avatar.count)体", "レベル\(growth.level)"
        ].compactMap { $0 }.joined(separator: "、"))
        .accessibilityValue(growth.remaining == 0 ? "レベルMAX" : "次のレベルまで\(growth.remaining)EXP")
        .accessibilityHint("レベルと固有スキルの詳細を開きます")
    }

    private var statsPanel: some View {
        VStack(spacing: 5) {
            stat(title: "HP", symbol: "heart.fill", value: avatar.effectiveHealth, color: HomeH1Palette.hp)
            Divider().padding(.horizontal, 8)
            stat(title: "攻撃", symbol: "bolt.fill", value: avatar.effectiveAttack, color: HomeH1Palette.attack)
        }
        .padding(.vertical, 4)
        .background(panelColor.opacity(0.88), in: RoundedRectangle(cornerRadius: 12))
    }

    private func stat(title: String, symbol: String, value: Int, color: Color) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.system(size: 9, weight: .bold))
            }
            Text(value.formatted())
                .font(.system(size: value >= 1_000 ? 14 : 17, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity, minHeight: 34)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)\(value)")
    }

    private var skillRibbon: some View {
        Button {
            showsDetails = true
        } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Label {
                        Text(skill?.title ?? "固有スキルなし")
                    } icon: {
                        Image(systemName: "sparkles")
                            .foregroundStyle(HomeH1Palette.experienceFill)
                    }
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    if let skill {
                        Text(skill.description)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(HomeH1Palette.ink.opacity(0.8))
                            .lineLimit(verticalSizeClass == .compact ? 1 : 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(panelColor.opacity(0.8), in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("otomo.skill.details")
        .accessibilityLabel(skill.map { "\($0.title)、\($0.description)" } ?? "固有スキルなし")
        .accessibilityHint("レベルと固有スキルの詳細を開きます")
    }
}

#Preview("オトモのステータス") {
    OtomoStatusStage(
        avatar: Avatar(name: "ネッキー", attack: 90, health: 130, usedFlag: 1, count: 2, otomoExperience: 70),
        rarityTitle: "N",
        rarityDescription: "ノーマル",
        rarityColor: .gray
    )
    .padding()
}

private struct OtomoStatusDetailSheet: View {
    let name: String
    let growth: OtomoProgress
    let skill: OtomoSkill.Details?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Image(otomo: name)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 160)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Lv.\(growth.level)")
                            .font(.headline)
                        ProgressView(value: growth.fraction)
                            .tint(HomeH1Palette.experienceFill)
                            .accessibilityLabel("経験値")
                        Text(growth.remaining == 0
                             ? "レベルMAX"
                             : "\(growth.current) / \(growth.required) EXP・次のLvまで \(growth.remaining) EXP")
                            .font(.subheadline.monospacedDigit())
                    }

                    if let skill {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("固有スキル")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Label(skill.title, systemImage: "sparkles")
                                .font(.headline)
                            Text(skill.description)
                        }
                    } else {
                        Text("固有スキルなし")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Custom Button Style
struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Preview
struct AvatarListView_Previews: PreviewProvider {
    static var previews: some View {
        AvatarListView(isPresenting: .constant(false))
            .environmentObject(ConnectivityMonitor.shared)
    }
}
