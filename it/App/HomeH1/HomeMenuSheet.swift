import SwiftUI

/// メニューから開く画面。遷移はContentViewの既存の入口（openSocialFeatureなど）が担当する。
enum HomeMenuDestination: String, Identifiable {
#if DEBUG || BASICS_COURSE
    case basics
#endif
    case story, mission, rankedLeague, gacha, ranking, companionDex, title, friend, guild, bookmarks, glossary

    var id: String { rawValue }
}

/// メニューの各項目に出す通知数と進捗。
struct HomeMenuState: Equatable {
    var missionClaimableCount = 0
    var friendNotificationCount = 0
    var guildNotificationCount = 0
    var guildName: String?
    var guildProgress: Double?
    var guildProgressLabel: String?

    /// メニューボタンの赤いバッジ。シートにあるフレンド・ギルドの合計。
    /// ミッションはホームにボタンがあるので、そちらのバッジに出す。
    var totalBadgeCount: Int {
        friendNotificationCount + guildNotificationCount
    }
}

/// メニューボタンから下に出すシート。毎日の活動・収集・交流・学習の入口をまとめる。
struct HomeMenuSheet: View {
    let state: HomeMenuState
    let select: (HomeMenuDestination) -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
#if DEBUG || BASICS_COURSE
                wideCard(
                    title: "基礎から学ぶ",
                    subtitle: "ITパスポートの基礎を順番に学ぶ",
                    icon: "leaf.fill",
                    systemImage: true,
                    badge: 0,
                    destination: .basics
                )
#endif
                section("冒険") {
                    wideCard(
                        title: "ストーリーモード",
                        subtitle: "物語の世界を冒険する",
                        icon: "map.fill",
                        systemImage: true,
                        badge: 0,
                        destination: .story
                    )
                }

                section("あつめる") {
                    HStack(spacing: 10) {
                        iconButton(title: "ランキング", icon: "HomeRankingIcon", destination: .ranking)
                        iconButton(title: "おとも図鑑", icon: "HomeCompanionDexIcon", destination: .companionDex)
                        iconButton(title: "称号", icon: "HomeTitleIcon", destination: .title)
                    }
                }

                section("みんなで") {
                    HStack(spacing: 10) {
                        wideCard(
                            title: "フレンド",
                            subtitle: state.friendNotificationCount > 0 ? "新着情報があります" : "フレンドとつながろう",
                            icon: "HomeFriendIcon",
                            badge: state.friendNotificationCount,
                            destination: .friend
                        )
                        wideCard(
                            title: "ギルド",
                            subtitle: state.guildName ?? "仲間と一緒に強くなろう",
                            icon: "HomeGuildIcon",
                            badge: state.guildNotificationCount,
                            progress: state.guildProgress,
                            progressLabel: state.guildProgressLabel,
                            destination: .guild
                        )
                    }
                }

                section("学習") {
                    wideCard(
                        title: "ブックマーク",
                        subtitle: "保存した問題を見直す",
                        icon: "bookmark.fill",
                        systemImage: true,
                        badge: 0,
                        destination: .bookmarks
                    )
                    wideCard(
                        title: "用語集",
                        subtitle: "IT用語の意味を調べる",
                        icon: "book.closed.fill",
                        systemImage: true,
                        badge: 0,
                        destination: .glossary
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .padding(.bottom, 16)
        }
        .questScreen(.menu)
        .background(HomeH1Palette.subtleSurface.ignoresSafeArea())
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(HomeH1Palette.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func wideCard(
        title: String,
        subtitle: String,
        icon: String,
        systemImage: Bool = false,
        badge: Int,
        progress: Double? = nil,
        progressLabel: String? = nil,
        destination: HomeMenuDestination
    ) -> some View {
        Button { select(destination) } label: {
            HStack(spacing: 8) {
                Group {
                    if systemImage {
                        Image(systemName: icon)
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(HomeH1Palette.primaryButton)
                            .frame(width: 40, height: 40)
                    } else {
                        Image(icon)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(HomeH1Palette.ink)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(HomeH1Palette.ink.opacity(0.7))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let progress {
                        HStack(spacing: 4) {
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(HomeH1Palette.experienceTrack)
                                    Capsule()
                                        .fill(HomeH1Palette.primaryButton)
                                        .frame(width: proxy.size.width * min(max(progress, 0), 1))
                                }
                            }
                            .frame(height: 5)
                            if let progressLabel {
                                Text(progressLabel)
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(HomeH1Palette.ink)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        }
        .buttonStyle(HomeH1PressableStyle(fill: HomeH1Palette.surface, cornerRadius: 14))
        .overlay(alignment: .topTrailing) {
            HomeH1Badge(count: badge).offset(x: 5, y: -5)
        }
        .accessibilityLabel(badge > 0 ? "\(title)、\(subtitle)、通知\(badge)件" : "\(title)、\(subtitle)")
        .accessibilityIdentifier("home.h1.menu.\(destination.rawValue)")
    }

    private func iconButton(title: String, icon: String, destination: HomeMenuDestination) -> some View {
        Button { select(destination) } label: {
            VStack(spacing: 4) {
                Image(icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(HomeH1Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .padding(.horizontal, 2)
        }
        .buttonStyle(HomeH1PressableStyle(fill: HomeH1Palette.surface, cornerRadius: 14))
        .accessibilityLabel(title)
        .accessibilityIdentifier("home.h1.menu.\(destination.rawValue)")
    }
}

#Preview("メニュー") {
    Color.clear.sheet(isPresented: .constant(true)) {
        HomeMenuSheet(
            state: HomeMenuState(missionClaimableCount: 2, friendNotificationCount: 0,
                                 guildNotificationCount: 1, guildName: "ITクエスト団", guildProgress: 0.6,
                                 guildProgressLabel: "達成60%"),
            select: { _ in }
        )
        .presentationDetents([.medium, .large])
    }
}
