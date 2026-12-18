import SwiftUI

private struct VideoFeatureNoticeAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>?
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

extension View {
    func videoFeatureNoticeTarget() -> some View {
        anchorPreference(key: VideoFeatureNoticeAnchor.self, value: .bounds) { $0 }
    }

    func videoFeatureNotice(isPresented: Bool, onShown: @escaping () -> Void,
                            onOpen: @escaping () -> Void, onLater: @escaping () -> Void) -> some View {
        accessibilityHidden(isPresented)
            .allowsHitTesting(!isPresented)
            .overlayPreferenceValue(VideoFeatureNoticeAnchor.self) { anchor in
                GeometryReader { safeGeometry in
                    GeometryReader { geometry in
                        if isPresented, let anchor {
                            // 原点の差と inset は同じ保護領域を表す場合があるので加算しない。
                            let safeTop = max(safeGeometry.safeAreaInsets.top,
                                              safeGeometry.frame(in: .global).minY - geometry.frame(in: .global).minY)
                            VideoFeatureSpotlight(target: geometry[anchor], onOpen: onOpen, onLater: onLater,
                                                  safeAreaTop: safeTop)
                                .onAppear {
#if DEBUG
                                    let origin = geometry.frame(in: .global).origin
                                    VideoNoticeGeometryDiagnostics.record("anchor", geometry[anchor].offsetBy(dx: origin.x, dy: origin.y))
#endif
                                    onShown()
                                }
                        }
                    }
                    // Anchor の解決と描画を同じ座標空間で行う。
                    // 拡張前の安全な上端はカードの配置にだけ使う。
                    .ignoresSafeArea()
                }
            }
    }

    fileprivate func recordingVideoNoticeFrame() -> some View {
#if DEBUG
        background(GeometryReader { geometry in
            Color.clear
                .onAppear { VideoNoticeGeometryDiagnostics.record("rendered", geometry.frame(in: .global)) }
                .onChange(of: geometry.frame(in: .global)) {
                    VideoNoticeGeometryDiagnostics.record("rendered", $0)
                }
        })
#else
        self
#endif
    }
}

#if DEBUG
private enum VideoNoticeGeometryDiagnostics {
    static func record(_ label: String, _ frame: CGRect) {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-VideoFeatureNoticePreview") || arguments.contains("-ReplayVideoFeatureNotice") else { return }
        print("VIDEO_NOTICE_FRAME \(label) x=\(frame.minX) y=\(frame.minY) w=\(frame.width) h=\(frame.height)")
    }
}
#endif

private struct VideoFeatureNoticeMask: Shape {
    let target: CGRect
    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRoundedRect(in: target.insetBy(dx: -3, dy: -3),
                            cornerSize: CGSize(width: 23, height: 23))
        return path
    }
}

private struct VideoFeatureNoticePointer: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        path.closeSubpath()
        return path
    }
}

/// ホームの実際の動画ボタンの位置に追従する。教材画像は同梱済みの静止画を使う。
struct VideoFeatureSpotlight: View {
    let target: CGRect
    let onOpen: () -> Void
    let onLater: () -> Void
    var safeAreaTop: CGFloat = 0

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24
    @State private var contentHeight: CGFloat = 430

    private var surface: Color { colorScheme == .dark ? HomeH1Palette.videoNoticeDarkSurface : .white }
    private var ink: Color { colorScheme == .dark ? .white : HomeH1Palette.videoNoticeInk }
    private var secondary: Color { colorScheme == .dark ? .white.opacity(0.75) : HomeH1Palette.videoNoticeSecondary }

    var body: some View {
        GeometryReader { geometry in
            let width = min(400, max(0, geometry.size.width - 32))
            let top = max(geometry.safeAreaInsets.top, safeAreaTop) + 12
            let spaceAbove = max(0, target.minY - top - 22)
            let fitsAbove = spaceAbove >= 180
            let available = fitsAbove ? spaceAbove : max(180, geometry.size.height - top - 24)
            let height = min(contentHeight, available)
            let cardTop = fitsAbove ? target.minY - height - 22 : top
            let imageHeight = min(max(0, width - 64) * 9 / 16, max(72, available - 247))

            ZStack(alignment: .topLeading) {
                VideoFeatureNoticeMask(target: target)
                    .fill(.black.opacity(0.68), style: FillStyle(eoFill: true))
                    .contentShape(Rectangle())
                    .onTapGesture { }

                Button(action: onOpen) {
                    Color.clear
                        .frame(width: target.width, height: target.height)
                        .contentShape(RoundedRectangle(cornerRadius: 20))
                }
                    .buttonStyle(.plain)
                    .recordingVideoNoticeFrame()
                    .position(x: target.midX, y: target.midY)
                    .accessibilityLabel("動画で学ぶ")
                    .accessibilityIdentifier("videoNotice.target")

                RoundedRectangle(cornerRadius: 23)
                    .stroke(HomeH1Palette.videoNoticeHighlight, lineWidth: 3)
                    .shadow(color: HomeH1Palette.videoNoticeHighlight.opacity(0.5), radius: 10)
                    .frame(width: target.width + 6, height: target.height + 6)
                    .position(x: target.midX, y: target.midY)
                    .allowsHitTesting(false)

                ScrollView(.vertical, showsIndicators: false) {
                    cardContent(imageHeight: imageHeight)
                        .padding(.vertical, 20)
                        .padding(.horizontal, 32)
                        .background(GeometryReader { content in
                            Color.clear.onAppear { contentHeight = content.size.height }
                                .onChange(of: content.size.height) { contentHeight = $0 }
                        })
                }
                .frame(width: width, height: height)
                .accessibilityIdentifier("videoNotice.card")
                .background(surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    if fitsAbove {
                        VideoFeatureNoticePointer().fill(surface)
                            .frame(width: 24, height: 14)
                            .offset(x: min(max(target.midX - (geometry.size.width - width) / 2 - 12, 24), width - 48), y: 13)
                    }
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
                .position(x: geometry.size.width / 2, y: cardTop + height / 2)
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityIdentifier("videoNotice.overlay")
        }
    }

    private func cardContent(imageHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("新機能のお知らせ", systemImage: "sparkles")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(colorScheme == .dark ? HomeH1Palette.videoNoticeHighlight : HomeH1Palette.videoNoticeAccent)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(HomeH1Palette.videoNoticeAccent.opacity(0.1), in: Capsule())

            Text("動画でITの知識を学ぼう")
                .font(.system(size: titleSize, weight: .bold))
                .tracking(0.24)
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("videoNotice.title")

            VStack(spacing: 6) {
                Image("LearningVideoThumbnail_dns")
                    .resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(height: imageHeight)
                    .background(HomeH1Palette.subtleSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .bottomTrailing) {
                        Text("動画のワンシーン")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(HomeH1Palette.videoNoticeInk.opacity(0.9), in: RoundedRectangle(cornerRadius: 5))
                            .padding(6)
                    }
                    .accessibilityLabel("ライムがDNSのしくみを図で説明している動画の一場面")
                HStack(alignment: .top) {
                    Text("DNSのしくみ").fontWeight(.semibold).foregroundStyle(ink)
                    Spacer(minLength: 8)
                    Text("図解とライムの解説").foregroundStyle(secondary)
                }
                .font(.system(size: 11))
            }

            Button(action: onOpen) {
                Label("動画を見てみる", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(HomeH1Palette.videoNoticeAccent, in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("videoNotice.open")

            Button(action: onLater) {
                Text("あとで")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .accessibilityIdentifier("videoNotice.later")
        }
    }
}

#if DEBUG
struct VideoFeatureSpotlight_Previews: PreviewProvider {
    static var previews: some View {
        VideoFeatureSpotlight(target: CGRect(x: 12, y: 680, width: 204, height: 90), onOpen: {}, onLater: {})
            .frame(width: 440, height: 956)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("動画のお知らせ")
        VideoFeatureSpotlight(target: CGRect(x: 12, y: 440, width: 144, height: 64), onOpen: {}, onLater: {})
            .frame(width: 320, height: 667)
            .environment(\.colorScheme, .dark)
            .previewLayout(.sizeThatFits)
            .previewDisplayName("小さい画面・ダーク")
    }
}
#endif
