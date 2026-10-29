import Foundation

/// Chapters 3–5 share presentation rules; their identifiers and stage order are durable save data.
struct StoryChapter: Identifiable {
    let id: Int
    let title: String
    let subtitle: String
    let symbol: String
    let restTitle: String
    let ending: String
    let scenes: [ChapterScene]
    let encounters: [ChapterEncounter]

    var background: String { "StoryChapter\(id)Background" }
    var stages: [ChapterStage] {
        [.scene(scenes[0]), .scene(scenes[1]), .battle(encounters[0]),
         .scene(scenes[2]), .scene(scenes[3]), .scene(scenes[4]), .battle(encounters[1]),
         .scene(scenes[5]), .scene(scenes[6]), .battle(encounters[2]),
         .scene(scenes[7]), .scene(scenes[8])]
    }
    static let all = [desert, mountains, capital]
    static func chapter(_ number: Int) -> Self? { all.first { $0.id == number } }

    private static let desert = StoryChapter(
        id: 3, title: "砂に埋もれた遺跡", subtitle: "消せなかった名前", symbol: "building.columns.fill",
        restTitle: "オアシスで休んでHPを全回復", ending: "砂の下で眠っていた名前が、もう一度、声になった。",
        scenes: [
            .init(id: "arrival", title: "白い日誌の行き先", location: "砂の国・隊商の宿", lines: [
                .init(.narrator, "港から三日。白い航海日誌を持って、砂の国の隊商宿に着いた。"),
                .init(.character("記録係のサラ"), "三年前の救助船？　乗船名簿は地下の図書遺跡にあるはずよ。"),
                .init(.companion, "その日のページだけ、何も書かれていないんだ。"),
                .init(.character("サラ"), "ここでも同じことが起きてる。石碑から人の名前だけが消えていくの。"),
                .init(.narrator, "宿の壁には、文字の抜けた家族の記録がかかっていた。サラは空いた一行を指でなぞった。"),
                .init(.character("サラ"), "祖母が呼んでいた名前を、まだ私が覚えているうちに取り戻したい。")]),
            .init(id: "witness", title: "名前を食べる砂", location: "遺跡へ続く砂丘", monster: "sand", lines: [
                .init(.narrator, "遺跡への道で、砂粒が集まって小さな獣になった。背中に、名札の欠片が混じっている。"),
                .init(.companion, "あの欠片、宿の石碑と同じ色だ。"),
                .init(.character("サラ"), "忘れ砂だわ。何も確かめずに進むと、道の名前まで消してしまう。"),
                .init(.companion, "知っていることを一つずつ確かめよう。砂に持っていかれないように。")]),
            .init(id: "firstProof", title: "同じ名前の二人", location: "遺跡の入口", lines: [
                .init(.narrator, "砂から取り戻した欠片には、『トワ』と刻まれていた。"),
                .init(.character("サラ"), "祖母が話していた人の名前よ。でも、こっちの石にも同じ名前がある。"),
                .init(.companion, "同じ名前だから、同じ人……とは限らないね。"),
                .init(.narrator, "二枚には、それぞれ『鐘守』『製本師』と違う仕事が刻まれていた。"),
                .init(.companion, "名前だけじゃなく、何をした人かも残そう。取り違えないように。")]),
            .init(id: "archive", title: "砂の下の図書室", location: "地下の記録庫", lines: [
                .init(.narrator, "階段の下には、土の壺に収められた記録が、何百と並んでいた。"),
                .init(.character("サラ"), "紙に書いたものと、石に刻んだもの。二つずつ残してある。"),
                .init(.companion, "片方が消えても、もう片方と照らし合わせられるんだ。"),
                .init(.narrator, "救助船の名簿には『製本師トワ。王都の記録院へ』とあった。白い航海日誌と同じ日付だった。"),
                .init(.character("サラ"), "それなのに、日誌の方は白い。誰かが、記録を片方だけ消したのね。")]),
            .init(id: "secondProof", title: "壺を守るもの", location: "記録庫の回廊", monster: "scarab", lines: [
                .init(.narrator, "名簿の壺を持ち上げると、陶片を背負った大きな甲虫が通路をふさいだ。"),
                .init(.character("サラ"), "昔の見張りだわ。大切な記録を持ち出させないために置かれたの。"),
                .init(.companion, "勝手に持って帰るんじゃない。何が起きたか、確かめたいんだ。"),
                .init(.narrator, "甲虫の翅に青い光が走った。問いに答えれば、通してくれそうだ。")]),
            .init(id: "decision", title: "消した人の手紙", location: "製本師の小部屋", lines: [
                .init(.narrator, "奥の部屋に、トワが残した封筒があった。宛名は『鐘守レンへ』。"),
                .init(.voice("トワの手紙"), "白紙にすれば、つらい記憶も軽くなる。そう思って、この栞を作りました。"),
                .init(.voice("トワの手紙"), "でも、消した名前を呼ぶ人まで、忘れてしまうとは知りませんでした。王都へ戻って直します。"),
                .init(.companion, "あの栞……森の日誌に挟まっていたものと、同じ形だ。"),
                .init(.character("サラ"), "記録庫の守り手なら、栞を作った日のことを覚えているかもしれない。")]),
            .init(id: "guardian", title: "名前のない守り手", location: "図書遺跡の最深部", monster: "guardian", lines: [
                .init(.narrator, "砂岩の大きな守り手が、空白の石板を胸に抱いていた。"),
                .init(.character("砂碑の守り手"), "名を消せば、争いも消える。誰も傷つかない。"),
                .init(.character("サラ"), "でも、その人がいたことまで消さないで。私たちが確かめて、書き直すから。"),
                .init(.companion, "白いところを、想像で埋めたりしない。一緒に確かめよう。")]),
            .init(id: "restored", title: "サラが読んだ名前", location: "夕暮れの石碑広場", lines: [
                .init(.narrator, "守り手が石板を開いた。消えていた名前が、一つずつ砂の光になって戻っていく。"),
                .init(.character("サラ"), "『鐘守レン。大嵐の避難鐘を鳴らした人』……祖母が、ずっと感謝していた人。"),
                .init(.companion, "製本師トワとは、別の人だったね。"),
                .init(.narrator, "サラは紙と石、両方に名前を写した。日付印を押してから、小さく頭を下げた。"),
                .init(.character("サラ"), "確かめたのは今日。忘れないように、私の名前も添えておくね。")]),
            .init(id: "departure", title: "止まった鐘への道", location: "山越えの隊商路", lines: [
                .init(.narrator, "トワの手紙の裏には、山の工房へ歯車の修理を頼んだ控えがあった。"),
                .init(.character("サラ"), "レンさんの避難鐘を直そうとしていたみたい。王都へ行く前に、山の工房に寄って。"),
                .init(.companion, "消えた名前と、止まった鐘。同じ日のことが、少しずつつながってきた。"),
                .init(.narrator, "砂の国を出るとき、宿の石碑には、もう空いた行がなかった。")])
        ], encounters: [
            .init(chapter: 3, id: "sand", title: "忘れ砂のこぎつね", location: "砂丘の道", hp: 90, attack: 20),
            .init(chapter: 3, id: "scarab", title: "陶片のスカラベ", location: "記録庫の回廊", hp: 120, attack: 20),
            .init(chapter: 3, id: "guardian", title: "砂碑の守り手", location: "図書遺跡の最深部", hp: 210, attack: 25)
        ])

    private static let mountains = StoryChapter(
        id: 4, title: "歯車の山脈", subtitle: "一秒先を信じて", symbol: "gearshape.2.fill",
        restTitle: "山の工房で休んでHPを全回復", ending: "止まっていた鐘が、山の向こうの今日を知らせた。",
        scenes: [
            .init(id: "arrival", title: "鳴らない正午", location: "歯車の山脈・山麓の工房", lines: [
                .init(.narrator, "山に着いたのは昼前だった。正午になっても、時計塔の鐘は鳴らなかった。"),
                .init(.character("見習い職人のコハク"), "針は動くんだ。でも、鐘の手前でいつも同じ歯車が戻ってしまう。"),
                .init(.companion, "砂の国から、修理の控えを持ってきたよ。鐘守レンさんの鐘のこと、知ってる？"),
                .init(.character("コハク"), "師匠だよ。三年前の嵐から、山頂の工房にこもったままなんだ。"),
                .init(.narrator, "コハクは、毎日つけている点検帳を開いた。同じ不具合が、何ページも続いていた。")]),
            .init(id: "witness", title: "迷子のねじ", location: "風車の登山道", monster: "moth", lines: [
                .init(.narrator, "登山道をふさぐ蛾が、羽根につけた小さなねじを鳴らした。"),
                .init(.character("コハク"), "工房から飛び出した部品たちだ。手順が混ざって、帰り道が分からなくなってる。"),
                .init(.companion, "順番を一つずつ確かめて、戻る道を作ってあげよう。"),
                .init(.narrator, "羽根の歯車が回り、最初の問いが浮かび上がった。")]),
            .init(id: "firstProof", title: "逆向きの矢印", location: "風車の休憩小屋", lines: [
                .init(.narrator, "ねじを受け取ったコハクが、点検帳に小さな丸をつけた。"),
                .init(.character("コハク"), "全部壊れてると思ってた。でも、ここまでは動くんだ。"),
                .init(.companion, "動く場所と、止まる場所を分けて調べよう。"),
                .init(.narrator, "風車の矢印は一枚だけ逆を向いていた。直すと、山頂へ渡る昇降橋がゆっくり下りてきた。")]),
            .init(id: "archive", title: "届いていた警報", location: "中継鐘の記録室", lines: [
                .init(.narrator, "記録室には、三年前の警報が届いた時刻が残っていた。"),
                .init(.character("コハク"), "師匠は、鐘を鳴らすのが遅れたから船が戻れなかったって言ってた。"),
                .init(.companion, "この記録だと、鐘は嵐の前に鳴っているよ。"),
                .init(.narrator, "その隣には、壊れた受信機の記録があった。避難完了の返事だけが、ここで途切れている。"),
                .init(.companion, "知らせが届かなかったんだ。ナギたちが助かっていたことも、きっと知らない。")]),
            .init(id: "secondProof", title: "眠らない修理番", location: "昇降橋の機関室", monster: "golem", lines: [
                .init(.narrator, "橋の機関室で、修理用の人形が同じ歯車を何度も外していた。"),
                .init(.character("コハク"), "『直るまで続ける』しか教えてもらってないんだね。"),
                .init(.companion, "直ったかを確かめる手順も必要なんだ。ここで止まっていいって、伝えよう。"),
                .init(.narrator, "人形が工具を下ろし、胸の点検窓を開いた。")]),
            .init(id: "decision", title: "失敗しない一秒", location: "山頂の工房", lines: [
                .init(.character("鐘守レン"), "また鐘を鳴らして、誰かを間に合わせられなかったら……私は、もう耐えられない。"),
                .init(.narrator, "レンの机には、トワから届いた白い栞と、止まった受信機が置かれていた。"),
                .init(.character("コハク"), "師匠。この記録、一緒に見て。あの日、鐘はちゃんと鳴っていたんだよ。"),
                .init(.companion, "海でナギに会ったよ。救助された人たちは、生きて帰っている。"),
                .init(.narrator, "レンは受信機に手を伸ばした。けれど背後の巨大な歯車が、低くうなって回り始めた。")]),
            .init(id: "guardian", title: "止まるための機械", location: "時計塔の心臓部", monster: "guardian", lines: [
                .init(.character("停刻の機工竜"), "次へ進めば、また失う。今の一秒を守り続ける。"),
                .init(.character("レン"), "あれは私の願いだ。失敗する前で止まっていてほしいと、願ってしまった。"),
                .init(.character("コハク"), "動かしたあとも点検するよ。一人で全部引き受けなくていいんだ。"),
                .init(.companion, "間違えたら、確かめて直せる。次の一秒へ進もう。")]),
            .init(id: "restored", title: "今日の鐘", location: "山頂の時計塔", lines: [
                .init(.narrator, "機工竜の胸から白い栞が抜け落ちた。レンが歯車を一つずつ確かめ、最後の軸を押し込む。"),
                .init(.narrator, "山じゅうに、少し不ぞろいな鐘の音が響いた。"),
                .init(.character("レン"), "三年も、返事を聞かずにいたのか。……今度は私から、聞きに行こう。"),
                .init(.character("コハク"), "その間の点検は任せて。戻ったら、この音も一緒に調整しよう。"),
                .init(.companion, "完璧な音じゃなくても、ちゃんと向こうへ届いているね。")]),
            .init(id: "departure", title: "王都からの請求書", location: "王都へ下る街道", lines: [
                .init(.narrator, "レンが、トワの工房の住所を教えてくれた。王都の記録院の向かいだという。"),
                .init(.character("レン"), "この請求書も持っていってくれ。白紙の栞が百枚、王都へ納められている。"),
                .init(.companion, "百枚……森と海と遺跡だけじゃなかったんだ。"),
                .init(.narrator, "請求書には『未払いの記録整理』とあった。王都の空に、白い紙が舞っているのが見えた。")])
        ], encounters: [
            .init(chapter: 4, id: "moth", title: "ねじ羽の蛾", location: "風車の登山道", hp: 120, attack: 20),
            .init(chapter: 4, id: "golem", title: "くり返す修理番", location: "昇降橋の機関室", hp: 150, attack: 25),
            .init(chapter: 4, id: "guardian", title: "停刻の機工竜", location: "時計塔の心臓部", hp: 240, attack: 25)
        ])

    private static let capital = StoryChapter(
        id: 5, title: "商人たちの王都", subtitle: "白紙にしない約束", symbol: "building.2.fill",
        restTitle: "市場の宿で休んでHPを全回復", ending: "失敗も約束も残したまま、王都は新しい朝を迎えた。",
        scenes: [
            .init(id: "arrival", title: "安すぎる市場", location: "王都・朝の市場", lines: [
                .init(.narrator, "王都の市場は人であふれていた。けれど品物を手渡した商人が、困った顔をした。"),
                .init(.character("商人のリオ"), "お代は……もらったっけ。帳簿が、また真っ白だ。"),
                .init(.companion, "白い栞が挟まっている。ここにもあるんだ。"),
                .init(.character("リオ"), "代金の話でもめないようにって、記録院が配ったんだよ。最初は助かった。でも今は、何を約束したかまで分からない。"),
                .init(.narrator, "リオは一枚だけ残った受取票を、大切そうにポケットから出した。")]),
            .init(id: "witness", title: "消えた受取票", location: "市場の石畳", monster: "mimic", lines: [
                .init(.narrator, "受取票へ手を伸ばすと、小さな金庫の魔物が飛び出した。口の中で、白い紙が舞っている。"),
                .init(.character("リオ"), "あいつだ！　店から店へ回って、受取票を飲みこんでいくんだ。"),
                .init(.companion, "記録がなければ、確かめることもできない。返してもらおう。"),
                .init(.narrator, "金庫が錠前を鳴らして、問いを投げかけてきた。")]),
            .init(id: "firstProof", title: "二枚で一つの約束", location: "リオの店", lines: [
                .init(.narrator, "取り戻した受取票には、リオとお客さんの二人の印があった。"),
                .init(.character("リオ"), "お客さんにも同じものを渡したんだ。向こうの控えが残っているか、聞いてくるよ。"),
                .init(.companion, "二人で確かめられる約束なら、どちらかだけが勝手に変えられないね。"),
                .init(.narrator, "戻ったリオが、同じ金額の控えを並べた。代金は支払い済みだった。二人とも、ほっとして笑った。")]),
            .init(id: "archive", title: "製本師の告白", location: "記録院前・トワの工房", lines: [
                .init(.character("製本師トワ"), "栞を作ったのは私です。嵐の記憶で苦しむ人に、休んでほしかった。"),
                .init(.companion, "森の日誌も、航海日誌も、あなたの栞で白くなっていたんだね。"),
                .init(.character("トワ"), "自分の失敗を消したくて、私自身の乗船記録まで消してしまった。被害を確かめるのが怖かったんです。"),
                .init(.character("トワ"), "記録院長は、争いそのものを消せると考えました。今夜、王都じゅうの帳簿に栞を使うつもりです。"),
                .init(.companion, "一緒に止めよう。ここまで来て、確かめられたことを、全部持って。")]),
            .init(id: "secondProof", title: "誰も読めない帳簿", location: "記録院の回廊", monster: "ledger", lines: [
                .init(.narrator, "記録院へ入ると、書棚から分厚い帳簿が飛び出し、紙の帯で扉を縛った。"),
                .init(.character("トワ"), "消えた記録が集まっている。持ち主のところへ、戻さなくては。"),
                .init(.companion, "答えが分からないときは、確かめればいい。分からないまま、白紙にはしない。"),
                .init(.narrator, "帳簿のページが開き、紙の帯に最初の問いが現れた。")]),
            .init(id: "decision", title: "争いのない街", location: "記録院・最上階", lines: [
                .init(.character("記録院長エド"), "借金も失敗も忘れれば、誰も争わずに済む。この街を見ただろう。"),
                .init(.character("リオ"), "約束を忘れたら、お礼も言えないよ。払ってくれた人に、もう一度請求するところだった。"),
                .init(.character("トワ"), "消す範囲を広げれば、つらさだけを選んで消すことは、もうできません。"),
                .init(.companion, "森では朝が止まり、海では返事が届かなくなった。それでも、残った記録を一緒に確かめて、先へ進めたよ。"),
                .init(.narrator, "院長が黙りこんだ瞬間、百枚の栞が宙へ浮かび、一つの大きな影になった。")]),
            .init(id: "guardian", title: "すべてを白くするもの", location: "王都の記録塔", monster: "guardian", lines: [
                .init(.character("白紙の司書"), "記録があるから傷つく。ならば、今日も、明日も、何も残さなければいい。"),
                .init(.character("トワ"), "私の間違いまで、なかったことにはしないで。直すために、ここへ来たんです。"),
                .init(.character("リオ"), "受取票は僕が守る。きみたちは、あいつに答えを届けて！"),
                .init(.companion, "砂の国の名前も、山の鐘も、ちゃんと残っている。この先だって、書き足していけるんだ。")]),
            .init(id: "restored", title: "消さずに書き直す", location: "朝の市場広場", lines: [
                .init(.narrator, "白紙の司書がほどけると、紙片はそれぞれの帳簿へ帰っていった。"),
                .init(.character("エド"), "私は、争いを解決する手間から逃げていたのかもしれない。消した記録を、持ち主と一緒に調べ直そう。"),
                .init(.character("トワ"), "栞は回収します。消えたことがあるページには、そのことも書き残します。"),
                .init(.character("リオ"), "直したら、直した日と二人の印をつけよう。それなら、あとから来た人にも分かる。"),
                .init(.narrator, "旅帳に日付印を押した。市場の鐘が鳴る。山の工房から届いた、新しい鐘の音だった。")]),
            .init(id: "departure", title: "五つの土地の便り", location: "王都・旅人の郵便窓口", lines: [
                .init(.narrator, "郵便窓口で、ミナからの便りを受け取った。森の主とナギが、新しい橋を直しているらしい。"),
                .init(.voice("サラの便り"), "名前を写した記録を、隣の町にも預けました。私も、確かめた人の一人です。"),
                .init(.voice("コハクの便り"), "師匠は海へ出かけました。鐘は毎日、点検しています。今日はよく響きます。"),
                .init(.companion, "同じ今日をくり返していた森から、ずいぶん遠くまで来たね。"),
                .init(.narrator, "旅帳には五つの土地の日付が並んでいた。白いままの次のページには、まだ何も書かなくてよかった。"),
                .init(.companion, "次のことは、次に確かめよう。まずは、みんなに返事を書こうか。")])
        ], encounters: [
            .init(chapter: 5, id: "mimic", title: "受取票ミミック", location: "市場の石畳", hp: 150, attack: 20),
            .init(chapter: 5, id: "ledger", title: "さまよう大帳簿", location: "記録院の回廊", hp: 180, attack: 25),
            .init(chapter: 5, id: "guardian", title: "白紙の司書", location: "王都の記録塔", hp: 270, attack: 25)
        ])
}

struct ChapterScene: Identifiable {
    let id: String
    let title: String
    let location: String
    var monster: String? = nil
    let lines: [AdventureStoryLine]
}

struct ChapterEncounter: Codable, Equatable, Identifiable {
    let chapter: Int
    let id: String
    let title: String
    let location: String
    let hp: Int
    let attack: Int
    var artwork: String { "StoryChapter\(chapter)Monster_\(id)" }
    var isBoss: Bool { id == "guardian" }
}

enum ChapterStage {
    case scene(ChapterScene)
    case battle(ChapterEncounter)
}
