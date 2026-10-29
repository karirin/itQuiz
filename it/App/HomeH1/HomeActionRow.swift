import SwiftUI

/// よく使う入口。1行目にダンジョン・学習モード、2行目にストーリー、3行目にガチャ・ミッション・メニュー。
/// 画像の入口はすべて同じ絵のボタン（HomeModeTile）を使う。
struct HomeActionRow: View {
    let missionBadgeCount: Int
    let menuBadgeCount: Int
    let openDungeon: () -> Void
    let openLearningMode: () -> Void
    let openStory: () -> Void
    let openGacha: () -> Void
    let openMission: () -> Void
    let openMenu: () -> Void

    private static let spacing: CGFloat = 8
    private static let smallButtonAspectRatio: CGFloat = 1.9

    var body: some View {
        VStack(spacing: Self.spacing) {
            HStack(spacing: Self.spacing) {
                HomeModeTile(
                    title: "ダンジョン",
                    artworkName: "HomeDungeonButtonLandscapeV2",
                    artworkContentBounds: CGRect(x: 11.0 / 1728, y: 31.0 / 910,
                                                 width: 1706.0 / 1728, height: 838.0 / 910),
                    stretchesArtworkToFrame: true,
                    action: openDungeon
                )

                HomeModeTile(
                    title: "学習モード",
                    artworkName: "HomeTrainingButtonLandscapeV2",
                    artworkContentBounds: CGRect(x: 8.0 / 1728, y: 6.0 / 910,
                                                 width: 1712.0 / 1728, height: 881.0 / 910),
                    stretchesArtworkToFrame: true,
                    action: openLearningMode
                )
                .learningTourTarget(.home)
                .accessibilityIdentifier("learningTour.openLearningMode")
            }

            HomeModeTile(
                title: "ストーリーモード",
                artworkName: "HomeStoryButtonLandscapeV2",
                aspectRatio: 4.3,
                artworkVerticalPadding: 1,
                artworkContentBounds: CGRect(x: 5.0 / 1923, y: 187.0 / 818,
                                             width: 1913.0 / 1923, height: 439.0 / 818),
                action: openStory
            )

            HStack(spacing: Self.spacing) {
                artworkButton(title: "ガチャ", artworkName: "HomeGachaButtonIllustrated",
                              badge: 0, action: openGacha)
                    .accessibilityIdentifier("home.h1.gacha")

                artworkButton(title: "ミッション", artworkName: "HomeMissionButtonIllustrated",
                              badge: missionBadgeCount, action: openMission)
                    .accessibilityIdentifier("home.h1.mission")

                menuButton
            }
        }
    }

    /// 文字を含む専用の絵を使い、学習・ストーリーと同じファンタジー調にそろえる。
    private func artworkButton(title: String, artworkName: String,
                               badge: Int, action: @escaping () -> Void) -> some View {
        HomeModeTile(
            title: title,
            artworkName: artworkName,
            aspectRatio: Self.smallButtonAspectRatio,
            artworkVerticalPadding: 2,
            artworkContentBounds: CGRect(x: 8.0 / 1728, y: 6.0 / 910,
                                         width: 1712.0 / 1728, height: 881.0 / 910),
            action: action
        )
        .overlay(alignment: .topTrailing) {
            HomeH1Badge(count: badge)
                .offset(x: 4, y: -6)
        }
        .accessibilityLabel(title)
        .accessibilityValue(badge > 0 ? "通知\(badge)件" : "")
    }

    private var menuButton: some View {
        Button(action: openMenu) {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 18, weight: .bold))
                Text("メニュー")
                    .font(.system(size: 13, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(Self.smallButtonAspectRatio, contentMode: .fit)
            .background(HomeH1Palette.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressedEffectStyle())
        .overlay(alignment: .topTrailing) {
            HomeH1Badge(count: menuBadgeCount)
                .offset(x: 4, y: -6)
        }
        .accessibilityLabel("メニュー")
        .accessibilityValue(menuBadgeCount > 0 ? "通知\(menuBadgeCount)件" : "")
        .accessibilityIdentifier("home.h1.menu")
    }
}

#Preview("通常ボタン") {
    HomeActionRow(missionBadgeCount: 2, menuBadgeCount: 3, openDungeon: {}, openLearningMode: {},
                  openStory: {}, openGacha: {}, openMission: {}, openMenu: {})
        .padding(12)
        .background(Color(hex: "BFE6FF"))
}
