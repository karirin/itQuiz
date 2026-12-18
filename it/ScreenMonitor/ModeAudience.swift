import SwiftUI

private struct AudienceHeader: View {
    let title: String
    let count: Int?
    let note: String

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.callout.weight(.medium))
                Text(count.map { "\($0.formatted())人" } ?? "集計待ち")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
            }.frame(minWidth: 135, alignment: .leading)
            Divider().overlay(.white.opacity(0.3)).frame(height: 42)
            Text(note).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white).padding(.horizontal, 22).padding(.vertical, 15)
        .background(LinearGradient(colors: [Color(red: 0.08, green: 0.23, blue: 0.32),
                                            Color(red: 0.03, green: 0.38, blue: 0.39)],
                                   startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct AudienceLine: View {
    let name: String
    let icon: String
    let detail: String
    let count: Int?
    let total: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(.teal).frame(width: 23)
            Text(name).fontWeight(.medium).frame(width: 140, alignment: .leading)
            Text(detail).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            Text(count.map { "\($0.formatted())人" } ?? "—").fontWeight(.semibold)
                .frame(width: 68, alignment: .trailing)
            if let count, total > 0 {
                ProgressView(value: Double(count), total: Double(total)).tint(.teal).frame(width: 110)
                Text((Double(count) / Double(total)).formatted(.percent.precision(.fractionLength(0...1))))
                    .frame(width: 62, alignment: .trailing)
            } else {
                Text("未計測").foregroundStyle(.secondary).frame(width: 184, alignment: .trailing)
            }
        }.monospacedDigit().padding(.horizontal, 16).frame(minHeight: 45)
    }
}

struct ModeAudienceView: View {
    let snapshot: ActivitySnapshot
    var body: some View {
        AudienceHeader(title: "期間内の利用者数", count: snapshot.total > 0 ? snapshot.total : nil,
                       note: "期間内に各モードを使った人数です。同じ人が一覧からバトルや結果に進んでも、そのモードでは1人です。")
        HStack {
            Text("モード・画面")
            Spacer()
            Text("利用者数と全体に占める割合")
        }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 10)
        ScrollView {
            VStack(spacing: 0) {
                ForEach(snapshot.modeRows) { row in
                    let waiting = snapshot.total == 0 || (row.screen.isBasics && snapshot.groups["basics"] == nil)
                    AudienceLine(name: row.id, icon: row.screen.label.icon, detail: row.detail,
                                 count: waiting ? nil : row.count, total: snapshot.total)
                    Divider()
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        Text("問題演習には初回の3問、復習、基礎の演習、ダンジョンやストーリーのバトルを含めません。")
            .font(.callout).foregroundStyle(.secondary).padding(.top, 12)
    }
}

struct BasicsAudienceView: View {
    let snapshot: ActivitySnapshot
    @State private var lessons = false
    private var users: Int? { snapshot.groups["basics"] }
    private let titles = [
        "コンピュータの基本機能", "セルフレジの仕組み", "CPUの仕組みと性能", "パソコンの性能の見方",
        "メモリの役割と種類", "メモリの増設とデータの保護", "データの保存と記録媒体", "写真の保存先の選び方",
        "キャッシュメモリの役割", "キャッシュのヒット率と写真編集", "入力装置と出力装置", "紙の注文票の読み取りと表示",
        "周辺機器の接続方法", "会議で使う機器のつなぎ方", "センサーと機器の働き", "自動で水をまく仕組み"
    ]

    var body: some View {
        AudienceHeader(title: "基礎の利用者数", count: users,
                       note: users == nil ? "この期間には対応版からの記録がありません。計測を始める前の人数は表示できません。" :
                        "基礎の問題演習を使った人は\(snapshot.groups["questions", default: 0])人です。通常の問題演習とは別に集計しています。")
        HStack {
            Picker("内訳", selection: $lessons) {
                Text("画面別").tag(false)
                Text("レッスン別").tag(true)
            }.labelsHidden().pickerStyle(.segmented).frame(width: 230)
            Spacer()
            if lessons {
                Text("取り組んだ人").frame(width: 110, alignment: .trailing)
                Text("クリアした人").frame(width: 110, alignment: .trailing)
            } else {
                Text("利用者数と基礎の利用者に占める割合")
            }
        }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 12)
        ScrollView {
            VStack(spacing: 0) {
                if lessons {
                    ForEach(titles.indices, id: \.self) { index in
                        HStack {
                            Text("\(index + 1)").foregroundStyle(.teal).fontWeight(.semibold).frame(width: 28)
                            Text(titles[index])
                            Spacer()
                            Text(people("lesson\(index + 1)")).frame(width: 110, alignment: .trailing)
                            Text(people("cleared\(index + 1)")).frame(width: 110, alignment: .trailing)
                        }.padding(.horizontal, 16).frame(height: 43).monospacedDigit()
                        Divider()
                    }
                } else {
                    ForEach(QuestScreen.allCases.filter(\.isBasics), id: \.self) { screen in
                        AudienceLine(name: String(screen.label.name.dropFirst(3)), icon: screen.label.icon,
                                     detail: "", count: users == nil ? nil : snapshot.screenCount(screen), total: users ?? 0)
                        Divider()
                    }
                }
            }
        }.id(lessons)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        Text(lessons ? "途中からの再開も含め、同じレッスンに何度取り組んでも1人として数えます。" :
             "各画面を開いた人数です。1人で複数の画面を使うと、それぞれに1人ずつ含まれます。")
            .font(.callout).foregroundStyle(.secondary).padding(.top, 12)
    }

    private func people(_ key: String) -> String {
        users == nil ? "—" : "\(snapshot.groups[key, default: 0].formatted())人"
    }
}
