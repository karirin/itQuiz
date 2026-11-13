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
    /// ステージ上のおともの足元のy座標（グローバル座標）。背景の広場をここに合わせる。
    @State private var stageFeetY: CGFloat?

    private static let stageHeight: CGFloat = 250
    private static let otomoSize: CGFloat = 170

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 10)]

    init(isPresenting: Binding<Bool>) {
        _isPresenting = isPresenting
    }

    @EnvironmentObject private var connectivity: ConnectivityMonitor

    private var displayedAvatars: [Avatar] {
        connectivity.isConnected ? authManager.avatars : (authManager.offlineOwnedAvatars ?? [])
    }

    private var usedAvatar: Avatar? {
        displayedAvatars.first { $0.usedFlag == 1 }
    }

    /// ステージに出すおとも。プレビュー中の名前が一覧から消えたら使用中に戻す。
    private var stageAvatar: Avatar? {
        if let previewName, let avatar = displayedAvatars.first(where: { $0.name == previewName }) {
            return avatar
        }
        return usedAvatar ?? displayedAvatars.first
    }

    private var sortedAvatars: [Avatar] {
        // 使用中は常に先頭。残りは選んだ順で並べ、同じなら名前順。
        displayedAvatars.sorted { lhs, rhs in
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
        VStack(spacing: 12) {
            header

            if !connectivity.isConnected && authManager.offlineOwnedAvatars == nil {
                OfflineUnavailableView(featureName: "おとも一覧")
            } else if selectedTab == 0 || !connectivity.isConnected {
                otomoTab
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
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Text(selectedTab == 0 || !connectivity.isConnected ? "おとも一覧" : "持ち物")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeH1Palette.ink)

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

    private var otomoTab: some View {
        VStack(spacing: 12) {
            if let avatar = stageAvatar {
                stage(for: avatar)
                switchButton(for: avatar)
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    gridHeader
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(sortedAvatars, id: \.name) { avatar in
                            gridItem(avatar)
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

    // MARK: - Stage

    private func stage(for avatar: Avatar) -> some View {
        ZStack {
            HomeH1Background(anchorY: stageFeetY)
                .allowsHitTesting(false)

            GeometryReader { proxy in
                HomeStageView(avatarName: avatar.name, size: Self.otomoSize)
                    .id(avatar.name)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 14)
                    .preference(
                        key: HomeStageFeetKey.self,
                        value: proxy.frame(in: .global).maxY - 14 - Self.otomoSize * 0.025
                    )
            }

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(avatar.name)
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 30)
                            .background(HomeH1Palette.ink, in: Capsule())

                        if let rarity = Self.rarity(for: avatar.name) {
                            rarityChip(rarity)
                        }
                        growthChip(avatar.otomoProgress)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 6) {
                        statChip(symbol: "heart.fill", value: avatar.effectiveHealth, color: HomeH1Palette.hp)
                        statChip(symbol: "bolt.fill", value: avatar.effectiveAttack, color: HomeH1Palette.attack)
                        if avatar.count > 1 {
                            statChip(symbol: "square.stack.fill", value: avatar.count, color: HomeH1Palette.ink, prefix: "×")
                        }
                    }
                }
                Spacer()
            }
            .padding(12)
        }
        .frame(height: Self.stageHeight)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(HomeH1Palette.ink, lineWidth: HomeH1Palette.borderWidth)
        }
        .onPreferenceChange(HomeStageFeetKey.self) { stageFeetY = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stageAccessibilityLabel(avatar))
    }

    private func stageAccessibilityLabel(_ avatar: Avatar) -> String {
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

    private func growthChip(_ growth: OtomoProgress) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lv.\(growth.level)")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
            ProgressView(value: growth.fraction)
                .tint(HomeH1Palette.experienceFill)
                .frame(width: 78)
            Text(growth.remaining == 0 ? "レベルMAX" : "次まで \(growth.remaining) EXP")
                .font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(HomeH1Palette.ink)
        .monospacedDigit()
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(HomeH1Palette.surface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func statChip(symbol: String, value: Int, color: Color, prefix: String = "") -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
            Text("\(prefix)\(value)")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeH1Palette.ink)
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(HomeH1Palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(HomeH1Palette.ink.opacity(0.25), lineWidth: 1))
    }

    private func rarityChip(_ rarity: Rarity) -> some View {
        Text(rarity.displayString)
            .font(.system(size: 11, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(minHeight: 22)
            .background(Self.frameColor(for: rarity), in: Capsule())
            .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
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

    private var gridHeader: some View {
        HStack {
            Text("もっているおとも \(displayedAvatars.count)体")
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

    private func gridItem(_ avatar: Avatar) -> some View {
        let isOnStage = stageAvatar?.name == avatar.name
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
        .accessibilityLabel(stageAccessibilityLabel(avatar) + (avatar.usedFlag == 1 ? "、使用中" : ""))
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
