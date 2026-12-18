import RiveRuntime
import SwiftUI

private enum DefenseNoticePalette {
    static let background = SwiftUI.Color(red: 0.07, green: 0.11, blue: 0.19)
    static let surface = SwiftUI.Color(red: 0.11, green: 0.16, blue: 0.25)
    static let gold = SwiftUI.Color(red: 0.94, green: 0.82, blue: 0.57)
    static let secondary = SwiftUI.Color(red: 0.74, green: 0.79, blue: 0.86)
}

/// Owns one native Rive worker for the notice; all animation data is bundled and works offline.
@MainActor
private enum DefenseLimeAsset {
    static var worker: Worker?

    static func load() async throws -> RiveRuntime.Rive {
        let activeWorker: Worker
        if let worker { activeWorker = worker }
        else {
            let created = try await Worker()
            worker = created
            activeWorker = created
        }
        let file = try await RiveRuntime.File(source: .local("LeagueDefenseLime", Bundle.main), worker: activeWorker)
        return try await RiveRuntime.Rive(file: file)
    }
}

struct LeagueDefenseLimeView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animation: RiveRuntime.Rive?
    @State private var replay = UUID()
    @State private var isVisible = false

    var body: some View {
        Button {
            guard !reduceMotion else { return }
            replay = UUID()
        } label: {
            Group {
                if let animation {
                    RiveUIViewRepresentable(rive: animation)
                        .paused(reduceMotion || scenePhase != .active || !isVisible)
                        .frameRate(.fps(30))
                        .allowsHitTesting(false)
                } else {
                    Image("ライム").resizable().scaledToFit().padding(15)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("ライム")
        .accessibilityHint(reduceMotion ? "" : "タップすると小さくジャンプします")
        .accessibilityIdentifier("leagueDefense.lime")
        .task(id: replay) {
            do {
                let loaded = try await DefenseLimeAsset.load()
                try Task.checkCancellation()
                animation = loaded
            } catch is CancellationError {
                return
            } catch {
                // The notice and its controls remain usable if the asset cannot be decoded.
                animation = nil
            }
        }
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
    }
}

struct LeagueDefenseNotice: View {
    let report: LeagueDefenseReport
    var isSample = false
    let acknowledge: () -> Void
    let later: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showsDetails = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                SwiftUI.Color.black.opacity(0.76).ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: 42)
                        card
                            .frame(maxWidth: 360)
                        if isSample {
                            Text("プレビュー用のサンプル結果")
                                .font(.caption2)
                                .foregroundStyle(DefenseNoticePalette.secondary)
                                .padding(.top, 18)
                                .accessibilityIdentifier("leagueDefense.sample")
                        }
                        Spacer(minLength: 24)
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
            }
        }
        .preferredColorScheme(.dark)
        .accessibilityAddTraits(.isModal)
        .modifier(DefenseNoticePresentationBackground())
    }

    private var card: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [.mint.opacity(0.16), .clear], center: .center,
                                         startRadius: 15, endRadius: 105))
                Circle().stroke(.white.opacity(0.09), lineWidth: 1).padding(16)
                LeagueDefenseLimeView()
            }
            .frame(height: heroHeight)
            .padding(.top, -38)
            .padding(.bottom, 8)

            if showsDetails { detailContent }
            else { summaryContent }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, showsDetails ? 24 : 8)
        .foregroundStyle(.white)
        .background {
            RoundedRectangle(cornerRadius: 27)
                .fill(LinearGradient(colors: [SwiftUI.Color(red: 0.15, green: 0.20, blue: 0.29), DefenseNoticePalette.surface],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay { RoundedRectangle(cornerRadius: 27).stroke(DefenseNoticePalette.gold.opacity(0.4), lineWidth: 1) }
        .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
    }

    private var heroHeight: CGFloat { dynamicTypeSize.isAccessibilitySize || showsDetails ? 110 : 180 }

    private var summaryContent: some View {
        VStack(spacing: 0) {
            Label("リーグ戦・防衛レポート", systemImage: "shield.checkered")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DefenseNoticePalette.gold)
                .padding(.bottom, 9)
            Text("おかえりなさい！")
                .font(.system(.title2, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
            Text("留守の間も、おともが奮闘しました。\n新しい防衛結果が届いています。")
                .font(.subheadline)
                .foregroundStyle(DefenseNoticePalette.secondary)
                .lineSpacing(4)
                .multilineTextAlignment(.center)
                .padding(.top, 11)
                .padding(.bottom, 20)

            VStack(spacing: 0) {
                Divider().overlay(.white.opacity(0.15))
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("未確認の防衛戦 \(report.rows.count)件").font(.caption)
                            .foregroundStyle(DefenseNoticePalette.secondary)
                        Text(report.score).font(.headline).monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("LPの変化").font(.caption).foregroundStyle(DefenseNoticePalette.secondary)
                        lpTotal
                    }
                }
                .padding(.vertical, 15)
                Divider().overlay(.white.opacity(0.15))
            }
            reflectedLabel.padding(.vertical, 14)
            goldButton("防衛結果を見る", identifier: "leagueDefense.details") {
                showsDetails = true
            }
            Button("あとで確認する", action: later)
                .font(.subheadline)
                .foregroundStyle(DefenseNoticePalette.secondary)
                .frame(maxWidth: .infinity, minHeight: 47)
                .padding(.top, 4)
                .accessibilityIdentifier("leagueDefense.later")
        }
    }

    private var detailContent: some View {
        VStack(spacing: 0) {
            HStack {
                Text("防衛戦の明細").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { showsDetails = false } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }
                .foregroundStyle(DefenseNoticePalette.secondary)
                .accessibilityLabel("レポートに戻る")
            }
            ForEach(report.rows) { row in
                HStack(spacing: 10) {
                    Image(systemName: row.result.outcome == .won ? "checkmark.shield.fill" : "shield.fill")
                        .foregroundStyle(resultColor(row.result.outcome))
                        .frame(width: 31, height: 34)
                        .background(resultColor(row.result.outcome).opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(outcomeTitle(row.result.outcome)) · \(row.opponent.name)")
                            .font(.subheadline.weight(.semibold))
                        Text(row.finishedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2).foregroundStyle(DefenseNoticePalette.secondary)
                    }
                    Spacer(minLength: 4)
                    Text("\(row.result.lpChange >= 0 ? "+" : "−")\(abs(row.result.lpChange)) LP")
                        .font(.subheadline.bold()).monospacedDigit()
                        .foregroundStyle(resultColor(row.result.outcome))
                        .fixedSize()
                }
                .padding(.vertical, 12)
                Divider().overlay(.white.opacity(0.1))
            }
            HStack {
                Text("LPの変化").font(.subheadline).foregroundStyle(DefenseNoticePalette.secondary)
                Spacer()
                lpTotal
            }
            .padding(.top, 15)
            reflectedLabel.padding(.vertical, 13)
            goldButton("確認して閉じる", identifier: "leagueDefense.acknowledge", action: acknowledge)
        }
    }

    private var lpTotal: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(report.lpLabel).font(.system(.title, design: .rounded, weight: .heavy))
            Text("LP").font(.caption)
        }
        .foregroundStyle(DefenseNoticePalette.gold)
        .monospacedDigit()
        .accessibilityLabel("LPの変化 \(report.lpChange)")
    }

    private var reflectedLabel: some View {
        Text(isSample ? "表示確認用 · 成績には反映されません" : "防衛戦によるLPの変化 · 反映済み")
            .font(.caption)
            .foregroundStyle(DefenseNoticePalette.secondary)
            .multilineTextAlignment(.center)
    }

    private func goldButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(SwiftUI.Color(red: 0.19, green: 0.17, blue: 0.15))
                .background(LinearGradient(colors: [SwiftUI.Color(red: 0.95, green: 0.85, blue: 0.62), DefenseNoticePalette.gold],
                                           startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func outcomeTitle(_ outcome: LeagueQuizResult.Outcome) -> String {
        switch outcome {
        case .won: return "防衛成功"
        case .lost: return "防衛失敗"
        case .draw: return "引き分け"
        }
    }

    private func resultColor(_ outcome: LeagueQuizResult.Outcome) -> SwiftUI.Color {
        switch outcome {
        case .won: return SwiftUI.Color(red: 0.68, green: 0.89, blue: 0.75)
        case .lost: return SwiftUI.Color(red: 0.94, green: 0.70, blue: 0.75)
        case .draw: return DefenseNoticePalette.secondary
        }
    }
}

private struct DefenseNoticePresentationBackground: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) { content.presentationBackground(.clear) }
        else { content.background(DefenseNoticePalette.background.ignoresSafeArea()) }
    }
}

#if DEBUG
struct LeagueDefenseNoticePreview: View {
    @State private var isShowing = true
    private var report: LeagueDefenseReport {
        let now = Date().timeIntervalSince1970 * 1_000
        let rows = [("まめ", true, 0), ("クイズ好き", false, 1), ("そら", true, 2)].enumerated().map { index, value in
            LeagueHistoryRecord(id: "preview-\(index)", result: LeagueQuizResult(outcome: value.1 ? .won : .lost,
                correct: nil, opponentCorrect: nil, lpBefore: 1284, lpAfter: value.1 ? 1287 : 1274,
                remainingHP: nil, opponentRemainingHP: nil), opponent: LeagueProfile(name: value.0, avatarName: "ライム"),
                defense: true, finishedAtMillis: now - Double(value.2) * 3_600_000, usesLearningScore: false)
        }
        return LeagueDefenseReport(userID: "local-preview", rows: rows,
                                   checkpoint: .init(finishedAtMillis: now, ids: [rows[0].id]))
    }

    var body: some View {
        ZStack {
            DefenseNoticePalette.background.ignoresSafeArea()
            Button("防衛ポップアップをもう一度見る") { isShowing = true }
                .tint(DefenseNoticePalette.gold)
            if isShowing {
                LeagueDefenseNotice(report: report, isSample: true,
                                    acknowledge: { isShowing = false }, later: { isShowing = false })
            }
        }
    }
}
#endif
