import SwiftUI

/// 選択中のオトモを主役として大きく表示する。大きさは呼び出し側が残りの高さから決める。
struct HomeStageView: View {
    let avatarName: String
    let size: CGFloat

    var body: some View {
        Group {
            if let motion = HomeOtomoMotion.profile(for: avatarName) {
                HomeAnimatedOtomoView(
                    avatarName: avatarName,
                    motion: motion,
                    size: size,
                    groundsArtwork: avatarName == "ネッキー"
                )
            } else {
                ZStack(alignment: .bottom) {
                    HomeStageShadow(size: size)

                    Image(otomo: avatarName.isEmpty ? "defaultIcon" : avatarName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: size, height: size)
                }
            }
        }
        .frame(width: size, height: size + size * 0.06, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// オトモの足元の影
struct HomeStageShadow: View {
    let size: CGFloat

    var body: some View {
        Ellipse()
            .fill(HomeH1Palette.shadow)
            .frame(width: size * 0.62, height: size * 0.11)
            .blur(radius: 3)
            .offset(y: size * 0.03)
    }
}

#Preview("オトモ") {
    HomeStageView(avatarName: "", size: 220)
        .padding()
        .background(Color(hex: "BFE6FF"))
}

#Preview("ネッキー（動き）") {
    HomeStageView(avatarName: "ネッキー", size: 220)
        .padding()
        .background(Color(hex: "BFE6FF"))
}
