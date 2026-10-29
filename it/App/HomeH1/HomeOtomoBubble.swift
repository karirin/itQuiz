import SwiftUI

/// オトモの吹き出し。上向きのしっぽでオトモを指し、今やるべき学習を1つだけ提案する。
struct HomeOtomoBubble: View {
    let suggestion: HomeOtomoSuggestion
    let isSubscribed: Bool
    let lineContext: HomeOtomoLineContext
    let canShowNext: Bool
    let action: () -> Void
    let showNext: () -> Void

    private static let cornerRadius: CGFloat = 22
    private static let tailSize = CGSize(width: 26, height: 14)

    private var line: String {
        HomeOtomoLines.line(for: suggestion, isSubscribed: isSubscribed, context: lineContext)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeOtomoTypingText(title: suggestion.title, line: line)
                // 提案やセリフが変わったら、前の文字を残さず最初から話し始める。
                .id(suggestion.id + ":" + line)
                .font(.system(size: 15, weight: .heavy))
                // 1行の提案でも2行分の高さを確保し、切り替えでオトモの大きさが変わらないようにする。
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("home.h1.suggestion.\(suggestion.id)")

            HStack(spacing: 10) {
                Button(action: action) {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .heavy))
                        Text(suggestion.actionTitle)
                            .font(.system(size: 16, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(HomeH1Palette.ink)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .padding(.horizontal, 8)
                }
                .buttonStyle(HomeH1PressableStyle(fill: HomeH1Palette.primaryButton, cornerRadius: 14))
                .accessibilityLabel("\(suggestion.actionTitle)、\(suggestion.title)")
                .accessibilityIdentifier("home.h1.suggestion.start")

                Button(action: showNext) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(HomeH1Palette.ink.opacity(canShowNext ? 1 : 0.3))
                        .frame(width: 50, height: 50)
                }
                .buttonStyle(HomeH1PressableStyle(fill: HomeH1Palette.surface, cornerRadius: 14))
                .disabled(!canShowNext)
                .accessibilityLabel("次の提案")
                .accessibilityHint(canShowNext ? "別の学習の提案に切り替えます" : "ほかの提案はありません")
                .accessibilityIdentifier("home.h1.suggestion.next")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background {
            BubbleShape(cornerRadius: Self.cornerRadius, tailSize: Self.tailSize)
                .fill(HomeH1Palette.surface)
        }
        .overlay {
            BubbleShape(cornerRadius: Self.cornerRadius, tailSize: Self.tailSize)
                .stroke(HomeH1Palette.ink, style: StrokeStyle(lineWidth: HomeH1Palette.borderWidth, lineJoin: .round))
        }
        .padding(.top, Self.tailSize.height)
        .shadow(color: Color.black.opacity(0.12), radius: 8, x: 0, y: 4)
        .animation(.easeOut(duration: 0.2), value: suggestion)
    }
}

/// まだ表示していない文字も透明にして配置し、タイピング中の改行や縮小率を一定に保つ。
private struct HomeOtomoTypingText: View {
    let title: String
    let line: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var visibleCharacterCount = 0

    private var showsFullLine: Bool { reduceMotion || voiceOverEnabled }

    var body: some View {
        let count = showsFullLine ? line.count : visibleCharacterCount
        (Text(title + "　").foregroundColor(HomeH1Palette.badge)
            + Text(String(line.prefix(count))).foregroundColor(HomeH1Palette.ink)
            + Text(String(line.dropFirst(count))).foregroundColor(.clear))
            .accessibilityLabel(title + "、" + line)
            // 親の提案切り替えアニメーションを文字の出現に引き継がない。
            .transaction { $0.animation = nil }
            .task(id: showsFullLine) {
                await typeLine()
            }
    }

    @MainActor
    private func typeLine() async {
        visibleCharacterCount = 0
        guard !showsFullLine else { return }

        var delay: UInt64 = 35_000_000
        for character in line {
            do {
                try await Task.sleep(nanoseconds: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            visibleCharacterCount += 1
            delay = "、。！？!?…".contains(character) ? 140_000_000 : 35_000_000
        }
    }
}

/// 角丸の四角形の上辺中央から、しっぽが上に伸びる形。しっぽは矩形の外（上）に描く。
private struct BubbleShape: Shape {
    let cornerRadius: CGFloat
    let tailSize: CGSize

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, rect.height / 2, rect.width / 2)
        let tailHalf = tailSize.width / 2
        let midX = rect.midX
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        path.addLine(to: CGPoint(x: midX - tailHalf, y: rect.minY))
        path.addLine(to: CGPoint(x: midX, y: rect.minY - tailSize.height))
        path.addLine(to: CGPoint(x: midX + tailHalf, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r,
                    startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r,
                    startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r,
                    startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r,
                    startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.closeSubpath()
        return path
    }
}

#Preview("吹き出しの各状態") {
    let context = HomeOtomoLineContext(date: Date(), otomoName: "ネッキー", loginStreak: 7)
    VStack(spacing: 24) {
        HomeOtomoBubble(
            suggestion: .learning(.savedITReview(DailyReviewProgress(incorrectCount: 12, questionCount: 5, answeredCount: 0))),
            isSubscribed: false, lineContext: context, canShowNext: true, action: {}, showNext: {}
        )
        HomeOtomoBubble(suggestion: .initialPractice, isSubscribed: false, lineContext: context,
                        canShowNext: false, action: {}, showNext: {})
        HomeOtomoBubble(suggestion: .allDone, isSubscribed: false, lineContext: context,
                        canShowNext: false, action: {}, showNext: {})
    }
    .padding(16)
    .background(Color(hex: "BFE6FF"))
}
