import SwiftUI

/// ホームH-1「上は見る・下は押す」。上半分はオトモとステータスを見せ、押すものは下半分に集める。
/// 状態と遷移はContentViewが持ち、この画面は値とクロージャだけを受け取る。
struct HomeH1View: View {
    let status: HomeH1Status
    let avatarName: String
    let suggestion: HomeOtomoSuggestion
    let canShowNextSuggestion: Bool
    let isSubscribed: Bool
    let otomoLineContext: HomeOtomoLineContext
    let menuState: HomeMenuState
    @Binding var isPresentingMenu: Bool
    let registerName: () -> Void
    let showUpdates: () -> Void
    let startSuggestion: () -> Void
    let showNextSuggestion: () -> Void
    let openDungeon: () -> Void
    let openLearningMode: () -> Void
    let openStory: () -> Void
    let openMenuDestination: (HomeMenuDestination) -> Void
    var isBackgroundMotionEnabled = true

    @State private var pendingMenuDestination: HomeMenuDestination?
    /// オトモの足元のy座標（グローバル座標）。背景の広場をここに合わせる。
    @State private var stageFeetY: CGFloat?

    private static let maxStageSize: CGFloat = 260

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HomeH1Header(status: status, registerName: registerName, showUpdates: showUpdates)
                HomeH1OtomoStatusRow(status: status)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            // 縦が短い端末では、ボタンや文字ではなくオトモの絵を小さくして1画面に収める。
            GeometryReader { proxy in
                let size = max(0, min(proxy.size.height / 1.06, proxy.size.width * 0.7, Self.maxStageSize))
                HomeStageView(avatarName: avatarName, size: size)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    // 足元の影の中心。HomeStageViewは下寄せなので、枠の下端から影の分だけ上になる。
                    .preference(key: HomeStageFeetKey.self, value: proxy.frame(in: .global).maxY - size * 0.025)
            }
            .frame(minHeight: 0)

            VStack(spacing: 12) {
                HomeOtomoBubble(
                    suggestion: suggestion,
                    isSubscribed: isSubscribed,
                    lineContext: otomoLineContext,
                    canShowNext: canShowNextSuggestion,
                    action: startSuggestion,
                    showNext: showNextSuggestion
                )

                HomeActionRow(
                    missionBadgeCount: menuState.missionClaimableCount,
                    menuBadgeCount: menuState.totalBadgeCount,
                    openDungeon: openDungeon,
                    openLearningMode: openLearningMode,
                    openStory: openStory,
                    // ガチャ・ミッションはシートを通さず、メニューと同じ入口から直接開く。
                    openGacha: { openMenuDestination(.gacha) },
                    openMission: { openMenuDestination(.mission) },
                    openMenu: {
                        generateHapticFeedback()
                        isPresentingMenu = true
                    }
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            // タブバーとの押し間違いを防ぐため、少し間を空ける。
            .padding(.bottom, 14)
            // 押すものは本来の高さを保ち、縦が足りないときはオトモの絵だけを小さくする。
            .fixedSize(horizontal: false, vertical: true)
        }
        .onPreferenceChange(HomeStageFeetKey.self) { stageFeetY = $0 }
        .background {
            HomeH1Background(anchorY: stageFeetY, isMotionEnabled: isBackgroundMotionEnabled && !isPresentingMenu)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        // シートを閉じきってから画面遷移する。
        .sheet(isPresented: $isPresentingMenu, onDismiss: {
            guard let destination = pendingMenuDestination else { return }
            pendingMenuDestination = nil
            openMenuDestination(destination)
        }) {
            HomeMenuSheet(state: menuState) { destination in
                pendingMenuDestination = destination
                isPresentingMenu = false
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Preview

private struct HomeH1PreviewHost: View {
    var userName = "ユーザー名"
    var suggestions: [HomeOtomoSuggestion] = [
        .learning(.savedITReview(DailyReviewProgress(incorrectCount: 12, questionCount: 5, answeredCount: 0))),
        .learning(.scheduledReview(count: 8))
    ]
    @State private var index = 0
    @State private var isPresentingMenu = false

    var body: some View {
        TabView {
            HomeH1View(
                status: HomeH1Status(userName: userName, level: 12, experience: 64, maxExperience: 100,
                                     coins: 300, otomoName: "ネッキー", hp: 120, attack: 40),
                avatarName: "",
                suggestion: suggestions[index % suggestions.count],
                canShowNextSuggestion: suggestions.count > 1,
                isSubscribed: true,
                otomoLineContext: HomeOtomoLineContext(date: Date(), otomoName: "ネッキー", loginStreak: 5),
                menuState: HomeMenuState(missionClaimableCount: 2, incomingBattleCount: 1,
                                         guildName: "ITクエスト団", guildProgress: 0.6, guildProgressLabel: "達成60%"),
                isPresentingMenu: $isPresentingMenu,
                registerName: {}, showUpdates: {}, startSuggestion: {},
                showNextSuggestion: { index += 1 },
                openDungeon: {}, openLearningMode: {}, openStory: {}, openMenuDestination: { _ in }
            )
            .tabItem { Label("ホーム", systemImage: "house") }
            Text("学習モード").tabItem { Label("学習モード", systemImage: "book.fill") }
            Text("おとも一覧").tabItem { Label("おとも一覧", systemImage: "square.grid.2x2") }
            Text("分析").tabItem { Label("分析", systemImage: "chart.pie") }
            Text("設定").tabItem { Label("設定", systemImage: "gearshape.fill") }
        }
    }
}

struct HomeH1View_Previews: PreviewProvider {
    static var previews: some View {
        HomeH1PreviewHost()
            .previewDevice(PreviewDevice(rawValue: "iPhone SE (3rd generation)"))
            .previewDisplayName("H-1 iPhone SE（第3世代）")

        HomeH1PreviewHost()
            .previewDevice(PreviewDevice(rawValue: "iPhone 16 Pro Max"))
            .previewDisplayName("H-1 iPhone 16 Pro Max")

        HomeH1PreviewHost(userName: "", suggestions: [.initialPractice, .registerName])
            .previewDevice(PreviewDevice(rawValue: "iPhone SE (3rd generation)"))
            .previewDisplayName("H-1 初回練習・名前未登録（SE）")

        HomeH1PreviewHost(suggestions: [.allDone])
            .previewDevice(PreviewDevice(rawValue: "iPhone 16 Pro Max"))
            .previewDisplayName("H-1 今日の学習が完了（Pro Max）")
    }
}

