#if DEBUG || BASICS_COURSE
import SwiftUI
import WebKit

/// Read-only projection of the course. The page owns admission, saves and retries.
struct HomeLesson: Decodable {
    let area, title, stamina, state: String
    let number, done, count: Int
    let staminaCount, staminaCapacity: Int?
    let next: String?
    let returning: Bool?
    var action: String {
        switch state {
        case "resume": return "続きから"
        case "done": return "復習する"
        case "preview": return "エリアを選ぶ"
        default: return "挑戦する"
        }
    }
    var invitation: String {
        switch state {
        case "resume": return "続きからやってみる？"
        case "done": return "もう一度やってみる？"
        case "preview": return "ほかのエリアも見てみる？"
        default: return "いっしょに挑戦してみる？"
        }
    }
}

@MainActor
final class BasicsHomeSession: ObservableObject {
    enum Action: String { case start, tutorial, map, areas, stamina, next }
    @Published private(set) var lesson: HomeLesson?
    @Published private(set) var expanded = false
    @Published private(set) var tutorialFinished = false
    @Published private(set) var tutorialRevealed = false
    var returning: Bool { expanded && lesson?.returning == true }
    weak var page: WKWebView?
    var companionFrame = CGRect.zero

    func reset() {
        page = nil
        tutorialRevealed = false
        lesson = nil
        expanded = false
    }

    func receive(_ body: Any, in view: WKWebView) {
        page = view
        if body as? String == "tutorialReveal" {
            tutorialRevealed = true
        } else if body as? String == "tutorialFinished" {
            tutorialFinished = true
        } else if body as? String == "expanded" {
            expanded = true
        } else if let data = body as? String,
                  let item = try? JSONDecoder().decode(HomeLesson.self, from: Data(data.utf8)) {
            if item.returning == true {
                withAnimation(.easeOut(duration: 0.24)) { lesson = item }
            } else {
                lesson = item
                tutorialRevealed = false
                expanded = false
            }
        }
    }

    func send(_ action: Action) {
        guard let page, !expanded else { return }
        // HomeStageView aligns the square artwork to the bottom of a taller stage.
        let artwork = CGRect(x: companionFrame.minX, y: companionFrame.maxY - companionFrame.width,
                             width: companionFrame.width, height: companionFrame.width)
        let rect = page.convert(artwork, from: nil)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        page.callAsyncJavaScript("window.openFromHome(action, origin)",
            arguments: ["action": action.rawValue, "origin": [rect.midX, rect.midY, rect.width]],
            in: nil, in: .page, completionHandler: nil)
    }
}

struct OpeningLessonAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct HomeLessonStage<Companion: View>: View {
    let lesson: HomeLesson
    let session: BasicsHomeSession
    var guided = false
    let companion: (CGFloat) -> Companion
    private let ink = HomeH1Palette.ink

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 260
            VStack(spacing: compact ? 5 : 12) {
                GeometryReader { field in
                    let width = field.size.width
                    let feet = field.size.height - (compact ? 10 : 17)
                    let areaWidth = min(128, width * 0.32)
                    let centerX = width * 0.395
                    // 地名の左に8pt、ステータスの下に余白を残して足元を固定する。
                    let availableWidth = 2 * (width - 12 - areaWidth - 8 - centerX)
                    let baseSize = min(260, (feet - (compact ? 29 : 10)) / 1.06)
                    let size = max(34, min(baseSize * 1.08, availableWidth, (feet - 6) / 1.02))
                    ZStack(alignment: .topLeading) {
                        trail(width: width, feet: feet)
                        companion(size)
                            // WebKit draws the flying companion until touchdown.
                            .opacity(lesson.returning == true ? 0 : 1)
                            .background {
                                GeometryReader { avatar in
                                    let frame = avatar.frame(in: .global)
                                    Color.clear.onAppear { session.companionFrame = frame }
                                        .onChange(of: frame) { session.companionFrame = $0 }
                                }
                            }
                            .allowsHitTesting(false)
                            .position(x: centerX, y: feet - size * 0.49)
                        areaButton
                            .frame(width: areaWidth)
                            .padding(.trailing, 12)
                            .padding(.top, 9)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .frame(width: width, height: field.size.height)
                }
                invitation(compact: compact)
                    .padding(.horizontal, 12)
            }
            .padding(.bottom, compact ? 6 : 12)
        }
    }

    private var areaButton: some View {
        Button { session.send(.areas) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(lesson.area)
                    Image(systemName: "chevron.down").font(.caption.bold())
                }
                .font(.system(size: 15, weight: .heavy))
                Text("\(lesson.done) / \(lesson.count) 完了").font(.caption.bold())
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 44)
            .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityHint("エリアを選ぶ")
        .buttonStyle(.plain)
        .foregroundStyle(HomeH1Palette.videoNoticeInk)
        .shadow(color: HomeH1Palette.shadow, radius: 2, y: 2)
    }

    private func trail(width: CGFloat, feet: CGFloat) -> some View {
        let lift = min(width * 0.095, max(0, feet - 82))
        let radius = min(width * 0.17, feet * 0.64)
        return ZStack(alignment: .topLeading) {
            if let next = lesson.next {
                ForEach(0..<4, id: \.self) { index in
                    let t = CGFloat(index + 1) / 5
                    Ellipse().fill(.yellow).overlay(Ellipse().stroke(.white, lineWidth: 1))
                        .frame(width: 10 - 4 * t, height: 6 - 2 * t)
                        .shadow(color: .yellow, radius: 4)
                        .position(x: width * (0.53 + 0.21 * t), y: feet - lift * t + 5 * sin(.pi * t * 2))
                }
                Button { session.send(.next) } label: {
                    ZStack {
                        Ellipse().fill(.white.gradient)
                            .overlay(Ellipse().stroke(.white, lineWidth: 2))
                            .shadow(color: ink.opacity(0.75), radius: 1, y: 4)
                            .frame(width: 66, height: 32)
                        Text("\(lesson.number + 1)").font(.headline.bold()).foregroundStyle(ink)
                        Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.white)
                            .padding(5).background(ink.opacity(0.9), in: Circle()).offset(x: 26, y: -11)
                    }
                    .frame(width: 76, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("次のレッスン \(lesson.number + 1) \(next)")
                .position(x: width * 0.80, y: feet - lift)
            }
            Ellipse()
                .fill(LinearGradient(colors: [.green, .yellow, .green], startPoint: .top, endPoint: .bottom))
                .overlay(Ellipse().stroke(.yellow, lineWidth: 6))
                .overlay(Ellipse().stroke(.white, lineWidth: 2))
                .shadow(color: .yellow, radius: 9)
                .shadow(color: ink.opacity(0.45), radius: 2, y: 5)
                .frame(width: radius * 2, height: radius * 0.46)
                .position(x: width * 0.395, y: feet)
        }
    }

    private func invitation(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 6) {
            HStack(spacing: 8) {
                Text("レッスン \(lesson.number)").foregroundStyle(HomeH1Palette.badge).fixedSize()
                Text(lesson.title).lineLimit(1).minimumScaleFactor(0.68)
            }
            .font(.system(size: compact ? 12 : 15, weight: .heavy))
            Text(lesson.invitation).font(.system(size: compact ? 14 : 17, weight: .bold))
            HStack(spacing: 10) {
                Button { session.send(.start) } label: {
                    Label(guided ? "レッスン1を受ける" : lesson.action, systemImage: "play.fill")
                        .font(.system(size: 17, weight: .heavy))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(HomeH1PressableStyle(fill: HomeH1Palette.primaryButton))
                .anchorPreference(key: OpeningLessonAnchor.self, value: .bounds) { $0 }
                if !guided {
                    Button { session.send(.map) } label: {
                        Label("マップ", systemImage: "map")
                            .font(.system(size: 14, weight: .heavy))
                            .frame(width: 100, height: 44)
                    }
                    .buttonStyle(HomeH1PressableStyle(fill: .white))
                    .accessibilityLabel("レッスンマップを開く")
                }
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 14).padding(.vertical, compact ? 6 : 11)
        .background {
            LessonInvitationBubble()
                .fill(.white)
                .overlay(LessonInvitationBubble().stroke(ink, lineWidth: 3))
                .shadow(color: HomeH1Palette.shadow, radius: 4, y: 4)
        }
    }
}

private struct LessonInvitationBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.minX + rect.width * 0.39
        let top = rect.minY
        let corners = [
            CGPoint(x: rect.maxX, y: top),
            CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY),
            CGPoint(x: rect.minX, y: top)
        ]
        var path = Path()
        path.move(to: CGPoint(x: x - 10, y: top))
        path.addLine(to: CGPoint(x: x, y: top - 10))
        path.addLine(to: CGPoint(x: x + 10, y: top))
        for i in corners.indices {
            path.addArc(tangent1End: corners[i], tangent2End: corners[(i + 1) % corners.count], radius: 22)
        }
        path.closeSubpath()
        return path
    }
}
#endif
