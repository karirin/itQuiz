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
    let openLearningVideos: () -> Void
    let openMenuDestination: (HomeMenuDestination) -> Void
    var isBackgroundMotionEnabled = true
    var monthlyBenefitsAccountID: String? = nil
    var lessonAttack: Int? = nil
    var onCourseChange: (Bool) -> Void = { _ in }
    var guidesOpeningLesson = false
    var onOpeningEnd: (Bool) -> Void = { _ in }
#if DEBUG || BASICS_COURSE
    @StateObject private var session = BasicsHomeSession()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.basicsBattlePresented) private var tabHidden
#endif

    @Environment(\.isOtomoTabActive) private var isTabActive
    @State private var pendingMenuDestination: HomeMenuDestination?
    /// オトモの足元のy座標（グローバル座標）。背景の広場をここに合わせる。
    @State private var stageFeetY: CGFloat?

    private static let maxStageSize: CGFloat = 260

    var body: some View {
        Group {
#if DEBUG || BASICS_COURSE
            if lessonEnabled {
                lessonHome
            } else {
                suggestionHome
            }
#else
            suggestionHome
#endif
        }
        // シートを閉じきってから画面遷移する。
        .sheet(isPresented: $isPresentingMenu, onDismiss: {
            guard let destination = pendingMenuDestination else { return }
            pendingMenuDestination = nil
#if DEBUG || BASICS_COURSE
            if case .basics = destination, lessonEnabled, session.lesson != nil {
                session.send(.areas)
                return
            }
#endif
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

    private func header<Trailing: View>(@ViewBuilder trailing: () -> Trailing) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HomeH1Header(status: status, registerName: registerName, showUpdates: showUpdates)
            HStack(spacing: 6) {
                HomeH1OtomoStatusRow(status: status)
                trailing()
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var actions: some View {
        HomeActionRow(
            missionBadgeCount: menuState.missionClaimableCount,
            menuBadgeCount: menuState.totalBadgeCount,
            openDungeon: openDungeon,
            openLearningMode: openLearningMode,
            openLearningVideos: openLearningVideos,
            // ホームのボタンもメニューと同じ入口を使う。
            openRankedLeague: { openMenuDestination(.rankedLeague) },
            openGacha: { openMenuDestination(.gacha) },
            openMission: { openMenuDestination(.mission) },
            openMenu: {
                generateHapticFeedback()
                isPresentingMenu = true
            }
        )
    }

    private func companion(_ size: CGFloat) -> some View {
        Group {
            if isSubscribed, let accountID = monthlyBenefitsAccountID, !accountID.isEmpty {
                MonthlyCompanionHomeStage(accountID: accountID, avatarName: avatarName, size: size)
                    .id(accountID)
            } else {
                HomeStageView(avatarName: avatarName, size: size)
            }
        }
        .environment(\.isOtomoTabActive, isTabActive && isBackgroundMotionEnabled && !isPresentingMenu)
    }

    private var suggestionHome: some View {
        VStack(spacing: 0) {
            header { EmptyView() }

            // 縦が短い端末では、ボタンや文字ではなくオトモの絵を小さくして1画面に収める。
            GeometryReader { proxy in
                let size = max(0, min(proxy.size.height / 1.06, proxy.size.width * 0.7, Self.maxStageSize))
                companion(size)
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

                actions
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
    }

#if DEBUG || BASICS_COURSE
    private var lessonEnabled: Bool {
        lessonAttack != nil && (guidesOpeningLesson || session.expanded || (suggestion != .initialPractice && !InitialLearningTour.shared.isActive))
    }

    private func staminaBadge(_ lesson: HomeLesson) -> some View {
        let yellow = Color(red: 1, green: 0.71, blue: 0.1)
        return HStack(spacing: 4) {
            Image(systemName: "bolt.fill").foregroundStyle(yellow)
            if let count = lesson.staminaCount, let capacity = lesson.staminaCapacity {
                HStack(spacing: 2) {
                    ForEach(0..<capacity, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(red: 0.90, green: 0.92, blue: 0.94))
                            .overlay {
                                RoundedRectangle(cornerRadius: 2).fill(yellow)
                                    .scaleEffect(x: index < count ? 1 : 0, y: 1, anchor: .leading)
                            }
                    }
                }
                .frame(minWidth: 34, idealWidth: 68, maxWidth: 68, minHeight: 10, maxHeight: 10)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.52), value: count)
                Text("\(count)/\(capacity)").monospacedDigit().fixedSize()
            } else {
                Text(lesson.stamina)
            }
        }
        .font(.system(size: 13, weight: .heavy))
        .lineLimit(1)
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(.white, in: Capsule())
    }

    private var lessonHome: some View {
        ZStack {
            BasicsCourseView(userID: monthlyBenefitsAccountID, otomoName: avatarName,
                             otomoAttack: lessonAttack ?? 0, otomoHP: status.hp, home: session, homeExpanded: session.expanded,
                             homeLoading: !session.expanded && session.lesson == nil)
                .id(monthlyBenefitsAccountID)
                .accessibilityHidden(!session.expanded && session.lesson != nil)
            if !session.expanded || session.returning, let lesson = session.lesson {
                VStack(spacing: 0) {
                    header {
                        Spacer(minLength: 0)
                        Button { session.send(.stamina) } label: {
                            staminaBadge(lesson)
                                .frame(height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(HomeH1Palette.videoNoticeInk)
                        .shadow(color: HomeH1Palette.shadow, radius: 2, y: 2)
                        .accessibilityLabel("スタミナ " + lesson.stamina)
                        .padding(.vertical, -8)
                    }
                    HomeLessonStage(lesson: lesson, session: session, guided: guidesOpeningLesson, companion: companion)
                    actions
                        .padding(.horizontal, 12)
                        .padding(.bottom, 14)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity)
                .allowsHitTesting(!session.expanded && !guidesOpeningLesson)
                .accessibilityHidden(session.expanded || guidesOpeningLesson)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
#if DEBUG
        .overlay(alignment: .topTrailing) {
            if !session.expanded && session.lesson != nil { CourseSceneryMenu() }
        }
#endif
        // Keep the dimmer mounted when the home button and its anchor disappear.
        .overlay {
            if guidesOpeningLesson && session.lesson != nil {
                Color.black.opacity(session.tutorialRevealed ? 0 : 0.66)
                    .ignoresSafeArea()
                    .allowsHitTesting(!session.tutorialRevealed)
                    .animation(session.tutorialRevealed && !reduceMotion ? .easeInOut(duration: 0.34) : nil,
                               value: session.tutorialRevealed)
            }
        }
        .overlayPreferenceValue(OpeningLessonAnchor.self) { anchor in
            if guidesOpeningLesson && !session.expanded, let anchor {
                GeometryReader { proxy in
                    let rect = proxy[anchor]
                    OpeningLessonSpeech()
                        .foregroundStyle(HomeH1Palette.ink)
                        .frame(width: min(330, proxy.size.width - 32), height: 145, alignment: .bottom)
                        .position(x: rect.midX, y: rect.minY - 133)
                    Button { session.send(.tutorial) } label: {
                        Label("レッスン1を受ける", systemImage: "play.fill")
                            .font(.system(size: 17, weight: .heavy))
                            .frame(width: rect.width, height: rect.height)
                    }
                    .buttonStyle(HomeH1PressableStyle(fill: HomeH1Palette.primaryButton))
                    .overlay { OpeningLessonFocus() }
                    .accessibilityIdentifier("onboarding.lesson1")
                    .position(x: rect.midX, y: rect.midY)
                    Button("あとで学ぶ") { onOpeningEnd(false) }
                        .foregroundStyle(.white).font(.headline)
                        .frame(minHeight: 44)
                        .position(x: rect.midX, y: rect.maxY + 38)
                }
            }
        }
        .onChange(of: session.tutorialFinished) { if $0 { onOpeningEnd(true) } }
        .onChange(of: guidesOpeningLesson) { tabHidden.wrappedValue = $0 || session.expanded }
        // WebKitが背景を描画するまで背面の季節背景を隠す。
        .background(SlimeLoadingTheme.background.ignoresSafeArea())
        .onChange(of: session.expanded && !session.returning) { hidden in
            if session.returning {
                withAnimation(.easeOut(duration: 0.24)) { tabHidden.wrappedValue = false }
            } else {
                tabHidden.wrappedValue = hidden
            }
        }
        .onChange(of: session.expanded, perform: onCourseChange)
        .onChange(of: monthlyBenefitsAccountID) { _ in session.reset() }
        .onAppear { tabHidden.wrappedValue = guidesOpeningLesson || (session.expanded && !session.returning) }
        .onDisappear { tabHidden.wrappedValue = false }
    }
#endif

}

#if DEBUG || BASICS_COURSE
/// ボタンの位置とタップ範囲は固定し、矢印と外枠だけを動かす。
private struct OpeningLessonFocus: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulse = false

    var body: some View {
        let active = !reduceMotion && scenePhase == .active
        let lifted = active && pulse
        RoundedRectangle(cornerRadius: 18)
            .stroke(.yellow, lineWidth: 4)
            .shadow(color: .yellow.opacity(lifted ? 0.85 : 0), radius: lifted ? 10 : 0)
            .overlay {
                RoundedRectangle(cornerRadius: lifted ? 27 : 18)
                    .stroke(.yellow.opacity(lifted ? 0 : 0.8), lineWidth: 2)
                    .padding(lifted ? -10 : 0)
            }
            .overlay(alignment: .top) {
                Image(systemName: "arrow.down")
                    .font(.title.bold()).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                    .offset(y: lifted ? -46 : -38)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .animation(active ? .easeInOut(duration: 0.75).repeatForever(autoreverses: true) : nil, value: pulse)
            .task(id: active) {
                pulse = false
                guard active else { return }
                // 「ここをタップして」の読み上げに合わせる。
                do { try await Task.sleep(nanoseconds: 520_000_000) } catch { return }
                pulse = true
            }
    }
}
#endif

// MARK: - Preview

private struct HomeH1PreviewHost: View {
    var userName = "ユーザー名"
    var suggestions: [HomeOtomoSuggestion] = [
        .learning(.savedITReview(DailyReviewProgress(incorrectCount: 12, questionCount: 5, answeredCount: 0))),
        .studyTip(.theme)
    ]
    @State private var index = 0
    @State private var isPresentingMenu = false

    var body: some View {
        TabView {
            HomeH1View(
                status: HomeH1Status(userName: userName, level: 12,
                                     coins: 300, otomoName: "ネッキー", hp: 120, attack: 40, otomoLevel: 5),
                avatarName: "",
                suggestion: suggestions[index % suggestions.count],
                canShowNextSuggestion: suggestions.count > 1,
                isSubscribed: true,
                otomoLineContext: HomeOtomoLineContext(date: Date(), otomoName: "ネッキー", loginStreak: 5),
                menuState: HomeMenuState(missionClaimableCount: 2,
                                         guildName: "ITクエスト団", guildProgress: 0.6, guildProgressLabel: "達成60%"),
                isPresentingMenu: $isPresentingMenu,
                registerName: {}, showUpdates: {}, startSuggestion: {},
                showNextSuggestion: { index += 1 },
                openDungeon: {}, openLearningMode: {}, openLearningVideos: {}, openMenuDestination: { _ in }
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

