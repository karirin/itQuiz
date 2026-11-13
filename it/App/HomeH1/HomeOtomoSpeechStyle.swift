import Foundation

/// 語尾の置換ではなく、案内の意味ごとに書き分ける。件数や「無料」の案内も各口調で保持する。
enum HomeOtomoSpeechStyle: CaseIterable {
    case friendly, energetic, relaxed, elegant, ninja, brave, robot, ancient
    case scholarly, shy, playful, guardian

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
                "まめまる",
                "盆踊りコハク", "星鈴ミニベル",
                "お菓子職人クッキ", "白銀のテトラ", "虹環のミル",
            ]),
            (.energetic, [
                "ピョン吉", "ぴょこん", "ミッチー", "雷神太郎", "風神次郎",
                "白虎の子 ライ", "朱雀の雛 スザク丸", "節福うさぎ・こはる",
                "朝焼けのクオン", "彗星のリュミナ",
            ]),
            (.relaxed, [
                "もりこう", "うっさん", "幸福のパンダ", "玄武の童 ゲンブ",
                "灯クラゲ ルミ", "チョウチン魚 ピカリ",
                "桜灯のユラ", "流星灯ナギ", "静寂のカナタ",
            ]),
            (.elegant, [
                "キャット夫人", "宝石ガニ クリスタ", "白狐の福使い", "桜の精さくらん",
                "千年桜の主・桜姫", "星祭りの織姫", "贈り物の妖精リボン",
                "天輪のシエル", "黄昏のオルフェ", "万華鏡ヴェラ",
            ]),
            (.ninja, ["カゲロウ", "忍太", "影鮫 シャドウ", "雪原キツネ・フロスト"]),
            (.brave, [
                "ラオン", "ライム兄", "覚醒 ライム", "英雄デル",
                "レッドドラゴン", "ブルードラゴン", "レインボードラゴン",
                "大王烏賊 クラーケン", "金棒鬼ガルマ", "鬼王・焔牙",
                "夜空獣ホシガルマ", "花火龍・天華",
                "極光龍オーロリア",
            ]),
            (.robot, [
                "メカマウス", "メカドック", "メカベアー", "ロボン", "ロボノコ", "ロボカー",
                "バースト", "メカライオネル", "ロボ長 バーグ",
                "悪意ロボ ルーク", "究極完全体バーグ", "花時計ティック",
            ]),
            (.ancient, [
                "かみ蔵", "七福神 玉", "七福神 福天丸", "七福神 金満徳", "天狗丸",
                "阿修羅王", "不動明王", "毘沙門天", "天照大神", "月読命", "須佐之男命",
                "大国主命", "創世神イザナギ", "麒麟", "鳳凰", "応龍", "朱雀", "玄武",
                "青龍", "白虎", "黄龍", "古代海亀 グランシェル", "幽灯鯨 ファントム",
                "深淵海蛇 アビス", "海皇鎧魚 ダンクル", "深海王 リヴァイアス",
                "天秤のアストラ", "虚空のソラ", "星海王アウレリオ",
                "創世の極煌竜エーテル",
            ]),
            (.scholarly, ["キリキリン", "古代ロボ マーク", "星詠みポラリ", "時護神クロノア"]),
            (.shy, ["花びらモモン", "春風こもり", "メンダコ メロ", "雪だるまノエル"]),
            (.playful, ["屋台ねずみチュロ", "提灯ほたる", "影鬼クロベ", "水風船ぷくり"]),
            (.guardian, ["福鈴こま犬", "ヨロイエビ ガンゾ", "花守獣フロラ", "聖夜守護獣グラン"]),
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
        case .scholarly:
            switch phrase {
            case .initialPractice: return ["まずは3問。知識の探検を始めよう", "最初の3問、一緒に考えてみようか"]
            case .quickQuiz: return ["今日の3問、新しい発見が待ってるよ", "答えの理由も、一緒に探ってみよう"]
            case .resume(let n): return ["残り\(n)問。考察の続きといこう", "あと\(n)問、一緒に答えを探そう"]
            case .freeReview(let n): return ["無料の\(n)問で、理解を確かめよう", "\(n)問を無料で復習。発見があるかも"]
            case .review(let n): return ["復習\(n)問。理由まで考えてみよう", "\(n)問で、知識のつながりを探そう"]
            case .scheduledReview(let n): return ["\(n)問、記憶を確かめる頃合いだね", "苦手な\(n)問、仕組みから考えよう"]
            case .completed(let n): return ["\(n)問達成。よい発見はあったかな"]
            case .allDone: return ["学習完了。ダンジョンも探究しよう", "見事な成果だね。次は冒険の調査だ"]
            case .openLearningMode: return ["どの分野を探究してみようか？", "気になる分野が、探究の入り口だよ"]
            case .registerName: return ["キミの名前、記録してもいいかな？", "名前を教えて。一緒に探究したいな"]
            case .milestone(let n): return ["\(n)日連続！積み重ねは大きな力だね"]
            case .streak(let n): return ["\(n)日連続。明日も発見を探そう"]
            case .morning: return ["おはよう。朝の1問を考えてみよう"]
            case .night: return ["眠る前に、今日の発見を振り返ろう"]
            case .lateNight: return ["夜も深いね。1問で研究は休憩だ"]
            case .weekend: return ["休日かな？小さな探究はいかが？"]
            case .name(let name): return ["\(name)、覚えてもらえるとうれしいな"]
            case .chatter: return [
                "どうして？って考えるのが好きなんだ",
                "地図の余白にも、発見がありそうだね",
                "宝箱の鍵、仕組みが気になるなあ",
                "おやつの最適な配分、研究中なんだ",
                "キミの発見も、聞かせてほしいな",
                "知らないことがあると、わくわくする",
                "冒険の記録、いつか本にしたいな",
                "失敗も、大事な観察結果だと思うよ",
                "あの雲、どうしてあの形なんだろう",
                "鼻歌にも、法則があるのかな？",
                "相棒の笑顔は、研究より大切かもね",
                "ひと休みすると、ひらめくこともある",
                "CPUの中、いつか見学してみたいな",
                "データの旅路を、追いかけてみたい",
                "秘密の暗号、解くより守るのも大事だ",
                "メモリに思い出を整理しておこう",
                "ボクの仮説？キミとの冒険は楽しい",
                "遠回りにも、学べることがあるね",
                "わからないときは、図にしてみよう",
                "言葉の意味がわかると、道が開くね",
                "キミと考えると、発見が増えるんだ",
                "明日の探究も、キミと一緒がいいな",
            ]
            }
        case .shy:
            switch phrase {
            case .initialPractice: return ["は、はじめまして。一緒に3問どう？", "最初の3問…ボクもそばにいていい？"]
            case .quickQuiz: return ["今日の3問…一緒なら心強いな", "よ、よかったら3問やってみない？"]
            case .resume(let n): return ["あと\(n)問…ボクも応援してるよ", "残り\(n)問、そばで見守ってるね"]
            case .freeReview(let n): return ["\(n)問、無料で復習できるみたい…！", "無料の\(n)問…一緒にやってみよう"]
            case .review(let n): return ["復習\(n)問…焦らずやってみよう", "\(n)問の復習、ボクも付き合うね"]
            case .scheduledReview(let n): return ["\(n)問、そろそろ復習してみる…？", "苦手な\(n)問、一緒なら大丈夫…！"]
            case .completed(let n): return ["\(n)問できたね…！ボクもうれしい"]
            case .allDone: return ["全部できたね…！冒険も一緒にどう？", "おつかれさま…ダンジョン、行く？"]
            case .openLearningMode: return ["好きな分野…ボクも一緒に行きたいな", "どこから始める…？キミに任せるね"]
            case .registerName: return ["あの…キミの名前、聞いてもいい？", "な、名前を教えてくれたらうれしいな"]
            case .milestone(let n): return ["\(n)日連続…！すごいね、尊敬するな"]
            case .streak(let n): return ["\(n)日連続…明日も会えるとうれしい"]
            case .morning: return ["お、おはよう。朝の1問、一緒にどう？"]
            case .night: return ["寝る前の復習…ボクも付き合うね"]
            case .lateNight: return ["遅い時間だね…1問で休もうね"]
            case .weekend: return ["お休みかな…少しだけ勉強する？"]
            case .name(let name): return ["\(name)…呼んでくれると、うれしいな"]
            case .chatter: return [
                "キミが来るの、ちょっと待ってたんだ",
                "となり、座ってもいい…？",
                "宝箱を見つけたら…一緒に開けたいな",
                "おやつ、キミの分も持ってきたよ…！",
                "あの雲、ふわふわで気持ちよさそう",
                "冒険の準備…何度も確かめちゃうんだ",
                "キミの応援なら、小声でもがんばるよ",
                "鼻歌…き、聞こえてた？",
                "遠回りでも…キミとならうれしいな",
                "小さな花、見つけたんだ…見てみる？",
                "ほめられると…顔が熱くなるんだ",
                "強い敵は怖いけど…ひとりにしないよ",
                "パスワード…ボクも秘密は守るよ",
                "気持ちも通信できたら…便利かな",
                "思い出のメモリ、消したくないな",
                "ボクの勇気も…更新できるといいな",
                "小さな一歩でも…進めてるよね",
                "わからない言葉…一緒に調べたいな",
                "たまには休んでも…いいと思うんだ",
                "キミが笑うと…ボクも安心するよ",
                "自慢のオトモに…いつかなれるかな",
                "明日もここで…待っててもいい？",
            ]
            }
        case .playful:
            switch phrase {
            case .initialPractice: return ["にひひ！まずは3問、勝負しよ！", "最初の3問！知恵くらべの始まりさ"]
            case .quickQuiz: return ["今日の3問、ひらめき勝負といこう！", "にひひ、今日も頭の体操しちゃお！"]
            case .resume(let n): return ["あと\(n)問！続きが気になるでしょ？", "残り\(n)問、ゴールまで競争だ！"]
            case .freeReview(let n): return ["無料の\(n)問！おトクに再挑戦さ！", "\(n)問を無料で復習！今度こそだね"]
            case .review(let n): return ["復習\(n)問！今度は見破れるかな？", "\(n)問でリベンジ！にひひ、楽しみ！"]
            case .scheduledReview(let n): return ["\(n)問、忘れる前につかまえよう！", "苦手な\(n)問、攻略の作戦会議さ！"]
            case .completed(let n): return ["\(n)問クリア！にひひ、やるじゃん！"]
            case .allDone: return ["全部クリア！お宝探しに行こっか！", "にひひ、次はダンジョンで遊ぼう！"]
            case .openLearningMode: return ["どの分野にする？知恵くらべしよ！", "気になる分野、のぞいちゃおうよ！"]
            case .registerName: return ["キミの名前、こっそり教えてよ！", "なんて呼ぼう？名前が知りたいな！"]
            case .milestone(let n): return ["\(n)日連続！にひひ、すご腕だね！"]
            case .streak(let n): return ["\(n)日連続！明日も待ち合わせさ！"]
            case .morning: return ["おはよ！朝の1問で頭を起こそ！"]
            case .night: return ["寝る前の復習！夢でも解けるかな？"]
            case .lateNight: return ["夜ふかし発見！1問でおやすみさ"]
            case .weekend: return ["お休み？ちょっと知恵くらべしよ！"]
            case .name(let name): return ["\(name)、忘れないでよね！にひひ"]
            case .chatter: return [
                "宝箱より先に、おやつを探しちゃう！",
                "キミを驚かす作戦、考え中なのさ",
                "あの雲、おっきな綿あめに見える！",
                "寄り道したら、お宝があるかもよ？",
                "鼻歌の続き？にひひ、秘密だよ！",
                "かくれんぼなら、ちょっと得意さ！",
                "おやつは半分こ！大きさは公平にね",
                "冒険の地図に、落書きはしてないよ？",
                "必殺技の名前、長すぎちゃった！",
                "キミと歩くと、退屈する暇がないね",
                "背中は任せて！くすぐらないからさ",
                "ほめられたら、調子に乗っちゃうよ！",
                "バグ発見！って、虫眼鏡じゃ無理か！",
                "パスワードは、いたずらにも使わない",
                "クラウドの雲に、お宝を隠せるかな？",
                "ボクのひらめき、送信したいな！",
                "新しい知識も、お宝の一種だよね！",
                "失敗したら、次の作戦を考えよ！",
                "小さな発見も、先に見つけたいな！",
                "休憩も冒険！おやつの準備はいい？",
                "キミが笑った！作戦、大成功さ！",
                "明日も面白いこと、一緒に探そう！",
            ]
            }
        case .guardian:
            switch phrase {
            case .initialPractice: return ["最初の3問、私がそばで支えよう", "まずは3問。安心して挑んでおいで"]
            case .quickQuiz: return ["今日の3問、私も一緒に取り組もう", "焦らず3問。君の歩みを見守るよ"]
            case .resume(let n): return ["あと\(n)問。最後まで私が支えよう", "残り\(n)問、落ち着いて進もうか"]
            case .freeReview(let n): return ["\(n)問を無料で復習。私も付き添おう", "無料の\(n)問で、確かめてみようか"]
            case .review(let n): return ["復習\(n)問。君の挑戦を支えよう", "\(n)問の復習、ひとつずつ進もう"]
            case .scheduledReview(let n): return ["\(n)問、記憶を確かめる時が来たね", "苦手な\(n)問も、私と向き合おう"]
            case .completed(let n): return ["\(n)問達成。君を誇りに思うよ"]
            case .allDone: return ["よく学んだね。冒険でも君を守ろう", "学習完了。ダンジョンへお供しよう"]
            case .openLearningMode: return ["どの分野でも、私がそばにいるよ", "君の選ぶ道を、一緒に進もうか"]
            case .registerName: return ["君の名前を、聞かせてもらえるかな", "なんと呼ぼうか。名を教えておくれ"]
            case .milestone(let n): return ["\(n)日連続！君の努力を誇りに思う"]
            case .streak(let n): return ["\(n)日連続。明日も君を待っているよ"]
            case .morning: return ["おはよう。朝の1問を共に始めよう"]
            case .night: return ["眠る前の復習にも、私が付き添おう"]
            case .lateNight: return ["夜も遅いね。1問で体を休めよう"]
            case .weekend: return ["休日かな。無理なく少し学ぼうか"]
            case .name(let name): return ["\(name)、君を支える名でありたい"]
            case .chatter: return [
                "君の歩く速さに、私も合わせよう",
                "宝箱は、一緒に開けるとしようか",
                "風が強いね。私のそばを歩くといい",
                "おやつも忘れずに。私も楽しみだよ",
                "強い敵の前でも、君をひとりにしない",
                "背中は私に任せて、前を向いておいで",
                "寄り道もいいね。私も付き合おう",
                "君の笑顔が、私の力になるんだ",
                "冒険の地図、一緒に広げようか",
                "休む時間も、君には必要だよ",
                "小さな発見も、聞かせておくれ",
                "ほめられると、私も少し照れるね",
                "秘密のパスワード、私も守り抜こう",
                "大切な思い出は、消したくないね",
                "知識も、君を守る盾になるだろう",
                "ネットワークは、支え合う縁のようだ",
                "わからない言葉は、共に調べよう",
                "失敗しても、君の価値は変わらない",
                "雲の流れを眺めて、ひと息つこうか",
                "今日の一歩を、私は覚えているよ",
                "自慢の相棒でいられるよう努めよう",
                "明日もここで、君を待っているよ",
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

extension HomeOtomoSpeechStyle {
    /// 案内ごとに書き分け、無料枠とプレミアムの対象をどの口調でも保つ。
    func studyLines(for topic: HomeOtomoStudyTopic, isSubscribed: Bool) -> [String] {
        if isSubscribed && topic.requiresPremium && topic != .moreReview {
            return studyLines(for: topic == .unlimitedBookmarks ? .bookmarks : .glossary, isSubscribed: true)
        }
        switch (self, topic) {
        case (_, .story): return [topic.message, "次はどんな景色が待ってるかな？", "物語の続きを見に行ってみよう！"]
        case (_, .missionReward): return [topic.message, "ミッションのごほうび、受け取りに行こう！"]
        case (_, .chatter): return conversationLines
        case (.friendly, .theme): return ["気になるテーマ、いっしょに学ぼう！", "説明を読んで、テーマの3問に挑戦！"]
        case (.friendly, .bookmarks): return ["気になる問題はブックマークしよう！", "保存した問題、もう一度解いてみる？", "問題のしおり、復習の目印になるよ"]
        case (.friendly, .glossary): return ["知らない言葉、用語集で調べてみよ！", "今日の用語、ひとつ覚えてみない？", "用語の意味がわかると解きやすいよ"]
        case (.friendly, .unlimitedBookmarks): return ["気になる問題、もっと保存しておこう！", "復習したい問題、まとめて残しておこう"]
        case (.friendly, .moreReview): return ["いい調子！もっと復習問題を解こう！", "もう少し復習して、得意を増やそう！"]
        case (.friendly, .fullGlossary): return ["用語の意味、もっと詳しく読んでみよう", "全用語の解説で、理解を深めよう！"]
        case (.energetic, .theme): return ["テーマを選んで、いっくよー！", "気になるテーマを3問で練習だー！"]
        case (.energetic, .bookmarks): return ["気になる問題、しおりでキャッチ！", "保存した問題、もう一勝負だー！", "ブックマークで復習の準備だ！"]
        case (.energetic, .glossary): return ["用語集へ出発！言葉も覚えちゃお！", "今日の用語、ひとつゲットしよう！", "知らない言葉は、調べてスッキリ！"]
        case (.energetic, .unlimitedBookmarks): return ["気になる問題、どんどん保存しよう！", "復習の準備！もっと問題を残そう！"]
        case (.energetic, .moreReview): return ["復習の続き、もうひと勝負だー！", "いい調子！もっと問題に挑戦だ！"]
        case (.energetic, .fullGlossary): return ["全用語の解説、読んでみよう！", "用語の意味、もっと深く知っちゃお！"]
        case (.relaxed, .theme): return ["気になるテーマ、ゆっくり学ぼ〜", "説明から、のんびり始めよっか〜"]
        case (.relaxed, .bookmarks): return ["気になる問題に、しおりを挟も〜", "保存した問題、ゆっくり解き直そ〜", "ブックマーク、あとで読む目印だよ〜"]
        case (.relaxed, .glossary): return ["用語集、のんびり読んでみよ〜", "知らない言葉も、ひとつずつだよ〜", "今日の用語、ゆっくり覚えよっか〜"]
        case (.relaxed, .unlimitedBookmarks): return ["気になる問題、もっと残しておこ〜", "復習したい問題、まとめて保存しよ〜"]
        case (.relaxed, .moreReview): return ["もう少し、復習の続きをやろっか〜", "いい調子だね〜。もっと復習する？"]
        case (.relaxed, .fullGlossary): return ["用語の解説、もっと読んでみよ〜", "全用語を、のんびり学んでみよ〜"]
        case (.elegant, .theme): return ["お好きなテーマを選びましょう", "まずは説明から、読み進めましょう"]
        case (.elegant, .bookmarks): return ["気になる問題に、しおりはいかが？", "保存した問題を、解き直しましょう", "ブックマークで知識を整えましょう"]
        case (.elegant, .glossary): return ["用語集で、言葉を磨きませんか？", "今日の一語、ご一緒に学びましょう", "言葉の意味も、大切ですわね"]
        case (.elegant, .unlimitedBookmarks): return ["気になる問題を、もっと残しましょう", "復習に備えて、問題を保存しませんか"]
        case (.elegant, .moreReview): return ["よい調子ですわ。復習を続けましょう", "もう少し復習して、知識を磨きましょう"]
        case (.elegant, .fullGlossary): return ["全用語の解説、ご一緒にいかが？", "用語の理解を、もっと深めましょう"]
        case (.ninja, .theme): return ["気になるテーマで修行でござる！", "説明を読んで、3問に挑むでござる"]
        case (.ninja, .bookmarks): return ["気になる問題、しおりで確保でござる", "保存した問題、再挑戦でござる！", "ブックマークは復習の巻物でござる"]
        case (.ninja, .glossary): return ["用語集で、知恵を磨くでござる", "知らぬ言葉は、調べるでござる", "今日の一語、会得するでござる！"]
        case (.ninja, .unlimitedBookmarks): return ["気になる問題、さらに保存でござる", "復習の備えに、しおりで確保でござる"]
        case (.ninja, .moreReview): return ["復習の続き、いざ挑戦でござる！", "さらに問題を解き、鍛えるでござる"]
        case (.ninja, .fullGlossary): return ["全用語の解説、会得するでござる", "用語の知恵、さらに磨くでござる"]
        case (.brave, .theme): return ["相棒、気になるテーマに挑もうぜ！", "説明を読んで、3問で腕試しだぜ！"]
        case (.brave, .bookmarks): return ["気になる問題、しおりで押さえようぜ", "保存した問題、もうひと勝負だ！", "ブックマークは復習の装備だぜ！"]
        case (.brave, .glossary): return ["用語集で、知識の武器を増やそうぜ", "知らない言葉も、調べて攻略だ！", "今日の一語、オレと覚えようぜ！"]
        case (.brave, .unlimitedBookmarks): return ["気になる問題、もっと残そうぜ！", "復習の装備に、問題を保存しようぜ"]
        case (.brave, .moreReview): return ["いい調子だ相棒！もっと復習しようぜ", "復習の続き、もうひと勝負だ！"]
        case (.brave, .fullGlossary): return ["全用語の解説、一緒に読もうぜ！", "用語の知識、もっと鍛えようぜ！"]
        case (.robot, .theme): return ["学習テーマを選択シマショウ", "説明を確認。次は3問で練習デス"]
        case (.robot, .bookmarks): return ["気になる問題、しおりで保存デス", "保存した問題、再挑戦シマスカ？", "ブックマークで復習準備完了デス"]
        case (.robot, .glossary): return ["用語集、知識データを増やしマショウ", "知らない言葉の検索、開始シマスカ？", "本日の一語、学習シマショウ"]
        case (.robot, .unlimitedBookmarks): return ["気になる問題、追加で保存シマスカ？", "復習用の問題、まとめて保存デス"]
        case (.robot, .moreReview): return ["復習の続行、準備できてイマス！", "さらに問題を解いて、理解を確認デス"]
        case (.robot, .fullGlossary): return ["全用語の解説、学習シマショウ", "用語の理解を、さらに深めマショウ"]
        case (.ancient, .theme): return ["気になるテーマを選ぶとよいぞ", "説明の中に、学びの鍵があるのじゃ"]
        case (.ancient, .bookmarks): return ["気になる問題に、しおりを挟むのじゃ", "保存した問題を、再び解いてみぬか", "ブックマークは復習の道しるべじゃ"]
        case (.ancient, .glossary): return ["用語集で、言葉の知恵を深めようぞ", "知らぬ言葉を、ひとつ調べてみぬか", "今日の一語、わしと学ぼうぞ"]
        case (.ancient, .unlimitedBookmarks): return ["気になる問題を、もっと残そうぞ", "復習の備えに、しおりを挟むのじゃ"]
        case (.ancient, .moreReview): return ["よい調子じゃ。さらに復習しようぞ", "もう少し問題を解き、知恵を磨こうぞ"]
        case (.ancient, .fullGlossary): return ["全用語の解説、読んでみぬか", "用語の知恵、さらに深めようぞ"]
        case (.scholarly, .theme): return ["気になるテーマ、深掘りしてみよう", "説明を読んで、3問で理解を確かめよう"]
        case (.scholarly, .bookmarks): return ["気になる問題、しおりで記録しよう", "保存した問題で、理解を検証しよう", "ブックマークは、探究の記録だね"]
        case (.scholarly, .glossary): return ["用語集で、言葉の定義を確かめよう", "今日の一語、仕組みまで探究しよう", "似た用語の違いも、調べてみようか"]
        case (.scholarly, .unlimitedBookmarks): return ["気になる問題を、もっと記録しよう", "復習したい問題、まとめて残そうか"]
        case (.scholarly, .moreReview): return ["よい調子だね。復習を続けてみよう", "もっと問題を解いて、理解を確かめよう"]
        case (.scholarly, .fullGlossary): return ["全用語の解説を、探究してみよう", "用語の定義を、もっと詳しく確かめよう"]
        case (.shy, .theme): return ["気になるテーマ…一緒に学ぼうね", "説明からなら…きっとできるよ"]
        case (.shy, .bookmarks): return ["気になる問題…しおりを挟んでおく？", "保存した問題…一緒に解き直そう", "ブックマーク…復習の目印になるね"]
        case (.shy, .glossary): return ["あの…用語集、一緒に読んでみない？", "知らない言葉…ボクも調べたいな", "今日の一語…一緒に覚えてみよう"]
        case (.shy, .unlimitedBookmarks): return ["気になる問題…もっと残しておく？", "復習したい問題…一緒に保存しよう"]
        case (.shy, .moreReview): return ["いい調子だね…もっと復習してみる？", "もう少し問題を解こう…ボクもいるよ"]
        case (.shy, .fullGlossary): return ["全用語の解説…一緒に読んでみない？", "用語の意味…もっと詳しく知りたいな"]
        case (.playful, .theme): return ["気になるテーマ、攻略しちゃお！", "説明の中にヒント発見！3問やろ！"]
        case (.playful, .bookmarks): return ["気になる問題、しおりで捕獲しよ！", "保存した問題、リベンジしちゃお！", "ブックマークは、復習の宝の地図さ"]
        case (.playful, .glossary): return ["用語集で、言葉のお宝探ししよ！", "知らない言葉、正体を見破ろう！", "今日の一語、にひひ、覚えられる？"]
        case (.playful, .unlimitedBookmarks): return ["気になる問題、もっと捕まえよう！", "復習のお宝、どんどん保存しちゃお！"]
        case (.playful, .moreReview): return ["にひひ、もっと復習で勝負しよう！", "いい調子！続きの問題も見破ろう！"]
        case (.playful, .fullGlossary): return ["全用語の解説、お宝探ししよ！", "用語の正体、もっと見破ろうよ！"]
        case (.guardian, .theme): return ["君が選んだテーマを、共に学ぼう", "説明を読んで、理解を深めようか"]
        case (.guardian, .bookmarks): return ["気になる問題に、しおりを残そうか", "保存した問題、私と解き直そう", "ブックマークが復習の道を示すよ"]
        case (.guardian, .glossary): return ["用語集を、私と読んでみようか", "知らない言葉も、共に確かめよう", "今日の一語が、君を支える知識になる"]
        case (.guardian, .unlimitedBookmarks): return ["気になる問題を、もっと残そうか", "次の復習に備えて、問題を保存しよう"]
        case (.guardian, .moreReview): return ["よい調子だね。復習の続きを支えよう", "もう少し問題を解こう。私も一緒だよ"]
        case (.guardian, .fullGlossary): return ["全用語の解説、私と読んでみよう", "用語の理解を、共に深めようか"]
        }
    }

    var conversationLines: [String] {
        lines(for: .chatter, fallback: [
            "ボクね、ネットワークの問題がいちばん好き！",
            "CPUって、ボクの頭みたいなものかな？",
            "ITパスポート、キミなら絶対取れるよ！",
            // キミとの冒険や、オトモの日常。
            "キミと歩くと、いつもの道も冒険だね",
            "宝箱を見つけたら、一緒に開けようね！",
            "ボクの宝物？キミとの冒険の思い出だよ",
            "強い敵の前だと、ボクもちょっとドキドキ",
            "次の冒険、おやつも持っていこうよ！",
            "ボクもかっこいい必殺技、考え中なんだ",
            "キミのとなり、なんだか落ち着くんだ",
            "冒険の地図って、見てるだけでワクワク！",
            // ITの言葉から広がる、オトモらしい想像。
            "クラウドって聞くと、空を見ちゃうんだ",
            "ボクの気持ちも、キミに通信できたらなあ",
            "パスワードは秘密！ボクも口はかたいよ",
            "ボクのメモリ、楽しい思い出でいっぱい！",
            "バグって虫のこと？ちょっと探してくる！",
            "ボクがロボットなら、おやつで充電したい",
            "セキュリティの門番、ボクにもできるかな",
            "アップデートしたら、ボクも空を飛べる？",
            // 何気ないひとことや、相棒への親しみ。
            "さっきの雲、宝箱の形に見えたんだ！",
            "おやつを半分こするなら、大きい方あげる",
            "ボク、ほめられるとすぐうれしくなるんだ",
            "ひなたぼっこしてたら、眠くなっちゃった",
            "キミが来るまで、鼻歌うたってたんだ",
            "ボクの夢？キミの自慢のオトモになること",
            "たまにはのんびり、おしゃべりもいいね",
            "今日の小さな発見、ボクにも教えて！",
        ])
    }

    /// 雑談では機能の使い方を話し、実データを読まずに個人の苦手や保存件数を断定しない。
    var learningChatter: [String] {
        switch self {
        case .friendly: return ["苦手な分野も、ひとつずつでいいんだ", "まちがえた理由が、次のヒントだよ", "ブックマークは、未来のキミへのメモ", "しおりの問題、あとで解くと発見かも", "用語をひとつ覚えると、世界が広がる", "似ている用語、違いを探すのも楽しい"]
        case .energetic: return ["苦手な分野も、いつか得意にしよう！", "まちがえたって、次への助走だ！", "ブックマークは復習のスタート地点！", "しおりの問題、次こそクリアだ！", "用語をひとつ、知識に追加だー！", "似た用語の違い、見つけちゃおう！"]
        case .relaxed: return ["苦手な分野も、ゆっくりでいいよ〜", "まちがえた理由、少しずつ考えよ〜", "ブックマーク、未来へのメモだね〜", "しおりの問題、あとで眺めよっか〜", "用語もひとつずつ、覚えていこ〜", "似た用語、ゆっくり比べてみよ〜"]
        case .elegant: return ["苦手な分野も、丁寧に磨きたいですわ", "まちがえた理由も、大切な学びですわ", "ブックマークは、知識のしおりですわ", "保存した問題は、復習の宝石ですわね", "新しい用語は、知識を彩りますわ", "似た用語の違いも、味わい深いですわ"]
        case .ninja: return ["苦手な分野こそ、修行の好機でござる", "失敗の理由にも、秘訣があるでござる", "ブックマークは、復習の巻物でござる", "しおりを挟めば、再挑戦できるでござる", "用語もひとつずつ、会得でござる", "似た用語も、見分けるでござる"]
        case .brave: return ["苦手な分野も、相棒となら挑めるぜ", "まちがえた理由が、次の武器になるぜ", "ブックマークは、復習の装備だな", "しおりの問題、次は勝てるといいな", "用語も知っておくと、心強いぜ！", "似た用語の違い、見極めようぜ！"]
        case .robot: return ["苦手分野も、ひとつずつ学習デス", "まちがえた理由も、重要なデータデス", "ブックマークは、復習の目印デス", "保存した問題で、理解を確認デス", "用語の学習、知識データが増えマス", "似た用語の違いも、確認シマショウ"]
        case .ancient: return ["苦手な分野も、学べば道が開けるぞ", "まちがいの理由にも、知恵があるのじゃ", "ブックマークは、未来の道しるべじゃ", "保存した問題が、学びの種になるのう", "ひとつの用語も、大切な知恵じゃ", "似た用語を比べるのも、一興じゃのう"]
        case .scholarly: return ["苦手な分野は、探究の種になるんだ", "まちがえた理由、仮説を立ててみよう", "ブックマークは、知識の観察ノートだ", "保存した問題は、あとで検証できるね", "用語の定義を知ると、理解が進むね", "似た用語の違いこそ、探究しがいがある"]
        case .shy: return ["苦手な分野…ボクにもあるんだ", "まちがえても…一緒に考えようね", "ブックマーク…未来へのメモだね", "しおりの問題…また挑戦できるね", "知らない用語…一緒に調べたいな", "似た用語って…ちょっと迷うよね"]
        case .playful: return ["苦手な分野、攻略すると気持ちいいね", "まちがえた理由に、お宝があるかも！", "ブックマークは、復習のお宝リストさ", "しおりの問題、次こそ見破りたいね", "知らない用語、正体が気になるな！", "似た用語、見分けるのも知恵くらべさ"]
        case .guardian: return ["苦手な分野も、君の歩幅で進めばいい", "まちがえた理由は、共に考えよう", "ブックマークが、学びの道を守るよ", "保存した問題は、次の挑戦の支えだね", "用語を知ることも、君の力になるよ", "似た用語も、落ち着いて確かめよう"]
        }
    }

    /// 用語集への誘いだけでなく、短い豆知識も会話に混ぜる。
    var terminologyChatter: [String] {
        switch self {
        case .friendly: return ["1バイトは8ビット。小さな知識だね", "CPUは命令を処理する役目なんだ", "LANは、近い範囲のネットワークだよ", "バックアップは、データの控えだよ"]
        case .energetic: return ["8ビットで1バイト！覚えちゃお！", "CPUは命令を処理！大活躍だね！", "LANは近い範囲のネットワークだ！", "バックアップでデータの控えを確保！"]
        case .relaxed: return ["8ビットで1バイト、少しずつだね〜", "CPUは命令を処理してるんだよ〜", "LANは近い範囲のネットワークだよ〜", "バックアップはデータの控えだよ〜"]
        case .elegant: return ["1バイトは8ビット、覚えたいですわね", "CPUは命令を処理する役目ですわ", "LANは近い範囲のネットワークですわ", "バックアップはデータの控えですわ"]
        case .ninja: return ["1バイトは8ビットでござる", "CPUは命令を処理するでござる", "LANは近い範囲のネットワークでござる", "バックアップはデータの控えでござる"]
        case .brave: return ["8ビットで1バイト！覚えとこうぜ", "CPUは命令を処理する役目だぜ", "LANは近い範囲のネットワークだぜ", "バックアップはデータの控えだ、相棒"]
        case .robot: return ["1バイトは8ビット。記録シマシタ", "CPUは命令を処理する役目デス", "LANは近い範囲のネットワークデス", "バックアップはデータの控えデス"]
        case .ancient: return ["1バイトは8ビット。知恵が増えたのう", "CPUは命令を処理する役目なのじゃ", "LANは近い範囲のネットワークじゃ", "バックアップはデータの控えなのじゃ"]
        case .scholarly: return ["1バイトは8ビット。単位も大切だね", "CPUは命令を処理。仕組みが面白いね", "LANは近い範囲のネットワークなんだ", "バックアップはデータの控えと覚えよう"]
        case .shy: return ["1バイトは8ビット…覚えられたかも", "CPUは命令を処理するんだって…！", "LANは近い範囲のネットワークだね…", "バックアップはデータの控え…安心だね"]
        case .playful: return ["8ビットで1バイト！知ってた？", "CPUは命令を処理！忙しそうだね", "LANは近い範囲のネットワークなのさ", "バックアップはデータの控え！備えさ"]
        case .guardian: return ["1バイトは8ビット。一緒に覚えよう", "CPUは命令を処理して支えているよ", "LANは近い範囲のネットワークだね", "バックアップはデータの控えになるよ"]
        }
    }
}
