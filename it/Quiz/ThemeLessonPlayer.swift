import SwiftUI

/// Playback owns only local presentation state; it never changes course progress or free access.
struct ThemeLessonPlayer: View {
    let lesson: ThemeLessonAnimation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var step = 0
    @State private var isPlaying = false
    @State private var hasStarted = false
    @State private var motionStartedAt = Date()
    @State private var pausedMotionTime: TimeInterval = 0

    private var canAnimate: Bool { isPlaying && !reduceMotion && scenePhase == .active }
    private var current: ThemeLessonAnimation.Step { lesson.steps[step] }
    private var identifier: String { "themeLesson.\(lesson.id)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Spacer(minLength: 0)
                Text("\(step + 1) / \(lesson.steps.count)").monospacedDigit()
                    .font(.caption).foregroundStyle(LessonPalette.teal)
                    .fixedSize()
            }

            Text(lesson.title).font(.title3.bold()).foregroundStyle(LessonPalette.ink)
                .accessibilityAddTraits(.isHeader)

            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !canAnimate)) { timeline in
                let elapsed = pausedMotionTime + (canAnimate ? timeline.date.timeIntervalSince(motionStartedAt) : 0)
                ThemeLessonSceneView(lesson: lesson, step: step,
                                     progress: reduceMotion ? 1 : min(1, max(0, elapsed) / 2.2),
                                     date: timeline.date, animated: canAnimate)
            }
            .frame(height: 242)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("ライムの仙人が案内する図。\(current.cue)")

            VStack(alignment: .leading, spacing: 8) {
                Text(current.title).font(.headline).foregroundStyle(LessonPalette.teal)
                Text(current.detail).font(.subheadline).lineSpacing(4).foregroundStyle(LessonPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("\(identifier).explanation")

            stepControls
            playbackControls

            if step == lesson.steps.count - 1 {
                Label(lesson.takeaway, systemImage: "lightbulb.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(LessonPalette.teal)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(LessonPalette.teal.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(LessonPalette.teal.opacity(0.16)))
        .onAppear {
            guard !hasStarted else { return }
            hasStarted = true
            motionStartedAt = Date()
            isPlaying = !reduceMotion
        }
        .onChange(of: reduceMotion) { reduced in
            if reduced { pause() }
        }
        .onChange(of: scenePhase) { phase in
            guard isPlaying else { return }
            if phase == .active { motionStartedAt = Date() }
            else { freezeMotion() }
        }
        .onDisappear { pause() }
        .task(id: canAnimate) {
            guard canAnimate else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 6_500_000_000) }
                catch { return }
                guard !Task.isCancelled, canAnimate else { return }
                guard step < lesson.steps.count - 1 else {
                    pause()
                    return
                }
                selectStep(step + 1)
            }
        }
    }

    private var stepControls: some View {
        HStack(spacing: 6) {
            ForEach(lesson.steps.indices, id: \.self) { index in
                Button {
                    pause()
                    selectStep(index)
                } label: {
                    VStack(spacing: 6) {
                        Capsule().fill(index <= step ? LessonPalette.teal : LessonPalette.teal.opacity(0.12))
                            .frame(height: 4)
                        Text(lesson.steps[index].label)
                            .font(.caption2.weight(index == step ? .bold : .medium))
                            .foregroundStyle(index == step ? LessonPalette.teal : LessonPalette.ink)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("ステップ\(index + 1)、\(lesson.steps[index].label)")
                .accessibilityAddTraits(index == step ? .isSelected : [])
                .accessibilityIdentifier("\(identifier).step.\(index)")
            }
        }
    }

    private var playbackControls: some View {
        HStack(spacing: 12) {
            if reduceMotion {
                Text("ステップを選んで読めます").font(.caption)
                    .foregroundStyle(LessonPalette.ink)
            } else {
                Button {
                    if isPlaying { pause() }
                    else {
                        if step == lesson.steps.count - 1 { selectStep(0) }
                        motionStartedAt = Date()
                        isPlaying = true
                    }
                } label: {
                    Label(isPlaying ? "一時停止" : step == lesson.steps.count - 1 ? "もう一度見る" : "再生する",
                          systemImage: isPlaying ? "pause.fill" : "play.fill")
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
                .accessibilityIdentifier("\(identifier).playback")
            }
            Spacer(minLength: 0)
            Button {
                pause()
                selectStep(step == lesson.steps.count - 1 ? 0 : step + 1)
            } label: {
                Label(step == lesson.steps.count - 1 ? "最初へ" : "次へ",
                      systemImage: step == lesson.steps.count - 1 ? "arrow.uturn.backward" : "arrow.right")
                    .font(.subheadline.bold()).frame(minHeight: 44)
            }
            .accessibilityIdentifier("\(identifier).next")
        }
        .buttonStyle(.plain).foregroundStyle(LessonPalette.teal)
    }

    private func selectStep(_ index: Int) {
        step = index
        motionStartedAt = Date()
        pausedMotionTime = isPlaying ? 0 : 2.2
    }

    private func freezeMotion() {
        pausedMotionTime = min(2.2, pausedMotionTime + Date().timeIntervalSince(motionStartedAt))
        motionStartedAt = Date()
    }

    private func pause() {
        if isPlaying { freezeMotion() }
        isPlaying = false
    }
}

/// The mascot always uses the app's real Otomo artwork; the diagram objects have no invented characters.
struct ThemeLessonSceneView: View {
    let lesson: ThemeLessonAnimation
    let step: Int
    let progress: Double
    let date: Date
    let animated: Bool

    private var breath: Double {
        animated ? sin(date.timeIntervalSinceReferenceDate * 2 * .pi / 2.8) : 0
    }
    private var sway: Double {
        animated ? sin(date.timeIntervalSinceReferenceDate * 2 * .pi / 4.8) : 0
    }
    private var lift: Double {
        animated ? (1 + sin(date.timeIntervalSinceReferenceDate * 2 * .pi / 3.2)) * 2 : 0
    }

    var body: some View {
        VStack(spacing: 4) {
            diagram.frame(height: 142).padding(.horizontal, 12).padding(.top, 12)
            HStack(spacing: 10) {
                ZStack(alignment: .bottom) {
                    Ellipse().fill(LessonPalette.teal.opacity(0.15)).frame(width: 52, height: 8)
                        .scaleEffect(x: 1 - lift * 0.025, y: 1)
                    Image("ReviewWhiteBeardMonster").resizable().interpolation(.high).scaledToFit()
                        .frame(width: 78, height: 78)
                        // A fine tinted edge separates the white fur from the pale scene.
                        .shadow(color: LessonPalette.teal.opacity(0.5), radius: 0, x: -0.6, y: 0)
                        .shadow(color: LessonPalette.teal.opacity(0.5), radius: 0, x: 0.6, y: 0)
                        .shadow(color: LessonPalette.teal.opacity(0.5), radius: 0, x: 0, y: -0.6)
                        .shadow(color: LessonPalette.teal.opacity(0.5), radius: 0, x: 0, y: 0.6)
                        .shadow(color: LessonPalette.teal.opacity(0.14), radius: 2, x: 0, y: 2)
                        .scaleEffect(x: 1 - breath * 0.012, y: 1 + breath * 0.02, anchor: .bottom)
                        .rotationEffect(.degrees(sway * 2), anchor: .bottom)
                        .offset(x: sway * 1.5, y: -lift)
                }
                ThemeLessonTypingText(line: lesson.steps[step].cue)
                    .id("\(lesson.id).\(step)")
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(LessonPalette.teal)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 12).padding(.bottom, 10)
        }
        .background(LinearGradient(colors: [LessonPalette.mint, LessonPalette.cream],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder private var diagram: some View {
        switch lesson.scene {
        case .memory: memory
        case .encryption: encryption
        case .signature: signature
        case .dns: dns
        case .ipv4: ipv4
        case .backup: backup
        case .phishing: phishing
        case .mfa: mfa
        case .breakeven: breakeven
        case .pdca: pdca
        }
    }

    private var memory: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                tile("memorychip", "RAM", step == 1 ? "電源OFF" : "作業場所", active: step < 2)
                    .overlay(alignment: .bottom) {
                        HStack(spacing: 3) {
                            ForEach(0..<3) { _ in
                                RoundedRectangle(cornerRadius: 2).fill(step < 2 ? .white : LessonPalette.teal)
                                    .frame(width: 10, height: 6)
                            }
                        }
                        .opacity(step == 1 ? 1 - progress : step == 0 ? progress : 0.3)
                        .offset(y: step == 0 ? (1 - progress) * -12 : 0)
                        .padding(.bottom, 4)
                    }
                tile("internaldrive", "ROM", "内容を保持", active: step == 2)
                tile("externaldrive", "SSD", "ファイル保存", active: step == 3)
            }
            Label(step == 1 ? "RAM：データが消える" : step == 2 ? "ROM：電源OFFでも残る" : step == 3 ? "SSD：保存したファイルが残る" : "RAMに作業データを広げる",
                  systemImage: step == 1 || step == 2 ? "power" : "doc.fill")
                .font(.system(size: 11, weight: .bold)).foregroundStyle(LessonPalette.teal)
        }
    }

    private var encryption: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                tile(step == 0 ? "key.fill" : "key.horizontal", step == 0 ? "共通鍵" : "受信者の公開鍵",
                     "暗号化", active: step < 2)
                transfer(symbol: step == 2 ? "lock.open.fill" : "lock.fill")
                tile("key.fill", step == 0 ? "同じ共通鍵" : "受信者の秘密鍵", "復号", active: step >= 2)
            }
            Text(step == 3 ? "同じ鍵 ／ 公開鍵と秘密鍵のペア" : step == 0 ? "送る側と受け取る側で、安全に共有" : "秘密鍵は本人が保管・他人に渡さない")
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(LessonPalette.teal)
        }
    }

    private var signature: some View {
        HStack(spacing: 6) {
            tile("doc.text", "文書", step == 3 ? "内容は読める" : "作成者は？", active: step == 0 || step == 3)
            VStack(spacing: 8) {
                Image(systemName: step > 1 ? "checkmark.seal.fill" : "signature")
                    .font(.system(size: 26)).foregroundStyle(LessonPalette.teal)
                    .scaleEffect(step == 1 ? 0.7 + 0.3 * progress : 1)
                Text(step < 2 ? "秘密鍵で署名" : "公開鍵で検証").font(.system(size: 9, weight: .bold))
            }
            .frame(maxWidth: .infinity)
            tile(step == 3 ? "eye" : "checkmark.shield", "確認", step == 3 ? "秘匿は暗号化" : "本人・改ざん", active: step >= 2)
        }
    }

    private var dns: some View {
        VStack(spacing: 8) {
            Text(step < 2 ? "example.jp → IPアドレスは？" : "example.jp → 192.0.2.1（例）")
                .font(.system(size: 11, weight: .bold)).foregroundStyle(LessonPalette.teal)
            HStack(spacing: 6) {
                tile("safari", "ブラウザ", step == 3 ? "接続する" : "問い合わせ", active: step == 0 || step == 2)
                tile("book.closed", "DNS", "名前解決", active: step == 1 || step == 2)
                tile("globe", "Webサイト", "接続先", active: step == 3)
            }
            GeometryReader { geometry in
                let width = geometry.size.width
                let start = step == 2 ? width / 2 : width / 6
                let end = step == 3 ? width * 5 / 6 : step == 2 ? width / 6 : width / 2
                ZStack(alignment: .leading) {
                    Capsule().fill(LessonPalette.teal.opacity(0.15)).frame(height: 2)
                    Image(systemName: step == 3 ? "paperplane.fill" : "envelope.fill")
                        .foregroundStyle(LessonPalette.teal)
                        .position(x: start + (end - start) * progress, y: 7)
                        .opacity(step == 0 ? 0 : 1)
                }
            }
            .frame(height: 14)
        }
    }

    private var ipv4: some View {
        VStack(spacing: 10) {
            if step == 1 {
                VStack(spacing: 5) {
                    addressLine("10.0.0.0/8", "10から始まる範囲")
                    addressLine("172.16.0.0/12", "172.16〜172.31")
                    addressLine("192.168.0.0/16", "192.168から始まる範囲")
                }
            } else {
                HStack(spacing: 3) {
                    ForEach(Array(["192", "168", "5", "10"].enumerated()), id: \.offset) { index, part in
                        Text(part).font(.system(size: 19, weight: .bold, design: .monospaced))
                            .padding(.vertical, 9).frame(maxWidth: .infinity)
                            .background(index < 3 && step >= 2 && progress >= Double(index + 1) / 4
                                        ? LessonPalette.teal.opacity(0.18) : .white,
                                        in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                Text(step == 0 ? "端末のIPアドレスの例" : "マスク：255.255.255.0")
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(LessonPalette.teal)
                if step == 3 {
                    addressLine("192.168.5.20", "○ 同じネットワーク")
                    addressLine("192.168.6.20", "× 別のネットワーク")
                } else if step == 2 {
                    Text("← ネットワーク部分 →    端末部分")
                        .font(.system(size: 10, weight: .bold)).foregroundStyle(LessonPalette.teal)
                }
            }
        }
    }

    private var backup: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                backupBox("フル", letters: ["A", "B", "C"], highlighted: step == 0 || step == 3)
                backupBox("1日目", letters: ["D"], highlighted: step >= 2)
                backupBox("2日目", letters: step == 1 ? ["D", "E"] : ["E"], highlighted: step > 0)
            }
            if step == 3 {
                HStack(spacing: 5) {
                    ForEach(Array(["A", "B", "C", "D", "E"].enumerated()), id: \.offset) { index, letter in
                        Text(letter).font(.system(size: 13, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity).padding(.vertical, 5)
                            .background(.white, in: RoundedRectangle(cornerRadius: 6))
                            .opacity(progress >= Double(index) / 5 ? 1 : 0.2)
                    }
                }
            } else {
                Text(step == 0 ? "対象データ全体を保存" : step == 1 ? "差分：フルから増えたD・E" : "増分：直前から増えた分だけ")
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(LessonPalette.teal)
            }
        }
    }

    private var phishing: some View {
        HStack(spacing: 8) {
            tile("envelope.badge", "メール", "今すぐ確認！", active: step == 0)
                .overlay(alignment: .topTrailing) {
                    if step >= 1 {
                        Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(LessonPalette.rose)
                    }
                }
            Image(systemName: step < 2 ? "hand.raised.fill" : "arrow.right")
                .font(.system(size: 19)).foregroundStyle(step < 2 ? LessonPalette.rose : LessonPalette.teal)
                .scaleEffect(step == 1 ? 0.8 + progress * 0.2 : 1)
            tile(step == 3 ? "lock.shield" : "app.badge.checkmark", step == 3 ? "HTTPS" : "公式アプリ",
                 step == 3 ? "本物の保証ではない" : "自分で開く", active: step >= 2)
        }
    }

    private var mfa: some View {
        VStack(spacing: 9) {
            HStack(spacing: 6) {
                tile("textformat.abc", "知識", "パスワード", active: step == 0 || step == 3)
                tile("iphone", "所持", "認証トークン", active: step == 1 || step == 3)
                tile("touchid", "生体", "指紋", active: step == 2)
            }
            if step == 3 {
                Text("○ 知識＋所持     × 知識＋知識")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(LessonPalette.teal)
                    .opacity(0.3 + 0.7 * progress)
            } else {
                Text("異なる種類を組み合わせるのがポイント！")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(LessonPalette.teal)
            }
        }
    }

    private var breakeven: some View {
        VStack(spacing: 8) {
            if step == 0 {
                HStack(spacing: 6) {
                    tile("storefront", "販売価格", "1,000円", active: true)
                    tile("shippingbox", "変動費／個", "600円", active: false)
                    tile("building.2", "固定費", "80,000円", active: false)
                }
            } else if step == 1 {
                Text("1,000円 − 600円").font(.system(size: 18, weight: .bold, design: .rounded))
                Image(systemName: "arrow.down").foregroundStyle(LessonPalette.teal)
                Text("限界利益 400円／個").font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(LessonPalette.teal).scaleEffect(0.85 + 0.15 * progress)
            } else {
                Text(step == 2 ? "200個：損益分岐点" : "201個：利益が出た！")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(LessonPalette.teal)
                moneyBar("売上", amount: step == 2 ? "200,000円" : "201,000円", fraction: 1, color: LessonPalette.teal)
                moneyBar("総費用", amount: step == 2 ? "200,000円" : "200,600円", fraction: step == 2 ? 1 : 200600.0 / 201000, color: LessonPalette.gold)
                Text(step == 2 ? "利益 0円" : "利益 400円")
                    .font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(LessonPalette.teal)
            }
        }
    }

    private var pdca: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(["Plan", "Do", "Check", "Act"].enumerated()), id: \.offset) { index, label in
                    VStack(spacing: 5) {
                        Image(systemName: ["pencil.and.outline", "play.fill", "chart.bar.xaxis", "arrow.triangle.2.circlepath"][index])
                            .font(.system(size: 21))
                        Text(label).font(.system(size: 11, weight: .bold))
                        Text(["計画", "実行", "評価", "改善"][index]).font(.system(size: 10))
                    }
                    .foregroundStyle(index == step ? .white : LessonPalette.teal)
                    .padding(.vertical, 10).frame(maxWidth: .infinity)
                    .background(index == step ? LessonPalette.teal : .white.opacity(0.8),
                                in: RoundedRectangle(cornerRadius: 12))
                    .scaleEffect(index == step ? 0.95 + progress * 0.05 : 0.94)
                }
            }
            Text(["待ち時間を5分 → 3分にする計画", "新しい注文手順を実行", "目標3分と、実績4分を比較", "手順を見直す → 次のPlanへ"][step])
                .font(.system(size: 11, weight: .bold)).foregroundStyle(LessonPalette.teal)
            Image(systemName: "arrow.uturn.backward").font(.system(size: 16)).foregroundStyle(LessonPalette.teal.opacity(0.5))
        }
    }

    private func tile(_ symbol: String, _ title: String, _ detail: String, active: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 23)).frame(height: 28)
            Text(title).font(.system(size: 11, weight: .bold)).multilineTextAlignment(.center)
            Text(detail).font(.system(size: 9, weight: .medium)).multilineTextAlignment(.center)
        }
        .foregroundStyle(active ? .white : LessonPalette.teal)
        .padding(.horizontal, 3).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 89)
        .background(active ? LessonPalette.teal : .white.opacity(0.88), in: RoundedRectangle(cornerRadius: 13))
        .scaleEffect(active ? 0.96 + 0.04 * progress : 1)
    }

    private func transfer(symbol: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 20))
                .offset(x: (progress - 0.5) * 12)
            Image(systemName: "arrow.right").font(.system(size: 12))
        }
        .foregroundStyle(LessonPalette.teal).frame(width: 28)
    }

    private func addressLine(_ address: String, _ detail: String) -> some View {
        HStack(spacing: 5) {
            Text(address).font(.system(size: 10, weight: .bold, design: .monospaced))
            Spacer(minLength: 0)
            Text(detail).font(.system(size: 9, weight: .medium))
        }
        .foregroundStyle(LessonPalette.teal).padding(.horizontal, 8).padding(.vertical, 5)
        .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 7))
    }

    private func backupBox(_ title: String, letters: [String], highlighted: Bool) -> some View {
        VStack(spacing: 7) {
            Label(title, systemImage: "externaldrive.fill").font(.system(size: 10, weight: .bold))
            Text(letters.joined(separator: " ")).font(.system(size: 17, weight: .bold, design: .rounded))
        }
        .foregroundStyle(highlighted ? .white : LessonPalette.teal)
        .padding(.vertical, 12).frame(maxWidth: .infinity)
        .background(highlighted ? LessonPalette.teal : .white.opacity(0.9), in: RoundedRectangle(cornerRadius: 11))
    }

    private func moneyBar(_ title: String, amount: String, fraction: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(title).frame(width: 34, alignment: .leading)
            GeometryReader { geometry in
                Capsule().fill(color.opacity(0.15))
                Capsule().fill(color).frame(width: geometry.size.width * fraction * progress)
            }
            .frame(height: 9)
            Text(amount).monospacedDigit().frame(width: 79, alignment: .trailing)
        }
        .font(.system(size: 10, weight: .bold)).foregroundStyle(LessonPalette.ink)
    }
}

/// Reserve the full line's layout so the bubble stays still as the sage speaks.
private struct ThemeLessonTypingText: View {
    let line: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var visibleCharacterCount = 0

    private var showsFullLine: Bool { reduceMotion || voiceOverEnabled }
    private var canType: Bool { !showsFullLine && scenePhase == .active }

    var body: some View {
        let count = showsFullLine ? line.count : visibleCharacterCount
        (Text(String(line.prefix(count)))
            + Text(String(line.dropFirst(count))).foregroundColor(.clear))
            .accessibilityLabel(line)
            .transaction { $0.animation = nil }
            .onTapGesture { visibleCharacterCount = line.count }
            .task(id: canType) {
                guard canType else { return }
                var delay: UInt64 = 35_000_000
                for character in line.dropFirst(visibleCharacterCount) {
                    do { try await Task.sleep(nanoseconds: delay) }
                    catch { return }
                    guard !Task.isCancelled, visibleCharacterCount < line.count else { return }
                    visibleCharacterCount += 1
                    delay = "、。！？!?…".contains(character) ? 140_000_000 : 35_000_000
                }
            }
    }
}

enum LessonPalette {
    static let ink = Color(red: 0.16, green: 0.25, blue: 0.29)
    static let teal = Color(red: 0.04, green: 0.43, blue: 0.38)
    static let mint = Color(red: 0.91, green: 0.97, blue: 0.95)
    static let cream = Color(red: 1, green: 0.97, blue: 0.89)
    static let rose = Color(red: 0.79, green: 0.22, blue: 0.33)
    static let gold = Color(red: 0.68, green: 0.45, blue: 0.09)
}
