import SwiftUI

/// ホームH-1（上は見る・下は押す）の色。ここ以外で色コードを書かない。
enum HomeH1Palette {
    /// 枠・文字の濃い茶色
    static let ink = Color(hex: "3B3226")
    /// 吹き出しのメインボタン
    static let primaryButton = Color(hex: "FFB71B")
    /// 通知数のバッジ
    static let badge = Color(hex: "E5484D")

    static let surface = Color.white
    static let subtleSurface = Color(hex: "F6F1E7")
    static let experienceTrack = Color(hex: "E9E2D4")
    static let experienceFill = Color(hex: "7C5CFF")
    static let hp = Color(hex: "E5484D")
    static let attack = Color(hex: "E8890C")
    static let shadow = Color.black.opacity(0.22)

    static let videoNoticeAccent = Color(hex: "087C69")
    static let videoNoticeHighlight = Color(hex: "A1F4D8")
    static let videoNoticeInk = Color(hex: "233E37")
    static let videoNoticeSecondary = Color(hex: "597067")
    static let videoNoticeDarkSurface = Color(hex: "1E2927")

    static let borderWidth: CGFloat = 3
    /// ボタン下の立体的な影の高さ
    static let buttonDepth: CGFloat = 4
}

/// 濃い枠と下方向の影を付けた押しボタン。押すと影の分だけ沈む。
struct HomeH1PressableStyle: ButtonStyle {
    var fill: Color
    var cornerRadius: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        let depth = configuration.isPressed ? 1 : HomeH1Palette.buttonDepth
        configuration.label
            .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(HomeH1Palette.ink, lineWidth: HomeH1Palette.borderWidth)
            }
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(HomeH1Palette.ink)
                    .offset(y: depth)
            }
            .offset(y: HomeH1Palette.buttonDepth - depth)
            .padding(.bottom, HomeH1Palette.buttonDepth)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// 赤い数字バッジ。0件なら何も表示しない。
struct HomeH1Badge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 99 ? "99+" : "\(count)")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .padding(.horizontal, 5)
                .frame(minWidth: 20, minHeight: 20)
                .background(HomeH1Palette.badge, in: Capsule())
                .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
                .accessibilityHidden(true)
        }
    }
}
