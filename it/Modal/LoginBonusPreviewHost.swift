#if DEBUG
import SwiftUI

/// 確認用: ログインボーナス画面のライムの動きを、切り替えて何度でも再生する。
/// 設定 → 開発者モード → 「ログインボーナス演出」から開く。
/// 起動引数 `-LoginBonusPreview -LoginBonusDay 50 -LoginBonusMotion charge` でも開ける。
/// 確認中は「前回の通常日の動き」の記録やコインの付与は行わない。
struct LoginBonusPreviewHost: View {
    var onClose: (() -> Void)? = nil

    private enum Choice: Hashable {
        case randomDaily
        case motion(LoginBonusLimeMotionID)
    }

    @State private var choice: Choice
    @State private var playing: LoginBonusLimeMotionID
    @State private var day: Int
    @State private var generation = 0
    @State private var isPresented = true
    @State private var showsPicker = false

    private static let titles: [LoginBonusLimeMotionID: String] = [
        .pop: "ぴょこっ", .stretch: "のびーっ", .flap: "みみパタパタ", .bow: "ぺこり", .squish: "ぺしゃん→ぽよん",
        .coinCatch: "コインキャッチ", .stomp: "スタンプジャンプ", .twirl: "くるりんバンザイ", .triple: "ぴょんぴょんぴょーん",
        .groove: "ごきげんステップ", .charge: "ためて…ドーン！", .crown: "王冠セレモニー",
    ]
    private static let milestones: [(day: Int, id: LoginBonusLimeMotionID)] = [
        (5, .stomp), (10, .twirl), (20, .triple), (30, .groove), (50, .charge), (100, .crown),
    ]
    private static let dailyDay = 3

    init(onClose: (() -> Void)? = nil) {
        self.onClose = onClose
        let arguments = ProcessInfo.processInfo.arguments
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1]
        }
        let startDay = value(after: "-LoginBonusDay").flatMap(Int.init) ?? Self.dailyDay
        let fixed = value(after: "-LoginBonusMotion").flatMap(LoginBonusLimeMotionID.init(rawValue:))
        var generator = SystemRandomNumberGenerator()
        let first = fixed ?? LoginBonusLimeMotionID.forLogin(day: startDay, previousDaily: nil, using: &generator)
        _choice = State(initialValue: fixed.map { .motion($0) } ?? .randomDaily)
        _playing = State(initialValue: first)
        _day = State(initialValue: startDay)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: "FFF8E9").ignoresSafeArea()
            LoginBonusModernView(isPresented: $isPresented, loginCount: day,
                                 currentBonus: LoginBonusConfig.coinAmount(for: day), authManager: AuthManager.shared,
                                 motionOverride: playing, staysOpenAfterCollect: true)
                .id(generation)
            controls
        }
        .sheet(isPresented: $showsPicker) { picker }
    }

    private var controls: some View {
        HStack(alignment: .top, spacing: 8) {
            if let onClose {
                roundButton("xmark", label: "閉じる", action: onClose)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 8) {
                    roundButton("arrow.counterclockwise", label: "もう一度再生") { replay() }
                    Button { showsPicker = true } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color(hex: "FFBF38")))
                            .overlay(Circle().stroke(Color(hex: "3B3226"), lineWidth: 2))
                    }
                    .accessibilityLabel("動きを選ぶ")
                    .accessibilityIdentifier("loginBonusPreview.choose")
                }
                Text("\(Self.titles[playing] ?? "")・\(day)日目")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.85)))
            }
        }
        .foregroundColor(Color(hex: "3B3226"))
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private func roundButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white))
                .overlay(Circle().stroke(Color(hex: "3B3226"), lineWidth: 2))
        }
        .accessibilityLabel(label)
    }

    private var picker: some View {
        NavigationView {
            List {
                Section {
                    row(.randomDaily, title: "ランダム（毎回変わる）", detail: "本番と同じく5種類から、直前と違う動き")
                    ForEach(LoginBonusLimeMotionID.daily, id: \.self) { id in
                        row(.motion(id), title: Self.titles[id] ?? id.rawValue, detail: "\(Self.dailyDay)日目の例")
                    }
                } header: {
                    Text("通常日")
                } footer: {
                    Text("「受け取る」を押すと、コインキャッチを再生します。")
                }
                Section("節目") {
                    ForEach(Self.milestones, id: \.day) { milestone in
                        row(.motion(milestone.id), title: Self.titles[milestone.id] ?? milestone.id.rawValue,
                            detail: "\(milestone.day)日目")
                    }
                }
            }
            .navigationTitle("動きを選ぶ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("閉じる") { showsPicker = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ value: Choice, title: String, detail: String) -> some View {
        Button {
            choice = value
            showsPicker = false
            replay()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundColor(.primary)
                    Text(detail).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if choice == value { Image(systemName: "checkmark").foregroundColor(.accentColor) }
            }
        }
    }

    private func replay() {
        switch choice {
        case .randomDaily:
            var generator = SystemRandomNumberGenerator()
            day = Self.dailyDay
            playing = LoginBonusLimeMotionID.forLogin(day: day, previousDaily: playing, using: &generator)
        case .motion(let id):
            playing = id
            day = Self.milestones.first { $0.id == id }?.day ?? Self.dailyDay
        }
        isPresented = true
        generation += 1
    }
}

/// 設定 → 開発者モードに置く入口。
struct DebugLoginBonusPreviewSettings: View {
    @State private var isPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("ログインボーナス演出", systemImage: "sparkles")
                .font(.system(size: 16, weight: .semibold))
            Text("ライムの動き（通常日5種・節目6種・受け取り）を切り替えて、何度でも再生できます。")
                .font(.subheadline).foregroundStyle(.secondary)
            Button {
                isPresented = true
            } label: {
                Label("演出を確認", systemImage: "play.circle")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("settings.debug.loginBonusPreview")
            Text("確認中はコインの付与や、ログイン記録の保存を行いません。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .fullScreenCover(isPresented: $isPresented) {
            LoginBonusPreviewHost(onClose: { isPresented = false })
        }
    }
}
#endif
