import SwiftUI

/// ホームH-1の上部に表示するプレイヤーとオトモの値。
struct HomeH1Status: Equatable {
    var userName: String
    var level: Int
    var coins: Int
    var otomoName: String
    var hp: Int
    var attack: Int
    var canRegisterName = false
    var otomoLevel: Int? = nil
}

/// 1行のヘッダー：Lv・名前のカプセル、コイン、お知らせベル。
struct HomeH1Header: View {
    let status: HomeH1Status
    let registerName: () -> Void
    let showUpdates: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            profileCapsule
            coinCapsule
            AppUpdateBellButton(action: showUpdates)
        }
    }

    /// 名前が未登録のときは、カプセル全体を名前登録のボタンにする（44pt以上を確保）。
    @ViewBuilder
    private var profileCapsule: some View {
        if status.canRegisterName {
            Button(action: registerName) { profileContent }
                .buttonStyle(PressedEffectStyle())
                .accessibilityLabel("名前を登録、レベル\(status.level)")
                .accessibilityHint("ユーザー名を登録します")
        } else {
            profileContent
        }
    }

    private var profileContent: some View {
        HStack(spacing: 8) {
            Text("Lv\(status.level)")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .frame(minHeight: 26)
                .background(HomeH1Palette.experienceFill, in: Capsule())

            nameView
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(HomeH1Palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(HomeH1Palette.ink, lineWidth: 2))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("レベル\(status.level)")
    }

    @ViewBuilder
    private var nameView: some View {
        if status.canRegisterName {
            Label("名前を登録", systemImage: "pencil")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(HomeH1Palette.badge)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } else {
            Text(status.userName.isEmpty ? "プレイヤー" : status.userName)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(HomeH1Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var coinCapsule: some View {
        HStack(spacing: 4) {
            Image(systemName: "dollarsign.circle.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(HomeH1Palette.primaryButton)
            Text(AuthManager.coinBalanceText(status.coins))
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeH1Palette.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(HomeH1Palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(HomeH1Palette.ink, lineWidth: 2))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("コイン\(AuthManager.coinBalanceText(status.coins))")
    }
}

/// オトモ名・HP・攻撃のチップ（左寄せ）。
struct HomeH1OtomoStatusRow: View {
    let status: HomeH1Status

    var body: some View {
        let name = status.otomoName.isEmpty ? "オトモ" : status.otomoName
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(name)
                    .font(.system(size: 13, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let level = status.otomoLevel {
                    Text("Lv.\(level)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .fixedSize()
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 28)
            .background(HomeH1Palette.ink, in: Capsule())

            statChip(symbol: "heart.fill", value: status.hp, color: HomeH1Palette.hp)
            statChip(symbol: "sword", value: status.attack, color: HomeH1Palette.attack)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)\(status.otomoLevel.map { "、レベル\($0)" } ?? "")、HP\(status.hp)、攻撃\(status.attack)")
    }

    private func statChip(symbol: String, value: Int, color: Color) -> some View {
        HStack(spacing: 3) {
            if symbol == "sword" {
                // Custom blade keeps attack distinct from the lesson stamina bolt.
                Color.clear
                    .frame(width: 14, height: 14)
                    .overlay {
                        Path { path in
                            path.move(to: CGPoint(x: 2, y: 12))
                            path.addLine(to: CGPoint(x: 11, y: 3))
                            path.move(to: CGPoint(x: 3, y: 7))
                            path.addLine(to: CGPoint(x: 7, y: 11))
                            path.move(to: CGPoint(x: 6, y: 7))
                            path.addLine(to: CGPoint(x: 9, y: 3))
                            path.addLine(to: CGPoint(x: 12, y: 2))
                            path.addLine(to: CGPoint(x: 11, y: 5))
                            path.addLine(to: CGPoint(x: 7, y: 8))
                        }
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
            }
            Text("\(value)")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeH1Palette.ink)
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .frame(minHeight: 28)
        .background(HomeH1Palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(HomeH1Palette.ink.opacity(0.25), lineWidth: 1))
    }
}
