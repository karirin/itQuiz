import SwiftUI

/// ホームH-1の背景。画像の石畳の広場（立ち位置）が、どの端末でもオトモの足元に来るように置く。
struct HomeH1Background: View {
    /// オトモの足元のy座標（グローバル座標）。計測前は画像を中央に合わせる。
    let anchorY: CGFloat?

    var defaultImageName = "HomeH1BackgroundMeadow"
    var isMotionEnabled = true

    @Environment(\.scenePhase) private var scenePhase
    @State private var scheduleStart = Date()

    var body: some View {
        TimelineView(.periodic(from: scheduleStart, by: 60)) { context in
            scene(appearance: HomeBackgroundAppearance.resolve(date: context.date))
        }
        .id(scheduleStart)
        .onChange(of: scenePhase) { phase in
            if phase == .active { scheduleStart = Date() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            scheduleStart = Date()
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func scene(appearance: HomeBackgroundAppearance) -> some View {
        let baseImageName = appearance.theme.imageName ?? defaultImageName
        let imageName = appearance.theme.imageName(for: appearance.blend.from, defaultImageName: defaultImageName)
        return GeometryReader { geometry in
            let layout = Self.layout(
                container: geometry.size,
                // 時間帯の画像サイズに微差があっても、配置は昼景を基準に固定する。
                imageSize: UIImage(named: baseImageName)?.size ?? geometry.size,
                anchorY: anchorY.map { $0 - geometry.frame(in: .global).minY }
            )
            ZStack {
                Image(imageName)
                    .resizable()
                    .interpolation(.high)

                // 朝焼け・夕焼け・月明かりは絵そのものを使い、色のフィルターを重ねない。
                // 下の画像を不透明に保ち、切り替え中も背景に隙間を作らない。
                if appearance.blend.from != appearance.blend.to && appearance.blend.progress > 0 {
                    Image(appearance.theme.imageName(for: appearance.blend.to, defaultImageName: defaultImageName))
                        .resizable()
                        .interpolation(.high)
                        .opacity(appearance.blend.progress)
                }
            }
                .frame(width: layout.size.width, height: layout.size.height)
                .overlay(alignment: .top) {
                    HomeBackgroundMotionView(theme: appearance.theme, blend: appearance.blend,
                                             isMotionEnabled: isMotionEnabled)
                        // 季節の粒子・湖面・星を、元画像と同じ座標で描く。
                        .frame(width: layout.size.width, height: layout.size.height)
                }
                .position(x: geometry.size.width / 2, y: layout.top + layout.size.height / 2)
        }
    }

    /// 画面を隙間なく覆いつつ、広場の中心を anchorY に合わせる。足りないときは画像を大きくする。
    static func layout(container: CGSize, imageSize: CGSize, anchorY: CGFloat?, plazaCenter: CGFloat = 0.52) -> (size: CGSize, top: CGFloat) {
        guard container.width > 0, container.height > 0, imageSize.width > 0, imageSize.height > 0 else {
            return (container, 0)
        }
        let fillScale = max(container.width / imageSize.width, container.height / imageSize.height)
        var height = imageSize.height * fillScale
        var top = (container.height - height) / 2
        if let anchorY, anchorY > 0, anchorY < container.height {
            // 広場より上で画面の上端まで、下で画面の下端まで届く高さにする。
            height = max(height, anchorY / plazaCenter, (container.height - anchorY) / (1 - plazaCenter))
            top = anchorY - plazaCenter * height
        }
        let width = imageSize.width * height / imageSize.height
        return (CGSize(width: width, height: height), top)
    }
}

/// オトモの足元の位置を背景に伝える。
struct HomeStageFeetKey: PreferenceKey {
    static var defaultValue: CGFloat?
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}
