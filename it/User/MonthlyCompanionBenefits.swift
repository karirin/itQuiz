import Foundation

/// ホームだけに使う見た目。所持おとも・装備・戦闘データとは別に端末内へ保存する。
struct MonthlyCompanionBenefits: Codable, Equatable {
    enum Item: String, CaseIterable, Codable {
        case companion, outfit, frame

        var title: String {
            switch self {
            case .companion: return "おとも"
            case .outfit: return "衣装"
            case .frame: return "フレーム"
            }
        }
    }

    // 日本時間の年月（例 202612）。翌年の同じ月も別の受け取りとして扱う。
    private(set) var claimed: Set<Int> = []
    private(set) var equipped: [Item: Int] = [:]

    static func key(_ accountID: String) -> String {
        "home.monthlyCompanion.v1.\(accountID)"
    }

    static func load(_ data: Data) -> Self {
        (try? JSONDecoder().decode(Self.self, from: data)) ?? Self()
    }

    static func period(at date: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar.component(.year, from: date) * 100 + calendar.component(.month, from: date)
    }

    mutating func claim(_ period: Int, at date: Date, isMember: Bool) -> Bool {
        guard isMember, period == Self.period(at: date) else { return false }
        return claimed.insert(period).inserted
    }

    mutating func toggle(_ item: Item, period: Int, isMember: Bool) -> Bool {
        guard isMember, claimed.contains(period) else { return false }
        equipped[item] = equipped[item] == period ? nil : period
        return true
    }

    /// 試着は選択中の枠だけを差し替え、保存データは変更しない。
    func preview(_ item: Item, period: Int, tryingOn: Bool) -> [Item: Int] {
        var result = equipped
        result[item] = tryingOn ? period : nil
        return result
    }
}

#if canImport(UIKit)
import SwiftUI

private typealias BenefitItem = MonthlyCompanionBenefits.Item

/// 季節のおともは絵だけを利用する。通常のガチャの排出・取得とは独立。
private struct MonthlyArtwork {
    let companion: String
    let outfit: String
    let outfitName: String
    let background: String
    let symbol: String

    init(_ companion: String, _ outfit: String, _ outfitName: String, _ background: String, _ symbol: String) {
        self.companion = companion
        self.outfit = outfit
        self.outfitName = outfitName
        self.background = background
        self.symbol = symbol
    }

    static func forPeriod(_ period: Int) -> Self {
        switch period % 100 {
        case 1: return Self("福鈴こま犬", "スノーライム", "赤いマフラー", "HomeBackgroundMeadowNewYear", "sun.max.fill")
        case 2: return Self("まめまる", "赤鬼ライム", "赤鬼の衣装", "HomeBackgroundMeadowWinter", "bolt.fill")
        case 3: return Self("桜の精さくらん", "新入生ライム", "新入生の衣装", "HomeBackgroundSakuraGarden", "leaf.fill")
        case 4: return Self("花びらモモン", "新入生ライム", "新入生の衣装", "HomeBackgroundMeadowSpring", "graduationcap.fill")
        case 5: return Self("春風こもり", "星飾りライム", "星飾り", "HomeBackgroundSunlitForest", "wind")
        case 6: return Self("しずくるん", "レインコートライム", "レインコート", "HomeBackgroundMeadowSpringEvening", "drop.fill")
        case 7: return Self("笹舟うさぎルナ", "星飾りライム", "星飾り", "HomeBackgroundStarlitSkyGarden", "star.fill")
        case 8: return Self("提灯ほたる", "金魚ライム", "金魚の衣装", "HomeBackgroundMeadowSummerFestival", "fish.fill")
        case 9: return Self("流れ星モモ", "星飾りライム", "星飾り", "HomeBackgroundMeadowAutumnNight", "moon.fill")
        case 10: return Self("黒猫うっさん", "かぼちゃライム", "かぼちゃの衣装", "HomeBackgroundMeadowHalloweenNight", "moon.stars.fill")
        case 11: return Self("お菓子職人クッキ", "スノーライム", "赤いマフラー", "HomeBackgroundAutumnVillage", "leaf.fill")
        default: return Self("スノーライム", "スノーライム", "赤いマフラー", "HomeBackgroundMeadowChristmasNight", "snowflake")
        }
    }

    func title(for item: BenefitItem) -> String {
        switch item {
        case .companion: return companion
        case .outfit: return outfitName
        case .frame: return "金色のフレーム"
        }
    }
}

/// 親が会員状態を確認し、アカウント変更時は .id で保存先を切り替える。
struct MonthlyCompanionHomeStage: View {
    let avatarName: String
    let size: CGFloat
    @AppStorage private var data: Data

    init(accountID: String, avatarName: String, size: CGFloat) {
        self.avatarName = avatarName
        self.size = size
        _data = AppStorage(wrappedValue: Data(), MonthlyCompanionBenefits.key(accountID))
    }

    var body: some View {
        let benefits = MonthlyCompanionBenefits.load(data)
        let selected = benefits.equipped.filter { benefits.claimed.contains($0.value) }
        MonthlyCompanionStage(avatarName: avatarName, size: size, selected: selected)
    }
}

private struct MonthlyCompanionStage: View {
    let avatarName: String
    let size: CGFloat
    let selected: [BenefitItem: Int]

    var body: some View {
        let guest = selected[.companion].map { MonthlyArtwork.forPeriod($0).companion }
        let main = selected[.outfit].map { MonthlyArtwork.forPeriod($0).outfit } ?? avatarName
        let frame = selected[.frame].map { MonthlyArtwork.forPeriod($0).symbol }
        let diameter = size * (guest == nil ? 1 : 0.86)
        ZStack(alignment: .bottom) {
            HomeStageView(avatarName: main, size: frame == nil ? diameter : diameter * 0.8)
                .id(main)
                .padding(.bottom, frame == nil ? 0 : diameter * 0.1)
                .overlay {
                    if let frame {
                        goldFrame(symbol: frame, diameter: diameter)
                            .allowsHitTesting(false)
                    }
                }
                .offset(x: guest == nil ? 0 : -size * 0.13)
            if let guest {
                Image(otomo: guest)
                    .resizable().scaledToFit()
                    .frame(width: size * 0.52, height: size * 0.52)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 3)
                    .offset(x: size * 0.35)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size, height: size * 1.06, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func goldFrame(symbol: String, diameter: CGFloat) -> some View {
        let gold = LinearGradient(colors: [Color(hex: "FFF5AC"), Color(hex: "FFBD33"), Color(hex: "CD7814")],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        return Circle()
            .strokeBorder(gold, lineWidth: diameter * 0.036)
            .frame(width: diameter, height: diameter)
            .overlay(alignment: .topTrailing) {
                Image(systemName: symbol)
                    .font(.system(size: max(1, diameter * 0.11), weight: .bold))
                    .foregroundStyle(Color(hex: "794609"))
                    .frame(width: diameter * 0.2, height: diameter * 0.2)
                    .background(gold, in: Circle())
                    .padding(diameter * 0.04)
            }
            .shadow(color: .black.opacity(0.2), radius: 2, y: 2)
    }
}

struct MonthlyCompanionBenefitsView: View {
    let accountID: String
    let avatarName: String
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var clock = LimitedGachaClock()
    @AppStorage private var data: Data
    @State private var previousPeriod: Int?
    @State private var item: BenefitItem = .companion
    @State private var tryingOn = true
    @State private var showsPlan = false

    init(accountID: String, avatarName: String) {
        self.accountID = accountID
        self.avatarName = avatarName
        _data = AppStorage(wrappedValue: Data(), MonthlyCompanionBenefits.key(accountID))
    }

    private var current: Int { MonthlyCompanionBenefits.period(at: clock.now) }
    private var period: Int { previousPeriod ?? current }
    private var artwork: MonthlyArtwork { .forPeriod(period) }
    private var benefits: MonthlyCompanionBenefits { .load(data) }
    private var isMember: Bool { appState.hasResolvedSubscriptionState && appState.isSubscribed }
    private var claimed: Bool { benefits.claimed.contains(period) }
    private var equipped: Bool { isMember && benefits.equipped[item] == period }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    periodMenu
                    preview
                    controls
                    action
                    Text("会員期間中、この端末のホームで使えます。冒険中のおともや能力は変わりません。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(previousPeriod == nil ? "今月の会員特典" : "受け取った特典")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .modifier(LimitedGachaRefreshModifier(clock: clock))
        .onChange(of: current) { _ in previousPeriod = nil; tryingOn = true }
        .sheet(isPresented: $showsPlan) {
            PreView(audioManager: .shared, source: .monthlyCompanion)
                .environmentObject(appState)
        }
    }

    private var periodMenu: some View {
        HStack {
            Label("プレミアムプラン", systemImage: "crown.fill")
                .font(.subheadline.bold())
            Spacer()
            let past = benefits.claimed.filter { $0 < current }.sorted(by: >)
            if !past.isEmpty {
                Menu {
                    Button("今月の特典") { previousPeriod = nil; tryingOn = true }
                    ForEach(past, id: \.self) { value in
                        Button("\(String(value / 100))年\(value % 100)月") {
                            previousPeriod = value
                            tryingOn = true
                        }
                    }
                } label: {
                    Label("\(String(period / 100))年\(period % 100)月", systemImage: "chevron.down")
                        .font(.subheadline.bold())
                }
            }
        }
    }

    private var preview: some View {
        let wardrobe = isMember ? benefits : MonthlyCompanionBenefits()
        let selection = wardrobe.preview(item, period: period, tryingOn: tryingOn)
        return VStack(spacing: 8) {
            Label("\(period % 100)月の特典セット", systemImage: "crown.fill")
                .font(.subheadline.bold())
                .foregroundStyle(Color(hex: "FFE392"))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(.black.opacity(0.54), in: Capsule())
            MonthlyCompanionStage(avatarName: avatarName, size: 154, selected: selection)
                .environment(\.isOtomoTabActive, !showsPlan)
            Text(tryingOn ? artwork.title(for: item) : "試着前")
                .font(.title3.bold()).foregroundStyle(.white)
                .shadow(color: .black, radius: 3, y: 1)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background {
            Image(artwork.background)
                .resizable().scaledToFill()
                .overlay(LinearGradient(colors: [.black.opacity(0.16), .clear, .black.opacity(0.65)],
                                        startPoint: .top, endPoint: .bottom))
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("benefits.preview")
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("特典", selection: $item) {
                ForEach(BenefitItem.allCases, id: \.self) { item in Text(item.title).tag(item) }
            }
            .pickerStyle(.segmented)
            .onChange(of: item) { _ in tryingOn = true }
            Toggle("ホームでの見た目を試す", isOn: $tryingOn)
                .font(.subheadline.bold())
                .accessibilityIdentifier("benefits.tryOn")
            Text(description)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            if claimed {
                Label(equipped ? "ホームに設定中" : "受け取り済み", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.green)
            } else {
                let days = LimitedGachaEvent.calendar.range(of: .day, in: .month, for: clock.now)?.count ?? 0
                HStack {
                    Text("受け取り期間").foregroundStyle(.secondary)
                    Spacer()
                    Text("\(current % 100)月\(days)日まで").bold()
                }
                .font(.subheadline)
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var description: String {
        switch item {
        case .companion: return "ホームのおともの隣に\(artwork.companion)が登場します。"
        case .outfit: return "ホームに\(artwork.outfitName)を着けたライムを表示します。"
        case .frame: return "ホームのおともに金色のフレームを付けます。"
        }
    }

    private var buttonTitle: String {
        if !isMember { return "プレミアムプランを見る" }
        if !claimed { return "今月の特典を受け取る" }
        if equipped { return "元に戻す" }
        switch item {
        case .companion: return "ホームに迎える"
        case .outfit: return "衣装を着せる"
        case .frame: return "フレームを付ける"
        }
    }

    @ViewBuilder
    private var action: some View {
        if !appState.hasResolvedSubscriptionState {
            Button("会員情報を再確認") { Task { await appState.refreshSubscriptionState() } }
        } else if accountID.isEmpty {
            Text("アカウント情報を確認中です")
        } else {
            Button(action: performAction) {
                Label(buttonTitle, systemImage: equipped ? "arrow.uturn.backward" : "gift.fill")
                    .font(.headline)
                    .foregroundStyle(HomeH1Palette.ink)
                    .multilineTextAlignment(.center)
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(LinearGradient(colors: [Color(hex: "FFF0B2"), Color(hex: "FFCB56")],
                                               startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .orange.opacity(0.3), radius: 1, y: 3)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("benefits.action")
        }
    }

    private func performAction() {
        guard !accountID.isEmpty, accountID == AuthManager.shared.currentUserId,
              appState.hasResolvedSubscriptionState else { return }
        generateHapticFeedback()
        guard isMember else { showsPlan = true; return }
        var updated = benefits
        if claimed {
            guard updated.toggle(item, period: period, isMember: isMember) else { return }
            tryingOn = updated.equipped[item] == period
        } else {
            guard updated.claim(period, at: LimitedGachaEvent.now, isMember: isMember) else {
                clock.refresh()
                return
            }
        }
        if let encoded = try? JSONEncoder().encode(updated) { data = encoded }
    }
}
#endif
