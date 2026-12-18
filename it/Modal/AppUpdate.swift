import Foundation

struct AppUpdate: Identifiable {
    struct Feature: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let message: String
        var notice: String? = nil
    }

    let id: String
    let version: String?
    let title: String
    let introduction: String
    let features: [Feature]
    var requiresReturningLaunch = false

    var categoryLabel: String {
        version.map { "バージョン \($0)" } ?? "期間限定イベント"
    }

    /// 開催回ごとのIDを使い、翌月・翌年の再開催は新しいお知らせにする。
    static func eventUpdates(at date: Date) -> [AppUpdate] {
        LimitedGachaEvent.active(at: date).map { event in
            let period = event.interval(containingYearOrMonthOf: date)
            // 極煌祭は延長前の開始日をIDに使い、既読・表示済みのお知らせを引き継ぐ。
            let idDate = event == .divineFestival
                ? LimitedGachaEvent.calendar.date(byAdding: .day, value: -7, to: period.end)!
                : period.start
            return AppUpdate(
                id: "limited-gacha-\(event.id)-\(Int64(idDate.timeIntervalSince1970))",
                version: nil,
                title: "「\(event.title)」開催中！",
                introduction: "期間限定のイベントガチャが登場しました。ガチャ画面から参加できます。",
                features: [
                    Feature(id: event.id, symbol: event.symbol, title: event.title,
                            message: event.subtitle),
                    Feature(id: "period", symbol: "calendar", title: "開催期間",
                            message: event.periodText(at: date)),
                    Feature(id: "cost", symbol: "sparkles", title: "ガチャ画面でチェック！",
                            message: "1回\(event.coinCost)コインで挑戦できます。ガチャ一覧のイベントバナーから、登場するおともや排出率を確認できます。")
                ]
            )
        }
    }

    static func homeUpdates(at date: Date) -> [AppUpdate] {
        eventUpdates(at: date) + [latest]
    }

    static func history(at date: Date) -> [AppUpdate] {
        eventUpdates(at: date) + history
    }

    // 公開済みのお知らせは残し、新しい更新を先頭に追加する。
    // 公開日が決まるまでは、案内に日付を表示しない。
    static let history: [AppUpdate] = [
        AppUpdate(
            id: "10.17-ranked-league",
            version: "10.17",
            title: "リーグ戦が追加されました",
            introduction: "おともと一緒に、他のプレイヤーとのクイズ対戦に挑めるようになりました。",
            features: [
                Feature(
                    id: "ranked-league", symbol: "trophy.fill", title: "ホームからリーグ戦に参加",
                    message: "ホームの「リーグ戦」を開き、「対戦相手を探す」をタップして対戦を始めましょう。"
                )
            ],
            requiresReturningLaunch: true
        ),
        AppUpdate(
            id: "10.17-home-story-learning-library",
            version: "10.17",
            title: "新しいホームと、広がる冒険！",
            introduction: "いつも遊んでいただきありがとうございます。おともと過ごすホームが新しくなり、冒険の続きや毎日の学習に役立つ機能が加わりました。",
            features: [
                Feature(
                    id: "home", symbol: "house.fill", title: "ホーム画面をリニューアル！",
                    message: "おともが今日の学習を案内してくれる、新しいホームになりました。ダンジョン・学習・ストーリー・ガチャへ進みやすくなり、季節や時間帯に合わせて背景も変化します。"
                ),
                Feature(
                    id: "story-chapters", symbol: "map.fill", title: "ストーリーを第5章まで追加！",
                    message: "第2章「潮風の群島」から第5章「商人たちの王都」まで、新しい物語・背景・モンスターが登場！前の章をクリアして、おともと次の冒険へ出かけましょう。"
                ),
                Feature(
                    id: "glossary", symbol: "character.book.closed.fill", title: "IT用語集を追加！",
                    message: "ストラテジ・マネジメント・テクノロジの用語を、検索やカテゴリから調べられます。覚えておきたい用語はブックマークして読み返せます。無料で50語を読め、プレミアムではすべての用語を利用できます。"
                ),
                Feature(
                    id: "bookmarks", symbol: "bookmark.fill", title: "気になる問題をブックマーク！",
                    message: "あとで解き直したい問題を保存し、ブックマークした問題からまとめて復習できます。問題と用語のブックマークは、それぞれ無料で10件まで、プレミアムでは件数制限なく利用できます。"
                ),
                Feature(
                    id: "analysis", symbol: "chart.bar.fill", title: "学習分析が見やすく！",
                    message: "学習分析画面のデザインを見直しました。学習の記録や分野ごとの成績を確認して、次の学習に役立てましょう。"
                ),
                Feature(
                    id: "improvements", symbol: "checkmark.seal.fill", title: "クイズや画面操作を改善",
                    message: "問題文・解説を見直し、クイズ戦闘の表示や演出、画面を戻る操作などを改善しました。"
                )
            ]
        ),
        AppUpdate(
            id: "10.12-adventure-dungeon-gacha-recovery",
            version: "10.12",
            title: "新しい冒険・ガチャが登場！",
            introduction: "いつも遊んでいただきありがとうございます。今回のアップデートで追加したコンテンツと、準備中の機能をご紹介します。",
            features: [
                Feature(
                    id: "story", symbol: "map.fill", title: "ストーリーモードが登場！",
                    message: "おともと一緒に、第1章「はじまりの森」を冒険しよう！宝箱やモンスターが待つ世界を、クイズを解きながら探索できます。",
                    notice: "第2章は現在準備中です。続きの物語をお楽しみに！"
                ),
                Feature(
                    id: "dungeon", symbol: "flag.checkered", title: "ダンジョンを300階まで拡張！",
                    message: "151〜300階に新たなエリアを追加。新しいモンスターや3体の大ボスに、学んだ知識で挑みましょう！"
                ),
                Feature(
                    id: "gacha", symbol: "sparkles", title: "新しいガチャを追加！",
                    message: "「四聖獣ガチャ」と「深海ガチャ」が登場！新しいおともを仲間にして、冒険をさらに楽しもう！"
                ),
                Feature(
                    id: "recovery", symbol: "checkmark.seal.fill", title: "苦手克服モードを準備中",
                    message: "ITパスポートの苦手なテーマを、説明・練習問題・日を空けたおさらいで学べるモードを準備しています。",
                    notice: "公開まで、もうしばらくお待ちください。"
                )
            ]
        )
    ]

    static var latest: AppUpdate { history[0] }
}

enum AppUpdateReadState {
    static let storageKey = "appUpdates.readIDs.v1"
    static let automaticPresentationKey = "appUpdates.lastAutomaticallyPresentedID.v1"
    static let automaticPresentationIDsKey = "appUpdates.automaticallyPresentedIDs.v1"

    static func nextAutomaticUpdate(at date: Date, readIDs: Data, presentedIDs: Data,
                                    legacyPresentedID: String, allowsReturningLaunchUpdate: Bool) -> AppUpdate? {
        AppUpdate.homeUpdates(at: date).first {
            (!$0.requiresReturningLaunch || allowsReturningLaunchUpdate)
                && $0.id != legacyPresentedID
                && !contains($0.id, in: readIDs)
                && !contains($0.id, in: presentedIDs)
        }
    }

    static func contains(_ id: String, in data: Data) -> Bool {
        ids(in: data).contains(id)
    }

    static func markingRead(_ id: String, in data: Data) -> Data {
        let updated = Set(ids(in: data)).union([id]).sorted()
        return (try? JSONEncoder().encode(updated)) ?? data
    }

    private static func ids(in data: Data) -> [String] {
        (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }
}
