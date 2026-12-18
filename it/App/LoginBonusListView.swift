//
//  LoginBonusListView.swift
//  it
//
//  ログインボーナスの報酬一覧（冒険手帳デザイン。LoginBonusModernView とそろえる）
//

import SwiftUI

private enum NotebookPalette {
    static let paper = Color(hex: "FFF8E9")
    static let card = Color(hex: "FFFDF5")
    static let ink = Color(hex: "3B3226")
    static let inkSub = Color(hex: "806D4E")
    static let line = Color(hex: "E3D6BC")
    static let tape = Color(hex: "EFCF90")
    static let yellow = Color(hex: "FFBF38")
    static let todayFill = Color(hex: "FFF3CF")
    static let stamp = Color(hex: "D9483B")
    static let done = Color(hex: "608869")
    static let doneFill = Color(hex: "E8EDDA")
    static let lockedFill = Color(hex: "F4ECDC")
    static let locked = Color(hex: "B3A68E")
}

struct LoginBonusListView: View {
    let currentDay: Int
    @Environment(\.dismiss) private var dismiss
    @State private var selectedRewardDay: RewardDay? = nil

    private var totalAllCoins: Int { LoginBonusConfig.totalCoins(upTo: LoginBonusConfig.maxDay) }
    private var totalEarnedCoins: Int { LoginBonusConfig.totalCoins(upTo: currentDay) }
    private var progress: Double { min(1, Double(currentDay) / Double(LoginBonusConfig.maxDay)) }

    // 50日区切りのセクション
    private var sections: [RewardSection] {
        stride(from: 1, through: LoginBonusConfig.maxDay, by: 50).enumerated().map { index, start in
            let end = min(start + 49, LoginBonusConfig.maxDay)
            let days = (start...end).map { day in
                RewardDay(day: day, coins: LoginBonusConfig.coinAmount(for: day), itemRewards: LoginBonusConfig.itemRewards(for: day),
                          milestone: LoginBonusConfig.milestoneRank(day: day), isCollected: day < currentDay, isToday: day == currentDay)
            }
            return RewardSection(id: index, title: "\(start)〜\(end)日目", days: days, sectionTotal: days.reduce(0) { $0 + $1.coins })
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        summaryCard
                            .padding(.horizontal, 20)
                            .padding(.top, 14)
                            .padding(.bottom, 18)
                        ForEach(sections) { section in
                            Section {
                                VStack(spacing: 0) {
                                    ForEach(section.days) { day in
                                        RewardRowView(day: day) {
                                            guard !day.itemRewards.isEmpty else { return }
                                            selectedRewardDay = day
                                        }
                                        .id(day.day)
                                        if day.day != section.days.last?.day {
                                            DashedDivider().padding(.leading, 66)
                                        }
                                    }
                                }
                                .background(RoundedRectangle(cornerRadius: 14).fill(NotebookPalette.card))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(NotebookPalette.ink, lineWidth: 2))
                                .padding(.horizontal, 20)
                                .padding(.bottom, 18)
                            } header: {
                                sectionHeader(section)
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        withAnimation { proxy.scrollTo(currentDay, anchor: .center) }
                    }
                }
            }
        }
        .background(NotebookPalette.paper.ignoresSafeArea())
        .sheet(item: $selectedRewardDay) { day in
            LoginBonusRewardDetailModal(day: day)
        }
        .preferredColorScheme(.light)
    }

    // MARK: - ヘッダー

    private var header: some View {
        ZStack {
            Text("報酬一覧")
                .font(.system(size: 19, weight: .black, design: .rounded))
                .foregroundColor(NotebookPalette.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Spacer()
                NotebookCloseButton { dismiss() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(NotebookPalette.paper)
        .overlay(alignment: .bottom) { Rectangle().fill(NotebookPalette.ink).frame(height: 2) }
    }

    // MARK: - まとめ

    private var summaryCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                summaryItem(title: "今", value: "\(currentDay)", unit: "日目", emphasis: true)
                summaryDivider
                summaryItem(title: "受け取ったコイン", value: formatNumber(totalEarnedCoins), unit: "", emphasis: false)
                summaryDivider
                summaryItem(title: "全\(LoginBonusConfig.maxDay)日の合計", value: formatNumber(totalAllCoins), unit: "", emphasis: false)
            }
            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(NotebookPalette.lockedFill)
                        Capsule().fill(NotebookPalette.yellow)
                            .frame(width: max(14, geo.size.width * progress))
                    }
                    .overlay(Capsule().stroke(NotebookPalette.ink, lineWidth: 2))
                }
                .frame(height: 14)
                Text("\(LoginBonusConfig.maxDay)日中 \(currentDay)日（\(Int(progress * 100))%）")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(NotebookPalette.inkSub)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(LoginBonusConfig.maxDay)日中\(currentDay)日目")
        }
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: 14).fill(NotebookPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(NotebookPalette.ink, lineWidth: 2))
        .overlay(alignment: .top) {
            HStack {
                tape(-12)
                Spacer()
                tape(12)
            }
            .padding(.horizontal, 22)
            .offset(y: -5)
            .accessibilityHidden(true)
        }
    }

    private func summaryItem(title: String, value: String, unit: String, emphasis: Bool) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(NotebookPalette.inkSub)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.system(size: emphasis ? 22 : 17, weight: .black, design: .rounded))
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit).font(.system(size: 12, weight: .bold, design: .rounded))
                }
            }
            .foregroundColor(NotebookPalette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var summaryDivider: some View {
        Rectangle().fill(NotebookPalette.line).frame(width: 1.5, height: 36)
    }

    private func tape(_ degrees: Double) -> some View {
        Rectangle().fill(NotebookPalette.tape.opacity(0.85)).frame(width: 22, height: 9).rotationEffect(.degrees(degrees))
    }

    // MARK: - セクション見出し

    private func sectionHeader(_ section: RewardSection) -> some View {
        HStack {
            Text(section.title)
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundColor(NotebookPalette.paper)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(NotebookPalette.ink))
            Spacer()
            Text("合計 \(formatNumber(section.sectionTotal))コイン")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(NotebookPalette.inkSub)
                .monospacedDigit()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(NotebookPalette.paper)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func formatNumber(_ n: Int) -> String { n.formatted() }
}

// MARK: - Data Models
struct RewardSection: Identifiable {
    let id: Int
    let title: String
    let days: [RewardDay]
    let sectionTotal: Int
}

struct RewardDay: Identifiable {
    var id: Int { day }
    let day: Int
    let coins: Int
    let itemRewards: [InventoryReward]
    let milestone: LoginBonusConfig.MilestoneRank
    let isCollected: Bool
    let isToday: Bool
}

// MARK: - 行

struct RewardRowView: View {
    let day: RewardDay
    var onTap: (() -> Void)? = nil

    private var isInteractive: Bool { !day.itemRewards.isEmpty && onTap != nil }

    var body: some View {
        HStack(spacing: 12) {
            LoginBonusDayStamp(day: day)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(day.isToday ? "今日・\(day.day)日目" : "\(day.day)日目")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundColor(NotebookPalette.ink)
                    LoginBonusMilestoneBadge(milestone: day.milestone)
                }
                if !day.itemRewards.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(day.itemRewards.prefix(3).enumerated()), id: \.offset) { entry in
                            HStack(spacing: 3) {
                                InventoryItemArtworkView(type: entry.element.type, width: 18, height: 18, cornerRadius: 4)
                                Text("×\(entry.element.amount)")
                            }
                        }
                        if day.itemRewards.count > 3 {
                            Text("+\(day.itemRewards.count - 3)種")
                        }
                    }
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(NotebookPalette.inkSub)
                }
            }
            Spacer(minLength: 6)
            HStack(spacing: 5) {
                NotebookCoin(size: 18)
                Text(day.coins.formatted())
                    .font(.system(size: day.milestone == .none ? 15 : 17, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(day.milestone == .none ? NotebookPalette.ink : NotebookPalette.stamp)
            }
            if isInteractive {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(NotebookPalette.inkSub)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(day.isToday ? NotebookPalette.todayFill : Color.clear)
        .opacity(day.isCollected ? 0.72 : 1)
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isInteractive ? .isButton : [])
        .accessibilityHint(isInteractive ? "受け取れるアイテムを表示します" : "")
    }
}

/// ログイン画面のスタンプ欄と同じ見た目の丸。
private struct LoginBonusDayStamp: View {
    let day: RewardDay

    var body: some View {
        ZStack {
            if day.isCollected {
                Circle().fill(NotebookPalette.doneFill).overlay(Circle().stroke(NotebookPalette.done, lineWidth: 2))
                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundColor(NotebookPalette.done)
            } else if day.isToday {
                Circle().fill(Color(hex: "FFF1E8")).overlay(Circle().stroke(NotebookPalette.stamp, lineWidth: 2.5))
                Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundColor(NotebookPalette.stamp)
            } else {
                Circle().fill(NotebookPalette.lockedFill)
                    .overlay(Circle().stroke(NotebookPalette.locked, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])))
                Image(systemName: day.milestone == .none ? "lock.fill" : icon)
                    .font(.system(size: day.milestone == .none ? 12 : 14, weight: .bold))
                    .foregroundColor(NotebookPalette.locked)
            }
        }
        .frame(width: 40, height: 40)
        .rotationEffect(.degrees(day.isCollected || day.isToday ? -10 : 0))
        .accessibilityHidden(true)
    }

    private var icon: String {
        switch day.milestone {
        case .ultra: return "crown.fill"
        case .super_: return "diamond.fill"
        default: return "star.fill"
        }
    }
}

/// 節目の日のボーナス表示（ログイン画面の報酬カードと同じ赤い札）。
private struct LoginBonusMilestoneBadge: View {
    let milestone: LoginBonusConfig.MilestoneRank

    var body: some View {
        if let text {
            Text(text)
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundColor(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(NotebookPalette.stamp))
                .overlay(Capsule().stroke(NotebookPalette.ink, lineWidth: 1.5))
        }
    }

    private var text: String? {
        switch milestone {
        case .ultra: return "×5"
        case .super_: return "×3"
        case .normal: return "×2"
        case .none: return nil
        }
    }
}

private struct NotebookCoin: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(hex: "FFEAA1"), Color(hex: "F2B42F")], center: UnitPoint(x: 0.35, y: 0.3),
                                 startRadius: 0, endRadius: size * 0.65))
            .frame(width: size, height: size)
            .overlay(Circle().stroke(NotebookPalette.ink, lineWidth: 1.5))
            .overlay(Text("C").font(.system(size: size * 0.5, weight: .black, design: .rounded)).foregroundColor(Color(hex: "8F5F0C")))
            .accessibilityHidden(true)
    }
}

private struct NotebookCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("閉じる")
                .font(.system(size: 14, weight: .black, design: .rounded))
                .foregroundColor(NotebookPalette.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(Capsule().fill(Color.white))
                .overlay(Capsule().stroke(NotebookPalette.ink, lineWidth: 2))
        }
    }
}

private struct DashedDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(height: 1)
            .overlay(Line().stroke(NotebookPalette.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
            .accessibilityHidden(true)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

// MARK: - 報酬の詳細

struct LoginBonusRewardDetailModal: View {
    let day: RewardDay
    @Environment(\.dismiss) private var dismiss

    private var milestoneText: String? {
        switch day.milestone {
        case .ultra: return "100日ボーナス ×5"
        case .super_: return "50日ボーナス ×3"
        case .normal: return "5日ボーナス ×2"
        case .none: return nil
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Spacer()
                NotebookCloseButton { dismiss() }
            }
            VStack(spacing: 8) {
                Text("\(day.day)日目の報酬")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundColor(NotebookPalette.ink)
                    .accessibilityAddTraits(.isHeader)
                if let milestoneText {
                    Text(milestoneText)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(NotebookPalette.stamp))
                        .overlay(Capsule().stroke(NotebookPalette.ink, lineWidth: 2))
                        .rotationEffect(.degrees(-4))
                }
            }
            VStack(spacing: 0) {
                detailRow(icon: AnyView(NotebookCoin(size: 36)), title: "コイン", value: day.coins.formatted())
                ForEach(Array(day.itemRewards.enumerated()), id: \.offset) { entry in
                    DashedDivider().padding(.leading, 64)
                    detailRow(icon: AnyView(InventoryItemArtworkView(type: entry.element.type, width: 38, height: 38, cornerRadius: 10)),
                              title: entry.element.type.displayName, value: "×\(entry.element.amount)")
                }
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(NotebookPalette.card))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(NotebookPalette.ink, lineWidth: 2))
            Text(day.isCollected ? "この日の報酬は受け取り済みです。" : "この日にログインすると受け取れます。")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(NotebookPalette.inkSub)
            Spacer()
        }
        .padding(20)
        .background(NotebookPalette.paper.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.light)
    }

    private func detailRow(icon: AnyView, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            icon.frame(width: 40)
            Text(title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(NotebookPalette.ink)
            Spacer()
            Text(value)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundColor(NotebookPalette.ink)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Preview
struct LoginBonusListView_Previews: PreviewProvider {
    static var previews: some View {
        LoginBonusListView(currentDay: 23)
    }
}
