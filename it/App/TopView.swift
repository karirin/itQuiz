//  TopView.swift
//  it
//
//  Created by hashimo ryoya on 2023/09/22.
//

import SwiftUI
import AppVersionMonitorSwiftUI

struct ViewPositionKey5: PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

struct TopView: View {
    static let samplePaymentDates: [Date] = [Date()]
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
    @State private var selectedTab: MainTab = .home
    @ObservedObject private var learningTour = InitialLearningTour.shared

    var body: some View {
        ZStack{
                Image("背景")
                                .resizable()
            VStack {
                TabView(selection: $selectedTab) {
                    HStack{
                            ContentView()
                                .environment(\.isOtomoTabActive, selectedTab == .home)
                                .background(Color("sky"))
                        }
                    
                        .tabItem {
                            Image(systemName: "house")
                                .padding()
                            Text("ホーム")
                                .padding()
                        }
                        .tag(MainTab.home)

                        // 学習モードはオフラインでも問題演習ができる（画面内にオフライン表示あり）。
                        // ホームの「学習モード」ボタンと挙動をそろえ、タブからも開けるようにする。
                        NavigationView {
                            ManagerListView(
                                isPresenting: $isPresentingQuizList,
                                showsBackButton: false
                            )
                        }
                        .navigationViewStyle(.stack)
                            .tabItem {
                                Image(systemName: "book.fill")
                                Text("学習モード")
                            }
                            .tag(MainTab.learning)

                        QuizIncorrectAnswerListView(
                            isPresenting: Binding(
                                get: { selectedTab == .weakness },
                                set: { if !$0 { selectedTab = .home } }
                            ),
                            isTabRoot: true
                        )
                        .tabItem {
                            Label("苦手克服", systemImage: "checkmark.seal.fill")
                        }
                        .tag(MainTab.weakness)

                        Group {
                            if connectivity.isConnected {
                                AvatarListView(isPresenting: $isPresentingAvatarList)
                                    .environment(\.isOtomoTabActive, selectedTab == .companions)
                            } else {
                                OfflineUnavailableView(featureName: "おとも一覧")
                            }
                        }
                            .tabItem {
                                Image(systemName: "square.grid.2x2")
                                Text("おとも一覧")
                            }
                            .tag(MainTab.companions)
                    Group {
                        if connectivity.isConnected {
                            GraphManagerView()
                        } else {
                            OfflineUnavailableView(featureName: "分析")
                        }
                    }
                            .tabItem {
                                Image(systemName: "chart.pie")
                                Text("分析")
                            }
                            .tag(MainTab.analysis)
                    ZStack {
                        SettingView()
                    }
                    .tabItem {
                        Image(systemName: "gearshape.fill")
                        Text("設定")
                    }
                    .tag(MainTab.settings)
                }
                // 6項目を常に表示するため、標準バーを隠して共通のバーを使う。
                .toolbar(.hidden, for: .tabBar)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !learningTour.isActive {
                MainTabBar(selection: $selectedTab)
            }
        }
        .onAppear {
            GuildManager.shared.fetchMyGuild()
        }
        .onChange(of: scenePhase) { newPhase in
             switch newPhase {
             case .background:
                 storyViewModel.handleAppWentToBackground()
             case .active:
                 storyViewModel.handleAppBecameActive()
             default:
                 break
             }
        }
        .onChange(of: connectivity.isConnected) { isConnected in
            if !isConnected && (selectedTab == .companions || selectedTab == .analysis) {
                selectedTab = .home
            }
        }
    }
}

private enum MainTab: String, CaseIterable, Identifiable {
    case home, learning, weakness, companions, analysis, settings

    var id: Self { self }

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
                    .foregroundStyle(selection == tab ? Color.accentColor : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab == .weakness ? "苦手分野克服" : tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
                .accessibilityIdentifier("mainTab.\(tab.rawValue)")
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .background(.regularMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }
}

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
