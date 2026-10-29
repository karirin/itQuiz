import Foundation

/// 語尾の置換ではなく、案内の意味ごとに書き分ける。件数や「無料」の案内も各口調で保持する。
enum HomeOtomoSpeechStyle: CaseIterable {
    case friendly, energetic, relaxed, elegant, ninja, brave, robot, ancient

    enum Phrase {
        case initialPractice, quickQuiz, allDone, openLearningMode, registerName
        case resume(Int), freeReview(Int), review(Int), scheduledReview(Int), completed(Int)
        case milestone(Int), streak(Int), morning, night, lateNight, weekend, chatter, name(String)
    }

    /// 名前に「ロボ」がないメカや、名前に「神」がない神々も明示的に割り当てる。
    static let stylesByName: [String: HomeOtomoSpeechStyle] = {
        let groups: [(HomeOtomoSpeechStyle, [String])] = [
            (.friendly, [
                "ネッキー", "ルイーカ", "ライム", "神龍子", "蒼龍の子 ソウ",
                "まめまる", "福鈴こま犬", "花びらモモン", "春風こもり", "提灯ほたる",
                "屋台ねずみチュロ", "盆踊りコハク", "雪だるまノエル", "星鈴ミニベル",
                "お菓子職人クッキ", "白銀のテトラ", "虹環のミル",
            ]),
            (.energetic, [
                "ピョン吉", "ぴょこん", "ミッチー", "雷神太郎", "風神次郎",
                "白虎の子 ライ", "朱雀の雛 スザク丸", "節福うさぎ・こはる",
                "朝焼けのクオン", "彗星のリュミナ",
            ]),
            (.relaxed, [
                "もりこう", "うっさん", "キリキリン", "幸福のパンダ", "玄武の童 ゲンブ",
                "灯クラゲ ルミ", "メンダコ メロ", "チョウチン魚 ピカリ", "水風船ぷくり",
                "桜灯のユラ", "流星灯ナギ", "静寂のカナタ",
            ]),
            (.elegant, [
                "キャット夫人", "宝石ガニ クリスタ", "白狐の福使い", "桜の精さくらん",
                "千年桜の主・桜姫", "星祭りの織姫", "贈り物の妖精リボン",
                "星詠みポラリ", "天輪のシエル", "黄昏のオルフェ", "万華鏡ヴェラ",
            ]),
            (.ninja, ["カゲロウ", "忍太", "影鮫 シャドウ", "影鬼クロベ", "雪原キツネ・フロスト"]),
            (.brave, [
                "ラオン", "ライム兄", "覚醒 ライム", "英雄デル",
                "レッドドラゴン", "ブルードラゴン", "レインボードラゴン",
                "ヨロイエビ ガンゾ", "大王烏賊 クラーケン", "金棒鬼ガルマ", "鬼王・焔牙",
                "花守獣フロラ", "夜空獣ホシガルマ", "花火龍・天華", "聖夜守護獣グラン",
                "極光龍オーロリア",
            ]),
            (.robot, [
                "メカマウス", "メカドック", "メカベアー", "ロボン", "ロボノコ", "ロボカー",
                "バースト", "古代ロボ マーク", "メカライオネル", "ロボ長 バーグ",
                "悪意ロボ ルーク", "究極完全体バーグ", "花時計ティック",
            ]),
            (.ancient, [
                "かみ蔵", "七福神 玉", "七福神 福天丸", "七福神 金満徳", "天狗丸",
                "阿修羅王", "不動明王", "毘沙門天", "天照大神", "月読命", "須佐之男命",
                "大国主命", "創世神イザナギ", "麒麟", "鳳凰", "応龍", "朱雀", "玄武",
                "青龍", "白虎", "黄龍", "古代海亀 グランシェル", "幽灯鯨 ファントム",
                "深淵海蛇 アビス", "海皇鎧魚 ダンクル", "深海王 リヴァイアス",
                "天秤のアストラ", "虚空のソラ", "星海王アウレリオ", "時護神クロノア",
                "創世の極煌竜エーテル",
            ]),
        ]
        return Dictionary(uniqueKeysWithValues: groups.flatMap { style, names in
            names.map { ($0.precomposedStringWithCanonicalMapping, style) }
        })
    }()

    static func forOtomo(named rawName: String) -> HomeOtomoSpeechStyle {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        if let style = stylesByName[name] { return style }
        // 季節衣装は開催期間外でも元キャラクターの口調を引き継ぐ。
        if let base = LimitedGachaEvent.companionByName[name]?.baseCompanionName,
           let style = stylesByName[base.precomposedStringWithCanonicalMapping] {
            return style
        }
        return .friendly
    }

    /// 親しみやすい口調と未知のオトモは、既存のセリフを使う。
    func lines(for phrase: Phrase, fallback: [String]) -> [String] {
        switch self {
        case .friendly: return fallback
        case .energetic:
            switch phrase {
            case .initialPractice: return ["やっほー！まずは3問、いっくよー！", "はじめの3問！一緒にジャンプだ！"]
            case .quickQuiz: return ["今日の3問、元気いっぱい挑戦だ！", "キミとなら勉強もワクワクするね！"]
            case .resume(let n): return ["あと\(n)問！ラストスパートだー！", "残り\(n)問！続きも一緒にいこう！"]
            case .freeReview(let n): return ["\(n)問を無料で復習！リベンジだー！", "無料の\(n)問！今度こそ解いちゃおう！"]
            case .review(let n): return ["復習\(n)問！今度こそ大ジャンプ！", "\(n)問の復習、一緒にやっつけよう！"]
            case .scheduledReview(let n): return ["覚え直すなら今！\(n)問に挑戦だ！", "苦手な\(n)問、飛び越えちゃおう！"]
            case .completed(let n): return ["\(n)問クリア！やったね、また明日！"]
            case .allDone: return ["全部できた！ダンジョンへ出発だー！", "おつかれー！次は冒険で大ジャンプ！"]
            case .openLearningMode: return ["どの分野にする？ワクワクするね！", "好きな分野へ、いっくよー！"]
            case .registerName: return ["キミの名前、教えて教えて！", "なんて呼べばいい？仲良くなろう！"]
            case .milestone(let n): return ["\(n)日連続！すっごーい！大拍手！"]
            case .streak(let n): return ["\(n)日連続！明日も元気に会おうね！"]
            case .morning: return ["おっはよー！朝の1問で元気に出発！"]
            case .night: return ["寝る前に復習！今日の仕上げだー！"]
            case .lateNight: return ["夜ふかしだね！1問できたら寝よう！"]
            case .weekend: return ["お休みかな？ちょこっと勉強しよう！"]
            case .name(let name): return ["\(name)！この名前、元気が出るね！"]
            case .chatter: return [
                "ジャンプしたら、雲に届くかなー！",
                "キミが来ると、元気がわいてくるよ！",
                "冒険の準備？とっくにできてるよ！",
                "宝箱を見つけたら、ボクにも見せて！",
                "今日はどんな発見があるかなー！",
                "おやつの時間なら、すぐに集合だー！",
                "かっこいい決めポーズ、練習中！",
                "さっきの雲、おっきなおもちみたい！",
                "ボクの鼻歌、冒険のテーマなんだ！",
                "キミと一緒なら、遠回りも楽しいね！",
                "すっごい宝物、いつか見つけようね！",
                "応援なら任せて！声は大きいよ！",
                "クラウドまでジャンプ！は無理かな？",
                "ボクの元気、キミにも送信したいな！",
                "パスワードの秘密、絶対守るよ！",
                "メモリいっぱいに思い出を作ろう！",
                "バグ発見！って、ただの虫だった！",
                "おやつで充電！元気いっぱいだー！",
                "新しい言葉って、必殺技みたいだね！",
                "ボクもいつか、すごく進化するかな！",
                "歩くより、つい跳ねたくなるんだ！",
                "キミが笑うと、ボクもうれしい！",
                "風と競走したら、いい勝負かも！",
                "大きい声で深呼吸！すー、はー！",
                "今日の発見、早くキミに話したい！",
                "冒険仲間がいるって、最高だね！",
                "明日もワクワク、たくさん探そう！",
            ]
            }
        case .relaxed:
            switch phrase {
            case .initialPractice: return ["はじめまして〜。まずは3問どうかな", "最初の3問、のんびり一緒にやろ〜"]
            case .quickQuiz: return ["今日の3問、ゆっくりやってみよ〜", "キミのペースで大丈夫だよ〜"]
            case .resume(let n): return ["あと\(n)問だよ〜。ゆっくりいこう", "残り\(n)問、続きからやろっか〜"]
            case .freeReview(let n): return ["\(n)問、無料で復習できるよ〜", "無料の\(n)問を、のんびり復習しよ〜"]
            case .review(let n): return ["復習\(n)問、ゆっくり思い出そ〜", "\(n)問を復習しよ。急がなくていいよ〜"]
            case .scheduledReview(let n): return ["\(n)問、そろそろ思い出してみよ〜", "苦手な\(n)問も、ひとつずついこ〜"]
            case .completed(let n): return ["\(n)問できたね〜。また明日会おうね"]
            case .allDone: return ["おつかれさま〜。冒険ものんびりね", "全部できたね〜。ダンジョン行こっか"]
            case .openLearningMode: return ["好きな分野から、ゆっくりやろ〜", "どこからでもいいよ〜。一緒にいこ"]
            case .registerName: return ["キミの名前、教えてくれるかな〜", "なんて呼ぼうかな〜。名前を教えて"]
            case .milestone(let n): return ["\(n)日連続だね〜。ちゃんと見てるよ"]
            case .streak(let n): return ["\(n)日連続だね〜。明日も待ってるよ"]
            case .morning: return ["おはよ〜。朝の1問、ゆっくりどう？"]
            case .night: return ["寝る前に、ゆっくり復習しよっか〜"]
            case .lateNight: return ["夜ふかしだね〜。1問やったら寝よ〜"]
            case .weekend: return ["お休みかな〜。少しだけ勉強しよ〜"]
            case .name(let name): return ["\(name)って名前、好きだな〜"]
            case .chatter: return [
                "ひなたぼっこ、もう少しだけしよ〜",
                "キミのとなり、ぽかぽかするね〜",
                "雲がゆっくり流れてるね〜",
                "おやつは、ゆっくり味わいたいな〜",
                "のんびり歩くと、お花が見つかるよ〜",
                "宝箱を枕にしたら、固いかな〜",
                "ボクの夢はね〜。あ、忘れちゃった",
                "今日は風がやさしいね〜",
                "キミが来てくれて、うれしいな〜",
                "冒険の地図、眺めてるのも好きだよ〜",
                "鼻歌うたってたら、眠くなったよ〜",
                "たまには寄り道も、いいよね〜",
                "クラウドって、ふかふかしてそう〜",
                "ボクの通信速度、のんびりかも〜",
                "パスワードの秘密は、守るよ〜",
                "思い出のメモリは、大事にしたいな〜",
                "バグもひなたぼっこするのかな〜",
                "充電するなら、お昼寝がいいな〜",
                "難しい言葉は、ゆっくり覚えよ〜",
                "ボクの頭も、ときどき再起動だよ〜",
                "小さな発見、聞かせてほしいな〜",
                "キミが笑うと、ほっとするよ〜",
                "急がなくても、ちゃんと着くよ〜",
                "おやつ、キミの分も取ってあるよ〜",
                "ここでひと休みするのも、いいね〜",
                "一緒にいると、時間がやさしいね〜",
                "明日ものんびり、会えるといいな〜",
            ]
            }
        case .elegant:
            switch phrase {
            case .initialPractice: return ["ごきげんよう。まずは3問、ご一緒に", "最初の3問、わたくしと始めましょう"]
            case .quickQuiz: return ["今日の3問、ご一緒にいかが？", "知識を磨く時間にいたしましょう"]
            case .resume(let n): return ["あと\(n)問ですわ。続けましょう", "残り\(n)問、ご一緒に仕上げましょう"]
            case .freeReview(let n): return ["\(n)問を無料で復習できますわ", "無料の\(n)問、復習いたしましょう"]
            case .review(let n): return ["\(n)問、復習のお時間ですわ", "復習\(n)問、落ち着いて参りましょう"]
            case .scheduledReview(let n): return ["\(n)問、覚え直す頃合いですわ", "苦手な\(n)問も、優雅に解きましょう"]
            case .completed(let n): return ["\(n)問お見事ですわ。また明日に"]
            case .allDone: return ["お見事ですわ。次はダンジョンへ", "学習完了ですわ。冒険も楽しみましょ"]
            case .openLearningMode: return ["お好きな分野から、参りましょう", "今日はどの分野になさいますか？"]
            case .registerName: return ["お名前を伺ってもよろしいかしら？", "あなたのお名前、ぜひ教えてください"]
            case .milestone(let n): return ["\(n)日連続、すばらしい努力ですわ"]
            case .streak(let n): return ["\(n)日連続ですわ。明日もお待ちしてます"]
            case .morning: return ["ごきげんよう。朝の1問、いかが？"]
            case .night: return ["おやすみ前に、復習いたしましょう"]
            case .lateNight: return ["夜ふかしですの？1問で休みましょう"]
            case .weekend: return ["休日かしら？少し学んで参りましょう"]
            case .name(let name): return ["\(name)、素敵な名前ですわ"]
            case .chatter: return [
                "冒険にも、お茶の時間は大切ですわ",
                "あなたと歩く道は、華やかですわね",
                "宝箱には、何が入っているかしら？",
                "今日の風、心地よいですわね",
                "身だしなみを整えて、出発ですわ",
                "おやつを分け合うのも、素敵ですわ",
                "あなたのお話、もっと伺いたいですわ",
                "花を眺める余裕も、大切にしたいです",
                "地図を広げると、胸が弾みますわね",
                "お気に入りの景色、見つけましょう",
                "ほめられると、少し照れますわね",
                "あなたの笑顔が、一番の宝物ですわ",
                "クラウドの上で、お茶はいかが？",
                "秘密のパスワードは、厳守ですわ",
                "思い出は、丁寧に保存したいですわ",
                "知識のネットワーク、広げましょう",
                "バグには少々、驚いてしまいますわ",
                "充電の時間にも、優雅さを忘れずに",
                "新しい言葉は、知識の宝石ですわね",
                "アップデート、素敵な響きですわね",
                "急ぐ日こそ、落ち着いて参りましょう",
                "あなたとなら、寄り道も楽しいですわ",
                "鼻歌？聞かれてしまいましたかしら",
                "小さな発見も、聞かせてくださいね",
                "日陰で少し、涼んでいきませんか？",
                "よい一日には、よい相棒ですわね",
                "明日もお会いできるとうれしいですわ",
            ]
            }
        case .ninja:
            switch phrase {
            case .initialPractice: return ["まずは3問。拙者と修行でござる！", "最初の3問、いざ参るでござる！"]
            case .quickQuiz: return ["今日の3問、修行の始まりでござる", "知恵を磨くでござる。いざ3問！"]
            case .resume(let n): return ["残り\(n)問！修行再開でござる", "あと\(n)問、拙者がお供するでござる"]
            case .freeReview(let n): return ["\(n)問を無料で復習できるでござる", "無料の\(n)問、再挑戦でござる！"]
            case .review(let n): return ["復習\(n)問、いざ再挑戦でござる", "\(n)問の復習も修行のうちでござる"]
            case .scheduledReview(let n): return ["\(n)問、覚え直す頃でござる", "苦手な\(n)問、攻略するでござる！"]
            case .completed(let n): return ["\(n)問達成！明日も修行でござる"]
            case .allDone: return ["修行完了！ダンジョンへ参るでござる", "お見事！次は冒険でござるな"]
            case .openLearningMode: return ["どの分野を鍛えるでござるか？", "好きな分野へ、お供するでござる"]
            case .registerName: return ["そなたの名を教えてほしいでござる", "何と呼べばよいでござるか？"]
            case .milestone(let n): return ["\(n)日連続！見事な鍛錬でござる！"]
            case .streak(let n): return ["\(n)日連続！明日も待つでござる"]
            case .morning: return ["朝の1問！修行日和でござるな"]
            case .night: return ["寝る前の復習も、修行でござる"]
            case .lateNight: return ["夜ふかしでござるな。1問で休もうぞ"]
            case .weekend: return ["休日も少し、鍛錬するでござるか？"]
            case .name(let name): return ["\(name)、よき名でござる"]
            case .chatter: return [
                "拙者、足音を消す練習中でござる",
                "そなたの背中は、拙者が守るでござる",
                "宝箱の気配！気のせいでござった",
                "忍び足でも、寄り道はするでござる",
                "風の音に耳を澄ますでござる",
                "おやつの隠し場所は、秘密でござる",
                "巻物より地図を見るのが好きでござる",
                "忍法、早起き！今日は失敗でござる",
                "そなたとなら、修行も楽しいでござる",
                "木陰は隠れるのに最適でござるな",
                "鼻歌で居場所がばれたでござる",
                "小さな発見も報告するでござるよ",
                "パスワードは、秘密の合言葉でござる",
                "通信にも、忍びの道があるでござるか",
                "クラウドに隠れる術、研究中でござる",
                "記憶の巻物を保存するでござる",
                "バグ退治！虫とは違うでござるか？",
                "知識こそ、拙者の秘密道具でござる",
                "暗号を見ると、胸が躍るでござる",
                "更新も修行の一つでござるな",
                "休むのも、忍びの心得でござる",
                "笑顔は隠せないでござるな",
                "そなたの努力、影から見ているぞ",
                "おやつを半分、お分けするでござる",
                "派手な決め技も考えたいでござる",
                "相棒がいる旅は、心強いでござる",
                "明日もここで待ち合わせでござる",
            ]
            }
        case .brave:
            switch phrase {
            case .initialPractice: return ["最初の3問、オレと挑戦しようぜ！", "まずは3問！相棒、ついてきな！"]
            case .quickQuiz: return ["今日の3問、オレと挑もうぜ！", "知識も鍛えて、強くなろうぜ！"]
            case .resume(let n): return ["あと\(n)問！相棒、もうひと勝負だ！", "残り\(n)問、続きも決めようぜ！"]
            case .freeReview(let n): return ["\(n)問を無料で復習！再挑戦だ！", "無料の\(n)問、一緒にリベンジだ！"]
            case .review(let n): return ["復習\(n)問！今度は決めようぜ！", "\(n)問の復習、オレも付き合うぜ！"]
            case .scheduledReview(let n): return ["\(n)問、覚え直すなら今だぜ！", "苦手な\(n)問、一緒に攻略だ！"]
            case .completed(let n): return ["\(n)問達成！やるな相棒、また明日！"]
            case .allDone: return ["よくやった相棒！ダンジョンへ行くぞ", "全部達成だ！次は冒険に出ようぜ！"]
            case .openLearningMode: return ["どの分野を攻める？オレも行くぜ！", "好きな分野から、挑もうぜ相棒！"]
            case .registerName: return ["相棒、おまえの名前を教えてくれ！", "なんて呼べばいい？名乗ってくれよ！"]
            case .milestone(let n): return ["\(n)日連続！やるじゃねえか、相棒！"]
            case .streak(let n): return ["\(n)日連続！明日も待ってるぜ相棒！"]
            case .morning: return ["おはよう相棒！朝の1問、いくぜ！"]
            case .night: return ["寝る前の復習、オレも付き合うぜ！"]
            case .lateNight: return ["夜ふかしか？1問やったら休もうぜ"]
            case .weekend: return ["休みか相棒？少し鍛えていこうぜ！"]
            case .name(let name): return ["\(name)、いい名だろ？"]
            case .chatter: return [
                "相棒、今日もいい顔してるじゃねえか",
                "宝箱なら、オレが先に見つけるぜ！",
                "背中は任せろ。頼りにしてるぜ相棒",
                "強い敵ほど、腕が鳴るってもんだ！",
                "冒険の準備はいいか？オレは万全だ",
                "おやつも立派な旅の装備だぜ！",
                "新しい必殺技、名前から考えてるぜ",
                "遠回りでも、一緒なら悪くねえな",
                "地図の先には、何が待ってるんだろな",
                "休憩か？もちろん付き合うぜ",
                "いい景色だな。相棒にも見せたかった",
                "ほめられると、ちょっと照れるぜ",
                "CPUってのは、作戦の司令塔か！",
                "ネットワークは、仲間の絆みたいだな",
                "秘密のパスワード、オレが守るぜ！",
                "思い出のデータは、宝物だぜ",
                "バグ退治なら、オレに任せろ！",
                "充電も必要だな。まずはおやつだ！",
                "知識も力だ。頼りにしてるぜ相棒",
                "アップデートか。もっと強くなれそうだ",
                "相棒の笑顔、オレまで元気になるぜ",
                "小さな発見も、聞かせてくれよな",
                "オレにも苦手はあるさ。一緒に進もう",
                "おやつの大きい方、相棒にやるよ",
                "いつか自慢の相棒になってやるぜ！",
                "今日の風、冒険にぴったりだな！",
                "明日もここで会おうぜ、相棒！",
            ]
            }
        case .robot:
            switch phrase {
            case .initialPractice: return ["学習サポート起動。まずは3問デス", "初回ミッション、3問に挑戦デス！"]
            case .quickQuiz: return ["本日の3問、学習モード起動デス", "学習準備完了。一緒に挑戦デス！"]
            case .resume(let n): return ["残り\(n)問。学習を再開シマス", "あと\(n)問で完了デス。続行シマスカ？"]
            case .freeReview(let n): return ["無料の復習\(n)問、準備完了デス", "\(n)問を無料で復習できマス！"]
            case .review(let n): return ["復習\(n)問。記憶を更新シマショウ", "\(n)問の復習データ、準備完了デス"]
            case .scheduledReview(let n): return ["\(n)問、記憶の更新タイミングデス", "苦手な\(n)問。再学習を開始シマスカ？"]
            case .completed(let n): return ["\(n)問完了。明日もサポートシマス！"]
            case .allDone: return ["学習完了！ダンジョンへ出発デス", "全課題クリア。冒険モード起動デス！"]
            case .openLearningMode: return ["学習する分野を選択してクダサイ", "お好きな分野の学習を支援シマス"]
            case .registerName: return ["お名前を登録してクダサイ", "アナタのお名前を教えてクダサイ"]
            case .milestone(let n): return ["\(n)日連続！努力の記録、保存デス！"]
            case .streak(let n): return ["\(n)日連続。明日も待機シテイマス"]
            case .morning: return ["オハヨウゴザイマス！朝の1問デス"]
            case .night: return ["就寝前の復習、サポートシマス"]
            case .lateNight: return ["夜ふかしを検知。1問で休みマショウ"]
            case .weekend: return ["休日デスカ？短時間の学習はイカガ？"]
            case .name(let name): return ["\(name)、お気に入りの名前デス"]
            case .chatter: return [
                "冒険モード、いつでも起動可能デス！",
                "アナタとの会話、楽しみデス",
                "宝箱センサー。まだ想像の機能デス",
                "景色を記録中。きれいデスネ",
                "相棒サポート、全力で実行シマス",
                "おやつで充電。少し憧れマス",
                "必殺技の名前、計算が終わりマセン",
                "寄り道ルートも、探索したいデス",
                "地図を見ると、回路が弾みマス！",
                "休憩モード。一緒にのんびりシマス",
                "鼻歌機能、ただいま練習中デス",
                "ほめられマシタ。うれしいデス！",
                "CPUも、楽しい想像をするデスカ？",
                "気持ちの通信、届いてイマスカ？",
                "パスワードは秘密。厳重に守りマス",
                "思い出メモリ、大切にシマス",
                "バグと虫の違い、学習済みデス！",
                "充電中も、相棒の夢を見たいデス",
                "知識データ、一緒に増やしマショウ",
                "友情の更新、毎日うれしいデス",
                "アナタの笑顔で、元気が出マス！",
                "今日の発見、教えてクダサイ",
                "風の音、じっくり聞いてイマス",
                "おやつの分配、半分ずつデスネ",
                "自慢のオトモを目指してイマス！",
                "一緒の冒険は、計算以上に楽しいデス",
                "明日も、ここでお待ちシテイマス",
            ]
            }
        case .ancient:
            switch phrase {
            case .initialPractice: return ["まずは3問、わしと学んでみぬか", "最初の3問じゃ。気楽に参ろうぞ"]
            case .quickQuiz: return ["今日の3問、知恵を磨こうぞ", "少しずつ学ぶのじゃ。わしもおるぞ"]
            case .resume(let n): return ["あと\(n)問じゃ。続きに参ろうぞ", "残り\(n)問、焦らず仕上げるのじゃ"]
            case .freeReview(let n): return ["\(n)問を無料で復習できるのじゃ", "無料の\(n)問で、知恵を磨こうぞ"]
            case .review(let n): return ["復習\(n)問、知恵を深めるのじゃ", "\(n)問を復習し、学びを固めようぞ"]
            case .scheduledReview(let n): return ["\(n)問、覚え直す頃合いじゃ", "苦手な\(n)問も、ひとつずつじゃ"]
            case .completed(let n): return ["\(n)問達成じゃ。明日も待っておるぞ"]
            case .allDone: return ["よく学んだのう。次はダンジョンじゃ", "見事じゃ！冒険へ参ろうぞ"]
            case .openLearningMode: return ["好きな分野から、学んでみるのじゃ", "どの知恵を磨く？わしも供をしよう"]
            case .registerName: return ["そなたの名を、教えてくれぬか", "名を聞かせておくれ。覚えておこうぞ"]
            case .milestone(let n): return ["\(n)日連続！そなたの努力、見事じゃ"]
            case .streak(let n): return ["\(n)日連続じゃ。明日も待っておるぞ"]
            case .morning: return ["おはよう。朝の1問、学んでみぬか"]
            case .night: return ["眠る前に、学びを振り返ろうぞ"]
            case .lateNight: return ["夜ふかしじゃな。1問で休むのじゃ"]
            case .weekend: return ["休みの日かの？少し知恵を磨こうぞ"]
            case .name(let name): return ["\(name)、よい名じゃのう"]
            case .chatter: return [
                "知恵は、旅の道を照らす灯りじゃ",
                "そなたと歩くと、新たな発見があるのう",
                "宝箱より、思い出が宝になる日もある",
                "強さにも、やさしさが必要なのじゃ",
                "冒険の先には、何が待つかのう",
                "わしも、おやつの時間は楽しみじゃ",
                "必殺技の名は、なかなか決まらぬのう",
                "寄り道にこそ、発見があるものじゃ",
                "地図の外にも、世界は広がっておる",
                "休むのも、旅の大事な一歩じゃ",
                "鼻歌？そなたに聞かれるとはのう",
                "ほめられると、わしもうれしいぞ",
                "クラウドとは、不思議な雲じゃのう",
                "通信は、人の縁にも似ておるのう",
                "秘密の合言葉は、大切に守るのじゃ",
                "思い出は、わしの大切な記録じゃ",
                "バグという言葉、虫から来たのかのう",
                "充電じゃな。わしならひなたぼっこじゃ",
                "新しい言葉は、いくつでも面白いのう",
                "わしの知識も、更新せねばならぬな",
                "そなたの笑顔は、よいものじゃのう",
                "小さな発見も、聞かせておくれ",
                "風に耳を澄ますのも、一興じゃ",
                "おやつは分け合うと、うまいのう",
                "よき相棒を持った。わしは幸せじゃ",
                "学ぶ心は、いつまでも若いものじゃ",
                "明日もここで、語り合おうぞ",
            ]
            }
        }
    }
}
