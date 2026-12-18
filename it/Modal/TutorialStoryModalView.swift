import SwiftUI

/// Keep the original local key so people who saw the previous guide are not prompted again.
enum DungeonIntroductionHistory {
    static let storageKey = "hasLaunchedStoryOnappear"

    static func beginVisit(defaults: UserDefaults = .standard) -> Bool {
        let isFirstVisit = !defaults.bool(forKey: storageKey)
        defaults.set(true, forKey: storageKey)
        return isFirstVisit
    }
}

struct TutorialStoryModalView: View {
    @Binding var isPresented: Bool
    @Binding var isTutorialStart: Bool
    var avatarName = "ネッキー"
    private let paper = Color(hex: "F7F5ED")
    private let ink = Color(hex: "253A32")
    private let green = Color(hex: "23785F")

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                VStack(spacing: 12) {
                    VStack(spacing: 0) {
                        step("01", title: "次の階をタップ", message: "矢印のある階から挑戦", asset: "モンスター2")
                        divider
                        step("02", title: "正解して敵を倒す",
                             message: "正解で攻撃 不正解でダメージ\n敵のHPが0でクリア\n自分のHPが0で敗北", asset: nil)
                        divider
                        step("03", title: "宝箱を開ける", message: "コインやアイテムを受け取る", asset: "宝箱1")
                    }
                    .padding(.horizontal, 16)
                    .background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 22))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(ink.opacity(0.07), lineWidth: 1))
                    .shadow(color: ink.opacity(0.04), radius: 14, y: 5)
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill").foregroundStyle(Color(hex: "B0852F"))
                        Text("戦闘1回につきスタミナを10使います")
                    }
                    .font(.caption).foregroundStyle(ink.opacity(0.7))
                    .padding(.vertical, 10).frame(maxWidth: .infinity)
                    .background(ink.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 16)
                .frame(maxWidth: 500).frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { startButton }
        .foregroundStyle(ink).background(paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.light)
    }

    private var hero: some View {
        VStack(spacing: 12) {
            VStack(spacing: 7) {
                Text("ダンジョンの進め方")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("クイズで戦いながら上の階へ")
                    .font(.subheadline).foregroundStyle(ink.opacity(0.72))
            }
            .padding(.top, 20).padding(.horizontal, 20)
            Image("DungeonIntroductionJourney")
                .resizable().scaledToFit()
                .frame(maxWidth: 600).frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.clear, paper], startPoint: .top, endPoint: .bottom)
                        .frame(height: 24)
                }
                .accessibilityHidden(true)
        }
    }

    private var divider: some View {
        Rectangle().fill(ink.opacity(0.07)).frame(height: 1).padding(.leading, 40)
    }

    private func step(_ number: String, title: String, message: String, asset: String?) -> some View {
        HStack(spacing: 12) {
            Text(number).font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(green.opacity(0.75)).frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(.subheadline, design: .rounded, weight: .bold))
                Text(message).font(.caption).foregroundStyle(ink.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let asset {
                Image(otomo: asset).resizable().scaledToFit().frame(width: 42, height: 48)
                    .shadow(color: ink.opacity(0.1), radius: 3, y: 2).accessibilityHidden(true)
            } else {
                VStack(spacing: 5) {
                    Text("HP").font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(green)
                    Capsule().fill(green.opacity(0.13)).frame(width: 38, height: 6)
                        .overlay(alignment: .leading) { Capsule().fill(green).frame(width: 24, height: 6) }
                }
                .frame(width: 42).accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private var startButton: some View {
        Button {
            generateHapticFeedback()
            isTutorialStart = false
            isPresented = false
        } label: {
            HStack {
                Spacer(minLength: 0)
                Text("ダンジョンを始める").font(.headline)
                Spacer(minLength: 0)
                Image(systemName: "arrow.right").font(.subheadline.bold())
            }
            .foregroundStyle(.white).padding(.horizontal, 20).frame(minHeight: 54)
            .background(LinearGradient(colors: [Color(hex: "2D8A6D"), Color(hex: "1A604C")],
                startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.24), lineWidth: 1))
            .shadow(color: green.opacity(0.2), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dungeon.introduction.start")
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 16)
        .frame(maxWidth: 500).frame(maxWidth: .infinity)
        .background(paper)
    }
}

#if DEBUG
/// Local-only preview uses a dedicated preference suite and never changes a learner's dungeon.
struct DungeonIntroductionPreview: View {
    @State private var showsIntroduction = false
    @State private var showsSpotlight = false
    private var defaults: UserDefaults { Self.previewDefaults }

    private static let previewDefaults: UserDefaults = {
        let suite = "itquest.dungeon-introduction.qa"
        let defaults = UserDefaults(suiteName: suite)!
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-DungeonIntroductionQAReset") { defaults.removePersistentDomain(forName: suite) }
        if arguments.contains("-DungeonIntroductionQALegacySeen") {
            defaults.set(true, forKey: DungeonIntroductionHistory.storageKey)
        }
        return defaults
    }()

    var body: some View {
        ZStack {
            R2Artwork("DungeonStorybookForestBackground").scaledToFill().ignoresSafeArea()
            Button("ダンジョンを開く") {
                showsIntroduction = DungeonIntroductionHistory.beginVisit(defaults: defaults)
            }
            .buttonStyle(.borderedProminent).tint(Color(hex: "23785F"))
            .accessibilityIdentifier("dungeon.preview.open")
        }
        .sheet(isPresented: $showsIntroduction) {
            TutorialStoryModalView(isPresented: $showsIntroduction, isTutorialStart: $showsSpotlight)
        }
        .environment(\.sizeCategory, ProcessInfo.processInfo.arguments.contains("-DungeonIntroductionQALargeText")
                     ? .accessibilityExtraExtraExtraLarge : .large)
    }
}
#endif
