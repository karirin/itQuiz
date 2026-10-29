import SwiftUI
import UIKit

/// 専用画像は後日追加。名前のアセットがあれば自動的にそちらを優先する。
enum OtomoArtwork {
    static func imageName(for name: String) -> String {
        // 通常のおともは名前がそのままアセット名。全カードでUIImageを生成して存在確認しない。
        guard let companion = LimitedGachaEvent.companionByName[name] else { return name }
        guard UIImage(named: name) == nil else { return name }
        return companion.placeholderImageName
    }
}

extension Image {
    init(otomo name: String) {
        let imageName = OtomoArtwork.imageName(for: name)
        if imageName == "questionmark.circle.fill" {
            self.init(systemName: imageName)
        } else {
            self.init(imageName)
        }
    }
}

/// 日本時間の次の0:00に一度だけ更新する。毎秒のポーリングやサーバー定期実行は不要。
final class LimitedGachaClock: ObservableObject {
    @Published private(set) var now = LimitedGachaEvent.now
    private var midnightTimer: Timer?

    func refresh() {
        stop()
        now = LimitedGachaEvent.now
        let calendar = LimitedGachaEvent.calendar
        guard let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
              midnight > Date() else { return }
        let timer = Timer(fire: midnight, interval: 0, repeats: false) { [weak self] _ in
            self?.refresh()
        }
        midnightTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stop() {
        midnightTimer?.invalidate()
        midnightTimer = nil
    }

    deinit { midnightTimer?.invalidate() }
}

struct LimitedGachaRefreshModifier: ViewModifier {
    let clock: LimitedGachaClock
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { clock.refresh() }
            .onDisappear { clock.stop() }
            .onChange(of: scenePhase) { phase in
                if phase == .active { clock.refresh() } else { clock.stop() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                clock.refresh()
            }
    }
}

struct LimitedGachaCard: View {
    let event: LimitedGachaEvent
    let now: Date
    let artworkImageName: String
    let action: () -> Void

    private var accent: Color { Color(hex: event.accentHex) }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("期間限定イベント", systemImage: event.symbol)
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Text("全\(event.companions.count)体")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.8), radius: 3, y: 1)

                Text(event.title)
                    .font(GachaFont.display(28, relativeTo: .title))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.8), radius: 4, y: 2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(event.subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.8), radius: 3, y: 1)

                Color.clear.frame(height: 140)
                    .accessibilityHidden(true)

                Text(event.periodText(at: now))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    GachaCoinIcon(size: 20)
                    Text(event.coinCost.formatted())
                        .font(.system(size: 22, weight: .bold))
                        .monospacedDigit()
                    Text("/ 1回")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    HStack(spacing: 5) {
                        Text("イベントへ")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(accent.opacity(0.28), in: Capsule())
                    .overlay(Capsule().stroke(accent.opacity(0.7), lineWidth: 1))
                }
                .foregroundColor(GachaTheme.goldLight)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GeometryReader { geometry in
                    ZStack {
                        if UIImage(named: artworkImageName) != nil {
                            Image(artworkImageName)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                        } else {
                            // 横長画像のみのイベントは背景を補って全身を残す。
                            Image(event.bannerImageName)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                                .blur(radius: 16, opaque: true)

                            Image(event.bannerImageName)
                                .resizable()
                                .scaledToFit()
                                .mask(LinearGradient(stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: .black, location: 0.08),
                                    .init(color: .black, location: 0.92),
                                    .init(color: .clear, location: 1)
                                ], startPoint: .top, endPoint: .bottom))
                                .frame(width: geometry.size.width, height: geometry.size.height)
                        }

                        LinearGradient(stops: [
                            .init(color: .black.opacity(0.78), location: 0),
                            .init(color: .black.opacity(0.62), location: 0.24),
                            .init(color: .black.opacity(0.02), location: 0.42),
                            .init(color: .clear, location: 0.66),
                            .init(color: .black.opacity(0.65), location: 0.82),
                            .init(color: .black.opacity(0.86), location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .clipped()
                }
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: GachaTheme.cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: GachaTheme.cornerRadius)
                .stroke(accent.opacity(0.8), lineWidth: 1))
            .overlay(GachaCornerBrackets(length: 14)
                .stroke(accent.opacity(0.8), lineWidth: 2)
                .padding(6))
            .shadow(color: accent.opacity(0.15), radius: 20, y: 6)
        }
        .buttonStyle(GachaButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("期間限定、\(event.title)、\(event.periodText(at: now))、全\(event.companions.count)体、1回\(event.coinCost)コイン")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("limited-gacha-\(event.id)")
    }
}

struct LimitedGachaPeriodBanner: View {
    let event: LimitedGachaEvent
    let now: Date

    var body: some View {
        VStack(spacing: 8) {
            Label(event.isActive(at: now) ? "期間限定・開催中" : "開催期間が終了しました", systemImage: event.symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Color(hex: event.accentHex))
            Text(event.periodText(at: now))
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(GachaTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

struct LimitedGachaView: View {
    let event: LimitedGachaEvent
    private let manager: GachaManager
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var audioManager = AudioManager.shared
    @StateObject private var reward = Reward()
    @StateObject private var clock = LimitedGachaClock()
    @Environment(\.dismiss) private var dismiss
    @State private var coinReadRequestID = UUID()
    @State private var coinReadError: String?
    @State private var balance = 0
    @State private var isDrawing = false
    @State private var summon: GachaFiveReward?
    @State private var result: GachaFiveReward?
    @State private var errorMessage: String?
    @State private var showCoinModal = false

    init(event: LimitedGachaEvent) {
        self.event = event
        manager = GachaManager(event: event)
    }

    var body: some View {
        ZStack {
            if let result {
                GachaResultView(item: result.item, gachaCost: manager.gachaCost,
                                onClose: { self.result = nil }, onPlayAgain: draw,
                                isNew: result.isNew)
            } else {
                lobby
            }
            if showCoinModal {
                CoinModalView(audioManager: audioManager, isPresented: $showCoinModal)
            }
            if isDrawing {
                Color.black.opacity(0.3).ignoresSafeArea()
                ProgressView("召喚を準備中…")
                    .tint(GachaTheme.goldLight)
                    .padding(24)
                    .background(GachaTheme.surface, in: RoundedRectangle(cornerRadius: GachaTheme.cornerRadius))
            }
        }
        .allowsHitTesting(!isDrawing)
        .modifier(LimitedGachaRefreshModifier(clock: clock))
        .modifier(CoinBalanceStatusModifier(error: $coinReadError, reload: refreshBalance))
        .onAppear {
            refreshBalance()
            reward.LoadReward()
        }
        .onChange(of: showCoinModal) { _ in refreshBalance() }
        .onChange(of: reward.rewardEarned) { earned in
            if earned {
                refreshBalance()
                reward.rewardEarned = false
            }
        }
        .fullScreenCover(item: $summon) { draw in
            GachaAnimationView(rarity: draw.item.rarity, item: draw.item) {
                result = draw
                summon = nil
                refreshBalance()
            }
        }
        .alert("ガチャを引けませんでした", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var lobby: some View {
        GachaLobbyScreen(
            gachaTitle: event.title, heroImageName: event.companions.last!.name,
            backgroundImageName: "", ticketType: nil, ticketCount: 0,
            userMoney: balance, cost: manager.gachaCost,
            isDrawEnabled: !isDrawing && event.isActive(at: clock.now) && balance >= manager.gachaCost,
            rewardLoaded: reward.rewardLoaded, catalogItems: manager.catalogItems,
            onBack: { AudioManager.shared.playCancelSound(); dismiss() },
            onCoinTap: { showCoinModal = true },
            onDraw: draw, onTicketDraw: {}, onRewardAd: {
                if reward.rewardLoaded { reward.ShowReward() }
            },
            batchManager: manager, onBatchCompleted: refreshBalance,
            limitedEvent: event, eventDate: clock.now
        )
    }

    private func draw() {
        guard !isDrawing, summon == nil else { return }
        guard manager.isAvailable else {
            clock.refresh()
            errorMessage = "開催期間が終了しました。ガチャ一覧に戻ってご確認ください。"
            return
        }
        guard let item = manager.drawGacha() else { return }
        isDrawing = true
        let pending = GachaFiveReward(item: item, isNew: !authManager.avatars.contains { $0.name == item.name })
        let avatar = Avatar(name: item.name, attack: item.attack, health: item.health, usedFlag: 0, count: 1)
        authManager.commitGachaResult(avatar: avatar, coinCost: manager.gachaCost, limitedEvent: event) { success in
            isDrawing = false
            refreshBalance()
            guard success else {
                if !manager.isAvailable {
                    clock.refresh()
                    errorMessage = "開催期間が終了しました。コインは消費されていません。"
                } else {
                    errorMessage = authManager.availableMoney < manager.gachaCost
                        ? "コインが足りません。1回\(manager.gachaCost)コインが必要です。"
                        : "通信状態を確認して再度お試しください。"
                }
                return
            }
            authManager.recordGachaUsed()
            authManager.fetchAvatars {}
            AudioManager.shared.playSound()
            summon = pending
        }
    }

    private func refreshBalance() {
        let requestID = UUID()
        coinReadRequestID = requestID
        authManager.fetchCoinBalance { result in
            guard requestID == coinReadRequestID else { return }
            switch result {
            case .success(let money):
                balance = money
                coinReadError = nil
            case .failure:
                balance = 0
                coinReadError = "通信状態を確認して、再読み込みしてください。"
            }
        }
    }
}

private extension LimitedGachaTier {
    var title: String {
        switch self {
        case .rare: return "レア"
        case .superRare: return "スーパーレア"
        case .ultraRare: return "ウルトラレア"
        case .legendRare: return "レジェンドレア"
        case .highest: return "神レア"
        }
    }
}

#if DEBUG
#Preview("季節ガチャ") {
    LimitedGachaDesignPreview(event: .halloween)
}

/// 本番のコイン消費・付与を実行しない表示確認用画面。
struct LimitedGachaDesignPreview: View {
    let event: LimitedGachaEvent
    @StateObject private var clock = LimitedGachaClock()
    @State private var draw: GachaFiveReward?

    var body: some View {
        GachaLobbyScreen(
            gachaTitle: event.title, heroImageName: event.companions.last!.name,
            backgroundImageName: "", ticketType: nil, ticketCount: 0,
            userMoney: 10000, cost: event.coinCost, isDrawEnabled: event.isActive(at: clock.now),
            rewardLoaded: false, catalogItems: GachaManager(event: event).catalogItems,
            onBack: {}, onCoinTap: {}, onDraw: {
                guard let item = GachaManager(event: event).drawGacha() else { return }
                draw = GachaFiveReward(item: item, isNew: true)
            }, onTicketDraw: {}, onRewardAd: {},
            limitedEvent: event, eventDate: clock.now
        )
        .modifier(LimitedGachaRefreshModifier(clock: clock))
        .fullScreenCover(item: $draw) { reward in
            GachaResultView(item: reward.item, gachaCost: event.coinCost,
                            onClose: { draw = nil }, onPlayAgain: { draw = nil }, isNew: true)
        }
    }
}
#endif
