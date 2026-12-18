import Foundation

/// 表示だけの会話定義。資格・通知・登録の可否は既存のフローが判断する。
enum LimeOnboardingScene: String, CaseIterable {
    case welcome, introduction, invitation, perfect, mistakes, tomorrowReview, tomorrowNew, dns, notification, name, home, reminderSaved

    func message(hour: Int = 20) -> String {
        switch self {
        case .welcome: return "ようこそ、ITクエストへ"
        case .introduction: return "ITパスポートや基本情報技術者試験の勉強を、ゲーム感覚で楽しめるよ！"
        case .invitation: return "まずは3問、\nいっしょに解いてみよう！"
        case .perfect: return "3問ぜんぶ正解！すごいね！この調子で、少しずつ知識を増やしていこう！"
        case .mistakes: return "3問、おつかれさま！間違えたところは、これからいっしょに覚えていこう！"
        case .tomorrowReview: return "覚えたことを忘れないように、明日もちょっとだけ復習しよう！"
        case .tomorrowNew: return "明日は、新しい3問に挑戦してみよう！少しずつ知識を増やしていこう！"
        case .dns: return "今のうちに、DNSのおさらいをしてみよう！もう1問、挑戦してみる？"
        case .notification: return "勉強する時間を決めてみよう！明日、その時間にお知らせするよ！"
        case .name: return "これからいっしょに冒険する名前を決めよう！あとで決めても大丈夫だよ！"
        case .home: return "これで準備はばっちり！いっしょに、ITクエストを楽しもう！"
        case .reminderSaved: return "準備できたよ！明日の\(hour)時に、学習の時間をお知らせするね！"
        }
    }

    struct Cue {
        let keyword: String?
        let animation: String
    }

    var cues: [Cue] {
        let pairs: [(String?, String)]
        switch self {
        case .welcome: pairs = [(nil, "Guide reveal")]
        case .introduction: pairs = [(nil, "Nod"), ("ゲーム感覚", "Stand ready")]
        case .invitation: pairs = [(nil, "Stretch"), ("解いてみよう！", "Invitation hop")]
        case .perfect: pairs = [(nil, "Celebration hop"), ("すごいね！", "Celebration hop"), ("知識", "Stand ready")]
        case .mistakes: pairs = [(nil, "Guide bow"), ("いっしょに", "Lean forward"), ("覚えていこう！", "Nod")]
        case .tomorrowReview: pairs = [(nil, "Look up"), ("明日", "Bright eyes"), ("復習しよう！", "Nod")]
        case .tomorrowNew: pairs = [(nil, "Look up"), ("明日", "Bright eyes"), ("挑戦してみよう！", "Nod")]
        case .dns: pairs = [(nil, "Curious tilt"), ("もう1問", "Bright eyes"), ("挑戦してみる？", "Lean forward")]
        case .notification: pairs = [(nil, "Look down"), ("お知らせ", "Nod")]
        case .name: pairs = [(nil, "Lean forward"), ("名前", "Look down"), ("大丈夫", "Gentle sway")]
        case .home: pairs = [(nil, "Knock without wink")]
        case .reminderSaved: pairs = [(nil, "Bright eyes"), ("お知らせ", "Nod")]
        }
        return pairs.map { Cue(keyword: $0.0, animation: $0.1) }
    }
}

/// 結果画面内の順序。確認用プレビューの全7場面を本番に直列表示しない。
struct InitialPracticeConversation {
    enum Step: Equatable { case result, tomorrow, dns, notification }
    private(set) var step: Step = .result

    static func offersDNS(isSubscribed: Bool, incorrectTopics: [String]?) -> Bool {
        !isSubscribed && incorrectTopics?.contains("DNS") == true
    }

    mutating func advance(canOfferDNS: Bool) {
        switch step {
        case .result: step = .tomorrow
        case .tomorrow: step = canOfferDNS ? .dns : .notification
        case .dns: step = .notification
        case .notification: break
        }
    }
}
