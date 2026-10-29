#if DEBUG
import SwiftUI

/// Exercises the same views as the battle, including consecutive equal-damage hits.
struct QuizBattleEffectsPreview: View {
    @State private var attackImpact: QuizAttackImpact?
    @State private var damageSequence: Int?
    @State private var sequence = 0
    @State private var comboCount = 1
    @State private var paused = false
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.04, green: 0.15, blue: 0.23), Color(red: 0.12, green: 0.32, blue: 0.3)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 24) {
                Text("バトルエフェクト").font(.title2.bold())
                Text("斬撃 · 十字斬り · 衝撃波 · 雷 · 炎 · 氷")
                    .font(.caption)
                Picker("コンボ", selection: $comboCount) {
                    ForEach([1, 2, 5, 8, 12], id: \.self) { count in
                        Text("\(count)").tag(count)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("effects.combo")

                Text("正解するとモンスターに攻撃！")
                    .font(.headline)
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                QuizMonsterImpactView(imageName: "itTechnologyMonster1", width: 150,
                                      impact: attackImpact, isIdleEnabled: !paused,
                                      isMotionEnabled: !paused)
                    .overlay(alignment: .trailing) {
                        if comboCount >= 2 {
                            MonsterComboBadgeView(comboCount: comboCount,
                                                  multiplier: MonsterComboSystem.multiplier(for: comboCount),
                                                  isPulsing: attackImpact != nil)
                                .offset(x: 85)
                        }
                    }
                    .frame(height: 200)

                VStack(spacing: 10) {
                    healthRow("敵 HP", color: .green)
                    healthRow("自分 HP", color: .cyan)
                }
                .overlay {
                    if let damageSequence {
                        QuizPlayerDamageEffectView(sequence: damageSequence, damage: 20,
                                                   isMotionEnabled: !paused)
                            .offset(y: 15)
                    }
                }
                HStack(spacing: 16) {
                    Button("正解・攻撃") { attack() }
                        .accessibilityIdentifier("effects.attack")
                    Button("不正解・被ダメージ") { receiveDamage() }
                        .accessibilityIdentifier("effects.damage")
                }
                .buttonStyle(.borderedProminent)
                Text("視差効果を減らす: \(reducedMotion ? "オン" : "オフ")（iOSの設定に従います）")
                    .font(.caption)
                Toggle("一時停止", isOn: $paused)
                Spacer(minLength: 0)
            }
            .foregroundColor(.white)
            .padding(24)
        }
        .quizFinisherPresentation(impact: attackImpact, avatarName: "レッドドラゴン", isEnabled: !paused)
        .task {
            let finisherDemo = ProcessInfo.processInfo.arguments.contains("-FinisherAutoPlay")
            guard finisherDemo || ProcessInfo.processInfo.arguments.contains("-BattleEffectsAutoPlay") else { return }
            do {
                try await Task.sleep(nanoseconds: 800_000_000)
                for count in finisherDemo ? [7, 8, 9, 12, 13] : [1, 2, 5, 8, 12] {
                    comboCount = count
                    for _ in 0..<(finisherDemo ? 2 : QuizAttackStyle.allCases.count) {
                        attack()
                        try await Task.sleep(nanoseconds: UInt64((1.1 + (attackImpact?.hitDelay ?? 0)) * 1_000_000_000))
                    }
                }
                guard !finisherDemo else { return }
                for _ in 0..<6 {
                    receiveDamage()
                    try await Task.sleep(nanoseconds: 850_000_000)
                }
            } catch { }
        }
    }

    private func healthRow(_ label: String, color: Color) -> some View {
        HStack {
            Text(label).font(.caption.bold()).frame(width: 55)
            Capsule().fill(color.opacity(0.8)).frame(height: 16)
            Text("100/100").font(.caption.monospacedDigit())
        }
    }

    private func attack() {
        sequence += 1
        damageSequence = nil
        attackImpact = QuizAttackImpact(damage: 30, isBoosted: comboCount >= 2,
                                        sequence: sequence, comboCount: comboCount)
    }

    private func receiveDamage() {
        sequence += 1
        attackImpact = nil
        damageSequence = sequence
    }
}

struct QuizBattleEffectsPreview_Previews: PreviewProvider {
    static var previews: some View { QuizBattleEffectsPreview() }
}
#endif
