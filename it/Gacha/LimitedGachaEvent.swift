import Foundation

/// 開催期間は毎年繰り返す。終了日時は含まない（翌日0:00で受付終了）。
enum LimitedGachaEvent: String, CaseIterable, Identifiable {
    case setsubun, sakura, rainySeason, tanabata, summerFestival, halloween, christmas, divineFestival

    private static let divineFestivalMaximumDays = 14
    private static let divineFestivalMonths: Set<Int> = [3, 5, 8, 9, 11]

    var id: String { rawValue }

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    static var now: Date {
        #if DEBUG
        // システム時計や本番の開催期間を変更せず、シミュレータで確認するための指定。
        if let value = ProcessInfo.processInfo.environment["ITQUIZ_GACHA_DATE"],
           let date = ISO8601DateFormatter().date(from: value) {
            return date
        }
        #endif
        return Date()
    }

    var title: String {
        switch self {
        case .setsubun: return "鬼ヶ島の福招き"
        case .sakura: return "桜舞う・おとも学園"
        case .rainySeason: return "雨音のあじさい庭園"
        case .tanabata: return "願いをつなぐ天の川"
        case .summerFestival: return "星明かりのおとも夏祭り"
        case .halloween: return "月夜の魔法城"
        case .christmas: return "消えたプレゼント配送網"
        case .divineFestival: return "神々の極煌祭"
        }
    }

    var subtitle: String {
        switch self {
        case .setsubun: return "鬼も福の使いも、みんな仲間に。"
        case .sakura: return "桜の学園で、新しいおともと出会おう。"
        case .rainySeason: return "雨音とあじさいに包まれて、おともたちと虹を探そう。"
        case .tanabata: return "笹に願いを結んで、おともたちと星の川を渡ろう。"
        case .summerFestival: return "星明かりの夜に、おともたちと夏祭り。"
        case .halloween: return "仮装したおともが、月夜の魔法城に集合！"
        case .christmas: return "聖夜の街へ、プレゼントと学びを届けよう。"
        case .divineFestival: return "スーパーレア以上が必ず出現する、季節の合間の最大\(Self.divineFestivalMaximumDays)日間の祭典！"
        }
    }

    /// 初期価格。開催期間や排出テーブルと一緒にここで管理する。
    var coinCost: Int { self == .divineFestival ? 2000 : 1000 }

    var bannerImageName: String { "limited-banner-\(rawValue)" }
    var cardImageName: String { "limited-card-\(rawValue)" }
    var cardImageNames: [String] {
        let count = self == .divineFestival ? 6 : 3
        return (1...count).map { $0 == 1 ? cardImageName : "\(cardImageName)-\($0)" }
    }

    var symbol: String {
        switch self {
        case .setsubun: return "sparkles"
        case .sakura: return "leaf.fill"
        case .rainySeason: return "cloud.rain.fill"
        case .tanabata: return "star.fill"
        case .summerFestival: return "sparkles"
        case .halloween: return "moon.stars.fill"
        case .christmas: return "gift.fill"
        case .divineFestival: return "sun.max.fill"
        }
    }

    var accentHex: String {
        switch self {
        case .setsubun: return "E86C55"
        case .sakura: return "F5A9C9"
        case .rainySeason: return "8FADE0"
        case .tanabata: return "A9A1F2"
        case .summerFestival: return "69C8EC"
        case .halloween: return "F4A340"
        case .christmas: return "76C5A0"
        case .divineFestival: return "F6DF9A"
        }
    }

    func interval(containingYearOrMonthOf date: Date) -> DateInterval {
        let calendar = Self.calendar
        if self == .divineFestival {
            let month = calendar.dateInterval(of: .month, for: date)!
            let noFestival = DateInterval(start: month.start, duration: 0)
            // 月初への振り替えはしない。梅雨・七夕を含む休止月は月全体を休止する。
            guard Self.divineFestivalMonths.contains(calendar.component(.month, from: date)) else {
                return noFestival
            }
            let seasonalIntervals = Self.allCases.filter { $0 != .divineFestival }
                .map { $0.interval(containingYearOrMonthOf: date) }
            let latestSeasonalEnd = seasonalIntervals
                .filter { $0.start < month.end && month.start < $0.end }
                .map(\.end).max() ?? month.start
            let preferredStart = calendar.date(byAdding: .day, value: -Self.divineFestivalMaximumDays, to: month.end)!
            let start = min(max(latestSeasonalEnd, preferredStart), month.end)
            let minimumEnd = calendar.date(byAdding: .day, value: 7, to: start)!
            return minimumEnd <= month.end ? DateInterval(start: start, end: month.end) : noFestival
        }
        let year = calendar.component(.year, from: date)
        let bounds: (Int, Int, Int, Int)
        switch self {
        case .setsubun: bounds = (1, 18, 2, 8)
        case .sakura: bounds = (4, 1, 4, 22)
        case .rainySeason: bounds = (6, 8, 6, 29)
        case .tanabata: bounds = (7, 7, 7, 28)
        case .summerFestival: bounds = (8, 3, 8, 24)
        case .halloween: bounds = (10, 11, 11, 1)
        case .christmas: bounds = (12, 8, 12, 29)
        case .divineFestival: preconditionFailure("Handled above")
        }
        let start = calendar.date(from: DateComponents(year: year, month: bounds.0, day: bounds.1))!
        let end = calendar.date(from: DateComponents(year: year, month: bounds.2, day: bounds.3))!
        return DateInterval(start: start, end: end)
    }

    func isActive(at date: Date) -> Bool {
        // 抽選・保存でも季節イベントとの同時開催を防ぐ。
        if self == .divineFestival,
           Self.allCases.contains(where: { $0 != .divineFestival && $0.isWithinPeriod(at: date) }) {
            return false
        }
        return isWithinPeriod(at: date)
    }

    private func isWithinPeriod(at date: Date) -> Bool {
        let interval = interval(containingYearOrMonthOf: date)
        return interval.start <= date && date < interval.end
    }

    static func active(at date: Date) -> [Self] {
        allCases.filter { $0.isActive(at: date) }
    }

    func periodText(at date: Date) -> String {
        let interval = interval(containingYearOrMonthOf: date)
        guard interval.duration > 0 else { return "今月は開催しません" }
        let formatter = DateFormatter()
        formatter.calendar = Self.calendar
        formatter.timeZone = Self.calendar.timeZone
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "M月d日"
        let finalDay = Self.calendar.date(byAdding: .day, value: -1, to: interval.end)!
        return "\(formatter.string(from: interval.start))〜\(formatter.string(from: finalDay)) 23:59（日本時間）"
    }

    /// 同じオトモは開催終了後も解決できるよう、全イベント分を常時保持する。
    static let companionByName: [String: LimitedGachaCompanion] = Dictionary(
        allCases.flatMap(\.companions).map { ($0.name, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    var companions: [LimitedGachaCompanion] {
        switch self {
        case .setsubun:
            return Self.seasonal([
                ("赤鬼ライム", "ライム"), ("まめまる", nil),
                ("福鈴こま犬", nil), ("恵方巻きパンダ", "幸福のパンダ"),
                ("節福うさぎ・こはる", nil), ("豆まきメカマウス", "メカマウス"),
                ("影鬼クロベ", nil), ("雷鬼・雷神太郎", "雷神太郎"),
                ("白狐の福使い", nil), ("鬼面クラゲ・ルミ", "灯クラゲ ルミ"),
                ("鬼門の青龍", "青龍"), ("金棒鬼ガルマ", nil),
                ("鬼王・焔牙", nil)
            ])
        case .sakura:
            return Self.seasonal([
                ("新入生ライム", "ライム"), ("桜の精さくらん", nil),
                ("花びらモモン", nil), ("花守りのキャット夫人", "キャット夫人"),
                ("春風こもり", nil), ("新入生メカマウス", "メカマウス"),
                ("花時計ティック", nil), ("桜風神次郎", "風神次郎"),
                ("桜灯のユラ", nil), ("花灯りメンダコ・メロ", "メンダコ メロ"),
                ("桜舞う鳳凰", "鳳凰"), ("花守獣フロラ", nil),
                ("千年桜の主・桜姫", nil)
            ])
        case .rainySeason:
            return Self.seasonal([
                ("レインコートライム", "ライム"), ("しずくるん", nil),
                ("あじさいポポ", nil), ("雨がくれ忍太", "忍太"),
                ("てるてるモコ", nil), ("雨傘ロボノコ", "ロボノコ"),
                ("かたつむりコロネ", nil), ("あじさい天狗丸", "天狗丸"),
                ("傘の妖精パララ", nil), ("雨灯のピカリ", "チョウチン魚 ピカリ"),
                ("雨池の玄武", "玄武"), ("紫陽花守護獣ハイドラ", nil),
                ("虹雨龍プルヴィア", nil)
            ])
        case .tanabata:
            return Self.seasonal([
                ("星飾りライム", "ライム"), ("短冊の精ササラ", nil),
                ("笹舟うさぎルナ", nil), ("七夕ぴょこん", "ぴょこん"),
                ("流れ星モモ", nil), ("星織りメカベアー", "メカベアー"),
                ("天の川カワウソミオ", nil), ("星見の月読命", "月読命"),
                ("織姫の妖精ベガ", nil), ("星飾りクリスタ", "宝石ガニ クリスタ"),
                ("星笹の白虎", "白虎"), ("彦星獣アルタ", nil),
                ("天河龍ミルキーラ", nil)
            ])
        case .summerFestival:
            return Self.seasonal([
                ("金魚ライム", "ライム"), ("提灯ほたる", nil),
                ("屋台ねずみチュロ", nil), ("屋台パンダ", "幸福のパンダ"),
                ("盆踊りコハク", nil), ("提灯メカドック", "メカドック"),
                ("水風船ぷくり", nil), ("祭りの雷神太郎", "雷神太郎"),
                ("星祭りの織姫", nil), ("金魚すくいメロ", "メンダコ メロ"),
                ("夜空の朱雀", "朱雀"), ("夜空獣ホシガルマ", nil),
                ("花火龍・天華", nil)
            ])
        case .halloween:
            return Self.seasonal([
                ("かぼちゃライム", "ライム"), ("おばけピョン吉", "ピョン吉"),
                ("キャンディールイーカ", "ルイーカ"), ("黒猫うっさん", "うっさん"),
                ("魔女ネッキー", "ネッキー"), ("ミイラもりこう", "もりこう"),
                ("コウモリキリキリン", "キリキリン"), ("仮面ミッチー", "ミッチー"),
                ("狼男ライム兄", "ライム兄"), ("呪術師キャット夫人", "キャット夫人"),
                ("吸血鬼ラオン", "ラオン"), ("悪夢の騎士デル", "英雄デル"),
                ("月影レインボードラゴン", "レインボードラゴン")
            ])
        case .christmas:
            return Self.seasonal([
                ("スノーライム", "ライム"), ("雪だるまノエル", nil),
                ("星鈴ミニベル", nil), ("雪遊びパンダ", "幸福のパンダ"),
                ("お菓子職人クッキ", nil), ("配送メカマウス", "メカマウス"),
                ("雪原キツネ・フロスト", nil), ("聖夜の神龍子", "神龍子"),
                ("贈り物の妖精リボン", nil), ("星灯クラゲ・ルミ", "灯クラゲ ルミ"),
                ("聖夜の鳳凰", "鳳凰"), ("聖夜守護獣グラン", nil),
                ("極光龍オーロリア", nil)
            ])
        case .divineFestival:
            // 極煌祭は全員が新規キャラクター。既存のおとも名・画像を再利用しない。
            return [
                .init("星詠みポラリ", nil, .superRare, 1000, 105, 520),
                .init("朝焼けのクオン", nil, .superRare, 1000, 110, 540),
                .init("天輪のシエル", nil, .superRare, 1000, 120, 520),
                .init("流星灯ナギ", nil, .superRare, 1000, 105, 520),
                .init("白銀のテトラ", nil, .superRare, 1000, 110, 500),
                .init("虹環のミル", nil, .superRare, 1000, 120, 520),
                .init("静寂のカナタ", nil, .superRare, 1000, 100, 560),
                .init("黄昏のオルフェ", nil, .superRare, 1000, 110, 520),
                .init("天秤のアストラ", nil, .ultraRare, 490, 210, 720),
                .init("万華鏡ヴェラ", nil, .ultraRare, 490, 220, 680),
                .init("彗星のリュミナ", nil, .ultraRare, 490, 215, 700),
                .init("虚空のソラ", nil, .ultraRare, 490, 225, 660),
                .init("星海王アウレリオ", nil, .legendRare, 15, 600, 900),
                .init("時護神クロノア", nil, .legendRare, 15, 520, 1050),
                .init("創世の極煌竜エーテル", nil, .highest, 10, 700, 1300)
            ]
        }
    }

    private static func seasonal(_ names: [(String, String?)]) -> [LimitedGachaCompanion] {
        precondition(names.count == 13)
        // 10000ウェイト = 100%。UR以上は深海ガチャの同レア枠より少し強くする。
        // レジェンド2体で0.3%、最高レア1体で0.1%。
        let tiers: [(LimitedGachaTier, Int, Int, Int)] = [
            (.rare, 1890, 40, 300), (.rare, 1890, 45, 310),
            (.rare, 1890, 50, 320), (.rare, 1890, 55, 330),
            (.superRare, 500, 80, 400), (.superRare, 500, 85, 380),
            (.superRare, 500, 90, 420), (.superRare, 500, 75, 440),
            (.ultraRare, 200, 130, 630), (.ultraRare, 200, 180, 450),
            (.legendRare, 15, 500, 550), (.legendRare, 15, 370, 850),
            (.highest, 10, 580, 1050)
        ]
        return zip(names, tiers).map { names, tier in
            LimitedGachaCompanion(names.0, names.1, tier.0, tier.1, tier.2, tier.3)
        }
    }
}

/// 前回の選択を保存し、アプリを起動し直した場合も同じ画像の連続表示を避ける。
enum LimitedGachaArtworkRotation {
    static func next(for event: LimitedGachaEvent, defaults: UserDefaults = .standard) -> String {
        let key = "limitedGacha.lastArtwork.\(event.id)"
        let previous = defaults.string(forKey: key)
        let candidates = event.cardImageNames.filter { $0 != previous }
        let selected = candidates.randomElement() ?? event.cardImageName
        defaults.set(selected, forKey: key)
        return selected
    }
}

enum LimitedGachaTier: Int {
    case rare, superRare, ultraRare, legendRare, highest
}

struct LimitedGachaCompanion {
    let name: String
    /// nil は完全オリジナル。元のおとも画像を仮表示して別キャラに見せない。
    let baseCompanionName: String?
    let tier: LimitedGachaTier
    let weight: Int
    let attack: Int
    let health: Int

    var placeholderImageName: String { baseCompanionName ?? "questionmark.circle.fill" }
    var isOriginal: Bool { baseCompanionName == nil }

    init(_ name: String, _ baseCompanionName: String?, _ tier: LimitedGachaTier, _ weight: Int, _ attack: Int, _ health: Int) {
        self.name = name
        self.baseCompanionName = baseCompanionName
        self.tier = tier
        self.weight = weight
        self.attack = attack
        self.health = health
    }
}
