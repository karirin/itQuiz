//  TopView.swift
//  it
//
//  Created by hashimo ryoya on 2023/09/22.
//

import SwiftUI
import UIKit
import AppVersionMonitorSwiftUI

struct ViewPositionKey5: PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

private struct BasicsBattlePresentedKey: EnvironmentKey {
    static let defaultValue: Binding<Bool> = .constant(false)
}

extension EnvironmentValues {
    var basicsBattlePresented: Binding<Bool> {
        get { self[BasicsBattlePresentedKey.self] }
        set { self[BasicsBattlePresentedKey.self] = newValue }
    }
}

struct TopView: View {
    static let samplePaymentDates: [Date] = [Date()]
    var isReturningLaunch = false
    @State private var isPresentingAvatarList: Bool = false
    @State private var isPresentingQuizList: Bool = false
    @State private var flag: Bool = false
    @State private var buttonRect: CGRect = .zero
    @State private var bubbleHeight: CGFloat = 0.0
    @State var isAlert: Bool = false
    // ライフサイクル通知だけに使う。毎秒のスタミナ更新で全タブを再評価しない。
    private let storyViewModel = PositionViewModel.shared
    @Environment(\.scenePhase) var scenePhase
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    @State private var selectedTab: MainTab = {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-R2QAOpenCompanions") { return .companions }
#endif
        return .home
    }()
    @State private var isRankedLeaguePresented = false
    @State private var homeBasicsBattle = false
    @State private var settingsBasicsBattle = false
    @ObservedObject private var learningTour = InitialLearningTour.shared

    private var hidesMainTabs: Bool {
        learningTour.isActive ||
        (selectedTab == .home && (isRankedLeaguePresented || homeBasicsBattle)) ||
        (selectedTab == .settings && settingsBasicsBattle)
    }

    private func recordWeekActive() {
        let owner = AuthManager.shared.currentUserId ?? InitialLearningPlanStore.localGuestID
        OtomoWeekExperiment.shared.recordActive(userID: owner)
    }

    var body: some View {
        ZStack{
                Image("背景")
                                .resizable()
            VStack(spacing: 0) {
                TabView(selection: $selectedTab) {
                    HStack{
                            ContentView(
                                openAnalysis: { selectedTab = .analysis },
                                onRankedLeaguePresentationChanged: { isRankedLeaguePresented = $0 },
                                allowsReturningLaunchUpdate: isReturningLaunch && selectedTab == .home
                            )
                            .environment(\.isOtomoTabActive, selectedTab == .home)
                            .background(Color("sky"))
                        }
                        .toolbar(.hidden, for: .tabBar)
                        .tabItem {
                            Image(systemName: "house")
                                .padding()
                            Text("ホーム")
                                .padding()
                        }
                        .tag(MainTab.home)
                        .environment(\.basicsBattlePresented, $homeBasicsBattle)
                        .environment(\.questTabSelected, selectedTab == .home)

                        // 学習モードはオフラインでも問題演習ができる（画面内にオフライン表示あり）。
                        // ホームの「学習モード」ボタンと挙動をそろえ、タブからも開けるようにする。
                        NavigationView {
                            ManagerListView(
                                isPresenting: $isPresentingQuizList,
                                showsBackButton: false
                            )
                        }
                        .navigationViewStyle(.stack)
                            .toolbar(.hidden, for: .tabBar)
                            .tabItem {
                                Image(systemName: "book.fill")
                                Text("学習モード")
                            }
                            .tag(MainTab.learning)
                            .environment(\.questTabSelected, selectedTab == .learning)

                        QuizIncorrectAnswerListView(
                            isPresenting: Binding(
                                get: { selectedTab == .weakness },
                                set: { if !$0 { selectedTab = .home } }
                            ),
                            isTabRoot: true
                        )
                        .toolbar(.hidden, for: .tabBar)
                        .tabItem {
                            Label("苦手克服", systemImage: "checkmark.seal.fill")
                        }
                        .tag(MainTab.weakness)
                        .environment(\.questTabSelected, selectedTab == .weakness)

                        Group {
                            if connectivity.isConnected || R2ArtworkCatalog.isPrototype {
                                AvatarListView(isPresenting: $isPresentingAvatarList)
                                    .environment(\.isOtomoTabActive, selectedTab == .companions)
                            } else {
                                OfflineUnavailableView(featureName: "おとも一覧")
                            }
                        }
                            .toolbar(.hidden, for: .tabBar)
                            .tabItem {
                                Image(systemName: "square.grid.2x2")
                                Text("おとも一覧")
                            }
                            .tag(MainTab.companions)
                            .environment(\.questTabSelected, selectedTab == .companions)
                    NavigationStack {
                        Group {
                            if connectivity.isConnected {
                                GraphManagerView()
                            } else {
                                OfflineUnavailableView(featureName: "分析")
                            }
                        }
                        .toolbar(.hidden, for: .navigationBar)
                    }
                            .navigationBarBackButtonHidden(true)
                            .toolbar(.hidden, for: .tabBar)
                            .tabItem {
                                Image(systemName: "chart.pie")
                                Text("分析")
                            }
                            .background(QuestTabOverflowNavigationGuard().allowsHitTesting(false))
                        .tag(MainTab.analysis)
                        .environment(\.questTabSelected, selectedTab == .analysis)
                    ZStack {
                        SettingView()
                    }
                    .navigationBarBackButtonHidden(true)
                    .toolbar(.hidden, for: .tabBar)
                    .tabItem {
                        Image(systemName: "gearshape.fill")
                        Text("設定")
                    }
                    .background(QuestTabOverflowNavigationGuard().allowsHitTesting(false))
                        .tag(MainTab.settings)
                        .environment(\.basicsBattlePresented, $settingsBasicsBattle)
                        .environment(\.questTabSelected, selectedTab == .settings)
                }
                // 各タブで標準バーを隠し、6項目を常に表示する共通バーを使う。
                // タブを画面本体と分け、遷移先がセーフエリアを無視しても
                // 復習の「わからない・解説を見る」ボタンに重ならないようにする。
                if !hidesMainTabs {
                    MainTabBar(selection: $selectedTab)
                }
            }
        }
        .questScreen(selectedTab.screen)
        .onAppear {
            if scenePhase == .active { recordWeekActive() }
            GuildManager.shared.fetchMyGuild()
        }
        .onChange(of: scenePhase) { newPhase in
             switch newPhase {
             case .background:
                 storyViewModel.handleAppWentToBackground()
             case .active:
                 recordWeekActive()
                 storyViewModel.handleAppBecameActive()
             default:
                 break
             }
        }
        .onChange(of: connectivity.isConnected) { isConnected in
            if !isConnected && (selectedTab == .analysis
                || (selectedTab == .companions && !R2ArtworkCatalog.isPrototype)) {
                selectedTab = .home
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openLimeStreak)) { _ in
            selectedTab = .home
        }
    }
}

private enum MainTab: String, CaseIterable, Identifiable {
    case home, learning, weakness, companions, analysis, settings

    var id: Self { self }

    var screen: QuestScreen {
        switch self {
        case .home: return .home
        case .learning: return .learning
        case .weakness: return .weakness
        case .companions: return .companions
        case .analysis: return .analysis
        case .settings: return .settings
        }
    }

    var title: String {
        switch self {
        case .home: return "ホーム"
        case .learning: return "学習モード"
        case .weakness: return "苦手克服"
        case .companions: return "おとも一覧"
        case .analysis: return "分析"
        case .settings: return "設定"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .learning: return "book.fill"
        case .weakness: return "checkmark.seal.fill"
        case .companions: return "square.grid.2x2"
        case .analysis: return "chart.pie"
        case .settings: return "gearshape.fill"
        }
    }
}

private struct MainTabBar: View {
    @Binding var selection: MainTab

    private func tint(for tab: MainTab) -> Color {
        return selection == tab ? .accentColor : .secondary
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 21, weight: .medium))
                            .frame(height: 24)
                        Text(tab.title)
                            .font(.system(size: 10, weight: selection == tab ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(tint(for: tab))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab == .weakness ? "苦手分野克服" : tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
                    .accessibilityRemoveTraits(selection == tab ? [] : [.isSelected])
                .accessibilityIdentifier("mainTab.\(tab.rawValue)")
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .background {
            Rectangle().fill(.regularMaterial).ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) { Divider() }
    }
}

#if DEBUG
/// 実際のホーム・NavigationView・共通タブバーで座標を確認する隔離画面。
/// 案内の表示記録や学習記録を変更せず、UIテストから繰り返し開ける。
struct HomeVideoNoticeQAView: View {
    @State private var noticeIsPresented = true
    @State private var menuIsPresented = false
    @State private var videosArePresented = false
    @State private var selectedTab = MainTab.home

    private func openVideos() {
        noticeIsPresented = false
        videosArePresented = true
    }

    var body: some View {
        ZStack {
            Image("背景").resizable()
            VStack(spacing: 0) {
                TabView(selection: $selectedTab) {
                    HStack {
                        NavigationView {
                            HomeH1View(
                                status: HomeH1Status(userName: "アイティ", level: 10, coins: 300,
                                                     otomoName: "ライム", hp: 100, attack: 20),
                                avatarName: "", suggestion: .studyTip(.theme), canShowNextSuggestion: true,
                                isSubscribed: true,
                                otomoLineContext: HomeOtomoLineContext(date: Date(timeIntervalSince1970: 1_700_000_000),
                                                                     otomoName: "ライム", loginStreak: 5),
                                menuState: HomeMenuState(missionClaimableCount: 23),
                                isPresentingMenu: $menuIsPresented,
                                registerName: {}, showUpdates: {}, startSuggestion: {}, showNextSuggestion: {},
                                openDungeon: {}, openLearningMode: {}, openLearningVideos: openVideos,
                                openMenuDestination: { _ in }, isBackgroundMotionEnabled: false
                            )
                        }
                        .navigationBarBackButtonHidden(true)
                        .navigationViewStyle(StackNavigationViewStyle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .fontWeight(.bold)
                        .edgesIgnoringSafeArea(.all)
                        .videoFeatureNotice(isPresented: noticeIsPresented, onShown: {},
                                            onOpen: openVideos, onLater: { noticeIsPresented = false })
                        .fullScreenCover(isPresented: $videosArePresented) {
                            LearningVideoLibraryView(accountID: "video-notice-preview", entrySource: "home")
                        }
                    }
                    .toolbar(.hidden, for: .tabBar)
                    .tabItem { Label("ホーム", systemImage: "house") }
                    .tag(MainTab.home)
                    ForEach(MainTab.allCases.filter { $0 != .home }) { tab in
                        Color.clear.toolbar(.hidden, for: .tabBar)
                            .tabItem { Label(tab.title, systemImage: tab.symbol) }.tag(tab)
                    }
                }
                MainTabBar(selection: $selectedTab)
            }
        }
        .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-VideoNoticeQADark") ? .dark : .light)
        .dynamicTypeSize(ProcessInfo.processInfo.arguments.contains("-VideoNoticeQALargeText") ? .accessibility5 : .large)
    }
}
#endif

func generateHapticFeedback() {
    let generator = UIImpactFeedbackGenerator(style: .medium)
    generator.impactOccurred()
}

struct TopView_Previews: PreviewProvider {
    static var previews: some View {
        TopView()
            .environmentObject(AppState())
            .environmentObject(ConnectivityMonitor.shared)
    }
}

/// 独自の6タブを表示するため、UIKitが追加する「More」の戻るバーだけを隠す。
/// 各タブ自身のナビゲーションと選択状態は保持する。
private struct QuestTabOverflowNavigationGuard: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.hideOverflowNavigationBar()
        DispatchQueue.main.async { [weak controller] in controller?.hideOverflowNavigationBar() }
    }

    final class Controller: UIViewController {
        override func loadView() {
            let background = UIView()
            background.backgroundColor = .clear
            background.isUserInteractionEnabled = false
            view = background
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            hideOverflowNavigationBar()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            hideOverflowNavigationBar()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            hideOverflowNavigationBar()
        }

        func hideOverflowNavigationBar() {
            guard let tabs = tabBarController else { return }
            let overflow = tabs.moreNavigationController
            if !overflow.isNavigationBarHidden {
                overflow.setNavigationBarHidden(true, animated: false)
            }
        }
    }
}
