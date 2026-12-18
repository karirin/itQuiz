//
//  ManagerListView.swift
//  it
//
//  Created by Apple on 2024/03/09.
//  Redesigned with modern UI/UX
//

import SwiftUI

struct ManagerListView: View {
    @ObservedObject private var learningTour = InitialLearningTour.shared
    @ObservedObject private var appState = AppState.shared
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var audioManager = AudioManager.shared
    @Environment(\.presentationMode) private var presentationMode
    @EnvironmentObject private var connectivity: ConnectivityMonitor
    let showsBackButton: Bool

    @State private var selection: LearningQualification = .itPassport
    @AppStorage(LearningQualification.selectionPreferenceKey) private var savedQualification = LearningQualification.itPassport.rawValue
    @State private var isPresentingReview = false
    @State private var tutorialNum: Int?
    @State private var itPassportTabFrame: CGRect = .zero
    @State private var showAlert = false

    // Reward
    @StateObject var reward = Reward()

    // Guerrilla
    @StateObject private var guerrillaManager = GuerrillaManager()
    @State private var isPresentingGuerrilla = false
    @State private var showGuerrillaButton: Bool = false
    private let guerrillaClickedKey = "guerrillaButtonClickedExpiresAt"
    
    @State private var rewardAnimating = false

    init(isPresenting _: Binding<Bool>, showsBackButton: Bool = true) {
        self.showsBackButton = showsBackButton
    }

    var body: some View {
        ZStack {
            LearningModeGlassBackground()

            VStack(spacing: 0) {
                navigationBar
                if !connectivity.isConnected {
                    OfflineStatusBanner()
                }
                LearningModeQualificationTabs(selection: selection, onSelect: selectQualification)
                    .onITPassportFrameChange { itPassportTabFrame = $0 }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                if !learningTour.isActive, tutorialNum != 2, tutorialNum != 3,
                   let owner = authManager.currentUserId, !owner.isEmpty {
                    StudyPlanEntry(course: selection, owner: owner)
                        .id(owner + ":" + selection.rawValue)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                }
                qualificationPages
            }

            if connectivity.isConnected && !isRecordingAppPreview {
                floatingRewardButton
            }

            if connectivity.isConnected && showGuerrillaButton {
                guerrillaBossButton
            }

            if tutorialNum == 2 && !learningTour.isActive && !itPassportTabFrame.isEmpty {
                tutorialOverlay
            }

            guerrillaNavigationLink
        }
        // 一覧とフローティングボタンの下に広告領域を確保し、操作部分と重ねない。
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if connectivity.isConnected && appState.shouldShowAds {
                BannerAdView()
            }
        }
        .interactiveSwipeBackEnabled(showsBackButton, edgeOnly: true)
        .questScreen(.learning)
        .onAppear(perform: setupView)
        .onAppear(perform: restoreQualification)
        .onChange(of: savedQualification) { _ in restoreQualification() }
        .onChange(of: tutorialNum) { _ in restoreQualification() }
        .onChange(of: learningTour.step) { _ in restoreQualification() }
        .onChange(of: connectivity.isConnected) { _ in setupView() }
        .onChange(of: guerrillaManager.status) { _ in
            updateGuerrillaButtonVisibility()
        }
        .fullScreenCover(isPresented: $isPresentingReview) {
            QuizIncorrectAnswerListView(isPresenting: $isPresentingReview)
        }

        .alert(isPresented: $showAlert) {
            Alert(
                title: Text("報酬獲得！"),
                message: Text("1時間だけ獲得した経験値とコインが2倍になります"),
                dismissButton: .default(Text("OK")) {
                    showAlert = false
                    reward.rewardEarned = false
                }
            )
        }
        // 資格ページの切り替えで標準バーの表示設定が変わらないよう、親画面で管理する。
        .toolbar(.hidden, for: .navigationBar)
        .learningTourOverlay(step: .qualification, target: .qualification)
    }
    
    private var navigationBar: some View {
        HStack {
            if showsBackButton {
                Button(action: {
                    generateHapticFeedback()
                    audioManager.playCancelSound()
                    presentationMode.wrappedValue.dismiss()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                        Text("戻る")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(Color(hex: "11998e"))
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                    Text("戻る")
                }
                .opacity(0)
            }
            
            Spacer()
            
            Text(selection.title)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.primary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("learning.qualification.title")
            
            Spacer()
            
            // バランス用
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                Text("戻る")
            }
            .opacity(0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }
    
    private var qualificationPages: some View {
        TabView(selection: Binding(
            get: { selection },
            set: { qualification in
                if qualification != selection { selectQualification(qualification) }
            }
        )) {
            ForEach(pageQualifications, id: \.self) { qualification in
                qualificationContent(for: qualification)
                    .tag(qualification)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private var pageQualifications: [LearningQualification] {
        if learningTour.isActive || tutorialNum == 2 || tutorialNum == 3 {
            return [selection]
        }
        return LearningQualification.allCases
    }

    @ViewBuilder
    private func qualificationContent(for qualification: LearningQualification) -> some View {
        switch qualification {
        case .itPassport:
            ITManagerListView(
                isPresenting: .constant(false),
                onOpenWeakness: openWeakness,
                tutorialStep: $tutorialNum
            )
        case .basicInfo:
            InfoManagerListView(isPresenting: .constant(false), onOpenWeakness: openWeakness)
        case .appliedInfo:
            AppliedManagerListView(isPresenting: .constant(false), onOpenWeakness: openWeakness)
        case .strategy:
            ITStoratagyManagerListView(isPresenting: .constant(false), onOpenWeakness: openWeakness)
        case .embedded:
            ESManagerListView(isPresenting: .constant(false), onOpenWeakness: openWeakness)
        case .securityManagement:
            AdditionalExamManagerView(exam: .securityManagement, onOpenWeakness: openWeakness)
        case .securitySpecialist:
            AdditionalExamManagerView(exam: .securitySpecialist, onOpenWeakness: openWeakness)
        case .networkSpecialist:
            AdditionalExamManagerView(exam: .networkSpecialist, onOpenWeakness: openWeakness)
        case .databaseSpecialist:
            AdditionalExamManagerView(exam: .databaseSpecialist, onOpenWeakness: openWeakness)
        }
    }

    private func selectQualification(_ qualification: LearningQualification) {
        generateHapticFeedback()
        audioManager.playSound()
        selection = qualification
        if !learningTour.isActive && tutorialNum != 2 && tutorialNum != 3 {
            savedQualification = qualification.rawValue
        }
        if qualification == .itPassport {
            learningTour.advance(from: .qualification)
        }
    }

    private func resetQualificationForTour() {
        if learningTour.isActive || tutorialNum == 2 || tutorialNum == 3 { selection = .itPassport }
    }

    private func restoreQualification() {
        if learningTour.isActive || tutorialNum == 2 || tutorialNum == 3 {
            resetQualificationForTour()
        } else {
            selection = LearningQualification(rawValue: savedQualification) ?? .itPassport
        }
    }

    private func openWeakness() {
        generateHapticFeedback()
        audioManager.playSound()
        isPresentingReview = true
    }

    // MARK: - Floating Reward Button
    private var isRecordingAppPreview: Bool {
#if DEBUG
        DebugQuestionNavigation.isHiddenForRecording
#else
        false
#endif
    }

    private var floatingRewardButton: some View {
        VStack {
            Spacer()
            HStack {
                rewardButton
                    .padding(.leading, 20)
                    .padding(.bottom, 30)
                Spacer()
            }
        }
    }
    
    private var rewardButton: some View {
        Button(action: {
            generateHapticFeedback()
            reward.ExAndMoReward()
        }) {
            ZStack {
                // Outer glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "ffd700").opacity(0.4),
                                Color(hex: "ffd700").opacity(0)
                            ],
                            center: .center,
                            startRadius: 30,
                            endRadius: 60
                        )
                    )
                    .frame(width: 120, height: 120)
                    .scaleEffect(rewardAnimating ? 1.2 : 1.0)
                    .animation(
                        rewardAnimating ? .easeInOut(duration: 1.5).repeatForever(autoreverses: true) : nil,
                        value: rewardAnimating
                    )
                    .opacity(reward.rewardLoaded ? 1 : 0)
                
                // Main button
                ZStack {
                    Circle()
                        .fill(
                            reward.rewardLoaded ?
                            LinearGradient(
                                colors: [Color(hex: "ffd700"), Color(hex: "ff8c00")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ) :
                            LinearGradient(
                                colors: [Color.gray.opacity(0.5), Color.gray.opacity(0.3)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 90, height: 90)
                        .shadow(color: reward.rewardLoaded ? Color(hex: "ffd700").opacity(0.5) : .clear, radius: 10)
                    
                    VStack(spacing: 2) {
                        Text("動画視聴で")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.9))
                        
                        Text("経験値とコインが")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.9))
                        Text("2倍に")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white.opacity(0.9))
                    }
                }
            }
        }
        .frame(height: 90)
        .buttonStyle(PlainButtonStyle())
        .disabled(!reward.rewardLoaded)
        .onChange(of: reward.rewardEarned) { earned in
            showAlert = earned
        }
        .onAppear {
            rewardAnimating = reward.rewardLoaded
        }
        .onChange(of: reward.rewardLoaded) { loaded in
            rewardAnimating = loaded
        }
        .onDisappear {
            rewardAnimating = false
        }
    }
    
    // MARK: - Guerrilla Boss Button
    private var guerrillaBossButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button(action: {
                    generateHapticFeedback()
                    audioManager.playSound()
                    UserDefaults.standard.set(guerrillaManager.expiresAt, forKey: guerrillaClickedKey)
                    isPresentingGuerrilla = true
                }) {
                    Image("ゲリラボスボタン")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: .orange.opacity(0.6), radius: 10, y: 4)
                }
                .padding(.trailing, 20)
                .padding(.bottom, 30)
            }
        }
    }

    // MARK: - Tutorial Overlay
    private var tutorialOverlay: some View {
        TutorialSpotlight(
            spotlight: itPassportTabFrame,
            cornerRadius: 20,
            step: 2,
            icon: "hand.tap.fill",
            title: "「ITパスポート」をタップ",
            message: "学習したい資格を選択しましょう",
            accent: [Color(hex: "11998e"), Color(hex: "38ef7d")],
            placement: .below,
            onSkip: {
                generateHapticFeedback()
                tutorialNum = 0
                authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 0) { _ in }
            }
        )
        .onTapGesture {
            selectQualification(.itPassport)
            tutorialNum = 3
            authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 3) { _ in }
        }
    }
    
    private var guerrillaNavigationLink: some View {
        NavigationLink(
            destination: GuerrillaLobbyView(
                authManager: authManager,
                audioManager: audioManager,
                isPresenting: $isPresentingGuerrilla
            )
            .toolbar(.visible, for: .navigationBar),
            isActive: $isPresentingGuerrilla
        ) { EmptyView() }
        .hidden()
        .frame(width: 0, height: 0)
    }

    // MARK: - Guerrilla Button Visibility
    private func updateGuerrillaButtonVisibility() {
        guard guerrillaManager.status == "active" else {
            showGuerrillaButton = false
            UserDefaults.standard.removeObject(forKey: guerrillaClickedKey)
            return
        }

        let clickedExpiresAt = UserDefaults.standard.double(forKey: guerrillaClickedKey)
        if clickedExpiresAt > 0 && clickedExpiresAt == guerrillaManager.expiresAt {
            showGuerrillaButton = true
            return
        }

        // 30% random chance
        showGuerrillaButton = Int.random(in: 1...10) <= 3
    }

    private func setupView() {
        guard connectivity.isConnected else {
            showGuerrillaButton = false
            return
        }
        reward.LoadReward()
        guerrillaManager.observeActiveGuerrilla()

        authManager.fetchUserInfo { _, _, _, _, _, tutorial in
            if let tutorial = tutorial {
                tutorialNum = tutorial
            }
        }
    }
}

final class LearningModeAccuracyStore: ObservableObject {
    @Published private var data: [String: QuizData] = [:]
    @Published private var loadedUserID: String?
    @Published private var isLoading = true
    @Published private var loadFailed = false

    func count(for level: QuizLevel, userID: String?) -> LearningCount {
        guard loadedUserID == userID, let record = data[level.description] else {
            return LearningCount()
        }
        return LearningCount(answers: record.answer, correct: record.correct)
    }

    func status(userID: String?, isConnected: Bool) -> String? {
        guard loadedUserID != nil, loadedUserID == userID else {
            if !isConnected { return "オフライン" }
            if userID == nil { return "記録を準備中" }
            if loadFailed { return "取得できませんでした" }
            return isLoading ? "読み込み中" : nil
        }
        return nil
    }

    func showsPreviousAccuracy(userID: String?, isConnected: Bool) -> Bool {
        loadedUserID != nil && loadedUserID == userID && (!isConnected || loadFailed)
    }

    @MainActor
    func refresh(userID: String?, isConnected: Bool, isShowingQuiz: Bool) async {
        if loadedUserID != userID {
            data = [:]
            loadedUserID = nil
            loadFailed = false
        }
        guard !isShowingQuiz, isConnected, let userID, !userID.isEmpty else {
            isLoading = false
            return
        }
        isLoading = true
        loadFailed = false
        defer { if !Task.isCancelled { isLoading = false } }
        do {
            let records = try await RateManager.shared.fetchAccuracyData(userId: userID)
            guard !Task.isCancelled else { return }
            data = records
            loadedUserID = userID
        } catch {
            guard !Task.isCancelled else { return }
            loadFailed = true
        }
    }
}

struct LearningModeGlassBackground: View {
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
            LinearGradient(
                colors: [Color(hex: "b9e9e1").opacity(0.4), Color(hex: "d4d9fa").opacity(0.3), Color(hex: "f5d8e7").opacity(0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            GeometryReader { geometry in
                Circle()
                    .fill(Color(hex: "38c9ae").opacity(0.2))
                    .frame(width: 300, height: 300)
                    .blur(radius: 40)
                    .offset(x: -100, y: -50)
                Circle()
                    .fill(Color(hex: "667eea").opacity(0.22))
                    .frame(width: 250, height: 250)
                    .blur(radius: 40)
                    .offset(x: geometry.size.width - 100, y: geometry.size.height - 200)
            }
        }
        .ignoresSafeArea()
    }
}

/// Shared card material used by the learning list and analysis dashboard.
private struct LearningModeGlassSurface: ViewModifier {
    let gradient: LinearGradient
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(reduceTransparency
                          ? AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground))
                          : AnyShapeStyle(Material.ultraThin))
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(gradient.opacity(colorScheme == .dark ? 0.1 : 0.12))
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(colorScheme == .dark ? 0.4 : 0.9), .white.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.07), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func learningModeGlassSurface(gradient: LinearGradient, cornerRadius: CGFloat = 22) -> some View {
        modifier(LearningModeGlassSurface(gradient: gradient, cornerRadius: cornerRadius))
    }
}

struct LearningModeGlassCard: View {
    let title: String
    let subtitle: String
    let count: LearningCount
    var status: String? = nil
    var showsPreviousAccuracy = false
    var icon: String? = nil
    var badge: String? = nil
    var isCompact = false
    let gradient: LinearGradient

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var accuracyText: String {
        if let status { return status }
        guard let rate = count.rate else { return "未回答" }
        return String(format: "%.0f%%", rate * 100)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 8 : 16) {
            HStack(spacing: isCompact ? 10 : 12) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: isCompact ? 17 : 20, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: isCompact ? 34 : 44, height: isCompact ? 34 : 44)
                        .background(gradient.opacity(0.14), in: Circle())
                }
                VStack(alignment: .leading, spacing: isCompact ? 3 : 5) {
                    Text(title)
                        .font(.system(size: isCompact ? 17 : 18, weight: .bold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.system(size: isCompact ? 11 : 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if isCompact {
                    HStack(spacing: 6) {
                        cardBadge
                        cardChevron
                    }
                } else {
                    VStack(alignment: .trailing, spacing: 6) {
                        cardBadge
                        cardChevron
                    }
                }
            }

            if isCompact {
                HStack(spacing: 8) {
                    accuracyLabel.fixedSize()
                    accuracyGauge
                    accuracyValue.fixedSize()
                }
            } else {
                VStack(spacing: 7) {
                    HStack(alignment: .firstTextBaseline) {
                        accuracyLabel
                        Spacer(minLength: 8)
                        accuracyValue
                    }
                    accuracyGauge
                }
            }
        }
        .padding(.horizontal, isCompact ? 16 : 20)
        .padding(.vertical, isCompact ? 12 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .learningModeGlassSurface(gradient: gradient)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)、\(subtitle)" + (badge.map { "、\($0)" } ?? ""))
        .accessibilityValue("\(showsPreviousAccuracy ? "前回の正答率" : "正答率")、\(accuracyText)" + (status == nil && count.answers > 0 ? "、\(count.answers)問回答、\(count.correct)問正解" : ""))
    }

    @ViewBuilder
    private var cardBadge: some View {
        if let badge {
            Text(badge)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(gradient.opacity(0.14), in: Capsule())
        }
    }

    private var cardChevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.secondary)
            .frame(width: isCompact ? 26 : 30, height: isCompact ? 26 : 30)
            .background(.white.opacity(colorScheme == .dark ? 0.08 : 0.5), in: Circle())
    }

    private var accuracyLabel: some View {
        Text(showsPreviousAccuracy ? "正答率（前回）" : "正答率")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    private var accuracyValue: some View {
        Text(accuracyText)
            .font(.system(size: isCompact ? 13 : 14, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.primary)
    }

    private var accuracyGauge: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.08))
                Capsule()
                    .fill(gradient)
                    .frame(width: geometry.size.width * CGFloat(status == nil ? count.rate ?? 0 : 0))
            }
            .clipShape(Capsule())
        }
        .frame(height: isCompact ? 5 : 7)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: count.rate)
    }
}

// MARK: - Preview
#Preview {
    NavigationView {
        ManagerListView(isPresenting: .constant(false))
    }
    .environmentObject(ConnectivityMonitor.shared)
}

#Preview("学習モード・正答率ゲージ") {
    ScrollView {
        VStack(spacing: 16) {
            LearningModeGlassCard(title: "ITパスポート", subtitle: "IT基礎知識の入門資格", count: LearningCount(answers: 100, correct: 72), gradient: QuizColors.itPassport)
            LearningModeGlassCard(title: "基本情報技術者", subtitle: "ITエンジニアの登竜門", count: LearningCount(answers: 10, correct: 0), gradient: QuizColors.basicInfo)
            LearningModeGlassCard(title: "応用情報技術者", subtitle: "高度IT人材への第一歩", count: LearningCount(), gradient: QuizColors.appliedInfo)
        }
        .padding(20)
    }
    .background(QuizColors.background)
}
