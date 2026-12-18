import SwiftUI

struct Dashboard: View {
    @Binding var period: ActivityPeriod
    @Binding var source: UsageSource
    private var analytics: Bool { !live && source == .analytics }
    private var live: Bool { period == .live }
    let snapshot: ActivitySnapshot?
    let error: String?
    let loading: Bool
    let refresh: () -> Void
    @State private var search = ""
    @State private var occupiedOnly = false
    @State private var showHelp = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("ITクエスト").font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    Text(live ? "現在の利用状況" : source == .modes ? "モード別の利用者数" : source == .basics ? "基礎から学ぶの利用状況" : analytics ? "画面と操作の利用状況" : "画面別の利用状況").font(.title2.bold())
                }
                Spacer()
                if let snapshot {
                    HStack(spacing: 6) {
                        Circle().fill(.green).frame(width: 7, height: 7)
                        Text("自動更新中")
                        Text(snapshot.updated, format: .dateTime.hour().minute().second())
                            .monospacedDigit().foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
                Button(action: refresh) {
                    Image(systemName: "arrow.clockwise").frame(width: 22, height: 20)
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(loading)
                .help("今すぐ更新")
                Button { showHelp.toggle() } label: {
                    Image(systemName: "info.circle").font(.title3)
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help("集計方法を確認")
                .popover(isPresented: $showHelp, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("人数の数え方").font(.headline)
                        Text("直近7日と直近30日は日本時間で今日を含みます。")
                        Text("画面と操作の実績は、Google Analyticsで記録したiOS版の利用者数です。複数の端末で利用すると別の人として数える場合があります。動画などの機能は計測開始以降の実績です。")
                        Text("モード別と画面別は2026年12月17日から集計しています。Google Analyticsとは計測方法や対象が異なります。")
                        Text("期間内に同じ画面を何度開いても1人です。複数の画面を使った場合は各画面に1人ずつ数えます。利用率の合計は100%を超えることがあります。")
                        Text("iOS版10.41（25）以降で、画面の利用状況を送信しているアカウントが対象です。")
                        Text("「現在」では、同じアカウントの端末が複数あるときは、最後に更新された画面に1人として数えます。")
                        Text("アプリを閉じると「現在」の人数から外れます。通信が途切れた場合も、最後の更新から60秒で対象外になります。")
                        Text("一部の詳細画面やポップアップは、元の画面に含めます。")
                    }
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    .frame(width: 300).padding(20)
                }
            }
            .padding(.bottom, 17)
            HStack(spacing: 12) {
                Picker("集計期間", selection: $period) {
                    ForEach(ActivityPeriod.allCases, id: \.self) { value in
                        Text(value.rawValue).tag(value)
                    }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 278)
                Spacer(minLength: 0)
                if live {
                    Text("現在表示中の画面").font(.callout).foregroundStyle(.secondary)
                } else {
                    Picker("集計の種類", selection: $source) {
                        ForEach(UsageSource.allCases, id: \.self) { value in
                            Text(value.rawValue).tag(value)
                        }
                    }.labelsHidden().pickerStyle(.segmented).frame(minWidth: 410)
                }
            }.padding(.bottom, 8)
            if let snapshot {
                if !live {
                    Text(analytics ? "Google Analyticsで計測したiOS版の利用者数です。今日の実績は反映に時間がかかります。" : snapshot.coverage)
                        .font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 9)
                }
                if !live && source == .modes {
                    ModeAudienceView(snapshot: snapshot)
                } else if !live && source == .basics {
                    BasicsAudienceView(snapshot: snapshot)
                } else if analytics && snapshot.total == 0 {
                    Spacer()
                    Text("この期間の利用実績はまだ届いていません").font(.title3.bold())
                    Text("集計期間を切り替えると以前の実績を確認できます。")
                        .foregroundStyle(.secondary).padding(.top, 10)
                    Spacer()
                } else if !live && !analytics && snapshot.total == 0 {
                    Spacer()
                    Image(systemName: "chart.bar").font(.largeTitle).foregroundStyle(.teal)
                    Text("この期間の画面別の記録はまだありません").font(.title3.bold()).padding(.top, 12)
                    Text("画面別の集計は12月17日からです。以前の利用実績は別の集計で確認できます。")
                        .foregroundStyle(.secondary).padding(.vertical, 10)
                    Button("画面と操作の実績を見る") { source = .analytics }
                    Spacer()
                } else {
                    summary(snapshot)
                    controls
                    table(snapshot)
                }
            } else if let error {
                Spacer()
                Image(systemName: "exclamationmark.icloud").font(.system(size: 40)).foregroundStyle(.orange)
                Text("利用状況を取得できません").font(.title3.bold()).padding(.top, 12)
                Text(error).foregroundStyle(.secondary).padding(.vertical, 10)
                Button("再接続", action: refresh).disabled(loading)
                Text("30秒後に自動で再試行します").font(.caption).foregroundStyle(.secondary).padding(.top, 10)
                Spacer()
            } else {
                Spacer()
                ProgressView("利用状況を取得中")
                Spacer()
            }
        }
        .padding(.horizontal, 26).padding(.top, 16).padding(.bottom, 18)
        .frame(minWidth: 770, minHeight: 610)
        .onChange(of: analytics) { search = "" }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func summary(_ snapshot: ActivitySnapshot) -> some View {
        HStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Label(analytics ? "アプリ利用者数" : live ? "利用中の人数" : "利用者数", systemImage: "person.2.fill").font(.callout.weight(.medium))
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(snapshot.total.formatted()).font(.system(size: 38, weight: .bold, design: .rounded))
                    Text("人").font(.headline)
                }
            }.frame(minWidth: 115, alignment: .leading)
            Rectangle().fill(.white.opacity(0.26)).frame(width: 1, height: 55)
            VStack(alignment: .leading, spacing: 6) {
                Label(analytics ? "利用のある項目" : live ? "利用中の画面" : "使われた画面", systemImage: "rectangle.stack").font(.callout.weight(.medium))
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(snapshot.occupied.formatted()).font(.system(size: 38, weight: .bold, design: .rounded))
                    if !analytics { Text("/ \(snapshot.rows.count)").font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.8)) }
                }
            }.frame(minWidth: 115, alignment: .leading)
            Rectangle().fill(.white.opacity(0.26)).frame(width: 1, height: 55)
            VStack(alignment: .leading, spacing: 9) {
                if let top = snapshot.rows.first, top.count > 0 {
                    Text(analytics ? "最も利用者が多い項目" : "最も利用者が多い画面").font(.callout.weight(.medium))
                    let tied = snapshot.rows.prefix { $0.count == top.count }.count - 1
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(top.name).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.75)
                        if tied > 0 { Text(analytics ? "ほか\(tied)項目" : "ほか\(tied)画面").font(.caption) }
                        Spacer(minLength: 0)
                        Text("\(top.count)人").font(.headline).fixedSize()
                    }
                } else {
                    Text(live ? "現在、利用中の画面はありません" : "この期間の利用記録はありません").font(.headline)
                    Text(live ? "集計期間を選ぶと過去の利用状況を確認できます" : "画面を開くと自動で集計されます").font(.callout).foregroundStyle(.white.opacity(0.84))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .monospacedDigit().foregroundStyle(.white)
        .padding(.horizontal, 24).padding(.vertical, 20)
        .background(LinearGradient(colors: [Color(red: 0.08, green: 0.23, blue: 0.32),
                                            Color(red: 0.03, green: 0.38, blue: 0.39)],
                                   startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if analytics {
                Text("記録のある項目を利用者数順に表示").font(.callout).foregroundStyle(.secondary)
            } else {
                Picker("表示対象", selection: $occupiedOnly) {
                    Text("すべて").tag(false)
                    Text(live ? "利用中のみ" : "利用あり").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 194)
            }
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(analytics ? "画面や操作を検索" : "画面名で検索", text: $search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("検索を解除")
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6).frame(width: 204)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
        }.padding(.vertical, 17)
    }

    private func table(_ snapshot: ActivitySnapshot) -> some View {
        let rows = snapshot.matching(search: search, occupiedOnly: analytics || occupiedOnly)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 22) {
                    Text(analytics ? "画面・操作" : "画面名").frame(width: 236, alignment: .leading)
                    Text("人数 ↓").frame(width: 66, alignment: .trailing)
                    Text(live ? "全体に占める割合" : "利用率（期間内の全利用者に占める割合）").frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                .padding(.horizontal, 18).padding(.vertical, 11)
                Divider()
                if rows.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: search.isEmpty ? "rectangle.stack" : "magnifyingglass")
                            .font(.title)
                        Text(search.isEmpty ? "該当する利用記録はありません" : "一致する画面がありません")
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { row in
                                ActivityRow(row: row, total: snapshot.total)
                                if row.id != rows.last?.id { Divider().padding(.leading, 58) }
                            }
                        }
                    }.id(occupiedOnly)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(.quaternary, lineWidth: 1))
            HStack {
                Text(analytics ? "\(rows.count)項目を表示" : "\(rows.count)画面を表示")
                Spacer()
                Text(analytics ? "同じ項目を何度使っても1人として集計　·　5分ごとに更新" : live ? "送信中のアカウントのみ　·　5秒ごとに更新" : "同じ人が複数の画面を使うと各画面に1人ずつ数えます　·　30秒ごとに更新")
            }.font(.callout).foregroundStyle(.secondary).padding(.top, 12)
        }
    }
}

private struct ActivityRow: View {
    let row: ScreenRow
    let total: Int
    private var fraction: Double { total == 0 ? 0 : Double(row.count) / Double(total) }

    var body: some View {
        HStack(spacing: 22) {
            HStack(spacing: 12) {
                Image(systemName: row.icon)
                    .font(.body.weight(.medium)).frame(width: 28, height: 28)
                    .foregroundStyle(row.count == 0 ? Color.secondary : .teal)
                    .background((row.count == 0 ? Color.gray : .teal).opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 8))
                Text(row.name).fontWeight(row.count == 0 ? .regular : .semibold).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(width: 236, alignment: .leading)
            Text("\(row.count)人").fontWeight(.semibold).frame(width: 66, alignment: .trailing)
            HStack(spacing: 12) {
                GeometryReader { geo in
                    Capsule().fill(Color.gray.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Color.teal.gradient).frame(width: geo.size.width * fraction)
                        }
                }.frame(height: 7)
                Text(total > 0 ? fraction.formatted(.percent.precision(.fractionLength(0...1))) : "—")
                    .foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
            }
        }
        .monospacedDigit()
        .padding(.horizontal, 18).frame(height: 49)
        .accessibilityElement(children: .combine)
    }
}
