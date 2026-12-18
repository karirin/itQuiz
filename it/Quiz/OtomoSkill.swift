import Foundation

enum OtomoSkill: String, CaseIterable, Codable {
    case necky = "ネッキー"
    case pyonkichi = "ピョン吉"
    case luika = "ルイーカ"
    case moriko = "もりこう"
    case ussan = "うっさん"
    case kirikirin = "キリキリン"
    case kagerou = "カゲロウ"
    case lime = "ライム"
    case raon = "ラオン"
    case redDragon = "レッドドラゴン"
    case blueDragon = "ブルードラゴン"
    case rainbowDragon = "レインボードラゴン"
    case ninta = "忍太"
    case pyokon = "ぴょこん"
    case kamizo = "かみ蔵"
    case catMadam = "キャット夫人"
    case mitchy = "ミッチー"
    case limeBrother = "ライム兄"
    case happyPanda = "幸福のパンダ"
    case heroDel = "英雄デル"
    case awakenedLime = "覚醒 ライム"
    case tama = "七福神 玉"
    case fukuten = "七福神 福天丸"
    case kinmantoku = "七福神 金満徳"
    case mechaMouse = "メカマウス"
    case mechaDog = "メカドック"
    case mechaBear = "メカベアー"
    case robon = "ロボン"
    case robonoko = "ロボノコ"
    case robocar = "ロボカー"
    case burst = "バースト"
    case ancientMark = "古代ロボ マーク"
    case mechaLionel = "メカライオネル"
    case chiefBerg = "ロボ長 バーグ"
    case luke = "悪意ロボ ルーク"
    case ultimateBerg = "究極完全体バーグ"
    case tengumaru = "天狗丸"
    case shinryushi = "神龍子"
    case raijin = "雷神太郎"
    case fujin = "風神次郎"
    case ashura = "阿修羅王"
    case fudo = "不動明王"
    case bishamon = "毘沙門天"
    case amaterasu = "天照大神"
    case tsukuyomi = "月読命"
    case susanoo = "須佐之男命"
    case okuninushi = "大国主命"
    case izanagi = "創世神イザナギ"
    case youngSouryu = "蒼龍の子 ソウ"
    case youngByakko = "白虎の子 ライ"
    case youngSuzaku = "朱雀の雛 スザク丸"
    case youngGenbu = "玄武の童 ゲンブ"
    case kirin = "麒麟"
    case phoenix = "鳳凰"
    case oryu = "応龍"
    case suzaku = "朱雀"
    case genbu = "玄武"
    case seiryu = "青龍"
    case byakko = "白虎"
    case huanglong = "黄龍"
    case lumi = "灯クラゲ ルミ"
    case mero = "メンダコ メロ"
    case pikari = "チョウチン魚 ピカリ"
    case ganzo = "ヨロイエビ ガンゾ"
    case crista = "宝石ガニ クリスタ"
    case shadowShark = "影鮫 シャドウ"
    case granshell = "古代海亀 グランシェル"
    case phantom = "幽灯鯨 ファントム"
    case kraken = "大王烏賊 クラーケン"
    case abyss = "深淵海蛇 アビス"
    case dunkle = "海皇鎧魚 ダンクル"
    case levias = "深海王 リヴァイアス"
    case redOniLime = "赤鬼ライム"
    case mamemaru = "まめまる"
    case komainu = "福鈴こま犬"
    case ehomakiPanda = "恵方巻きパンダ"
    case koharu = "節福うさぎ・こはる"
    case beanMechaMouse = "豆まきメカマウス"
    case kurobe = "影鬼クロベ"
    case oniRaijin = "雷鬼・雷神太郎"
    case whiteFox = "白狐の福使い"
    case maskLumi = "鬼面クラゲ・ルミ"
    case gateSeiryu = "鬼門の青龍"
    case garuma = "金棒鬼ガルマ"
    case enga = "鬼王・焔牙"
    case schoolLime = "新入生ライム"
    case sakuran = "桜の精さくらん"
    case momon = "花びらモモン"
    case flowerCat = "花守りのキャット夫人"
    case komori = "春風こもり"
    case schoolMechaMouse = "新入生メカマウス"
    case tick = "花時計ティック"
    case sakuraFujin = "桜風神次郎"
    case yura = "桜灯のユラ"
    case flowerMero = "花灯りメンダコ・メロ"
    case sakuraPhoenix = "桜舞う鳳凰"
    case flora = "花守獣フロラ"
    case sakurahime = "千年桜の主・桜姫"
    case goldfishLime = "金魚ライム"
    case hotaru = "提灯ほたる"
    case churo = "屋台ねずみチュロ"
    case stallPanda = "屋台パンダ"
    case kohaku = "盆踊りコハク"
    case lanternDog = "提灯メカドック"
    case pukuri = "水風船ぷくり"
    case festivalRaijin = "祭りの雷神太郎"
    case orihime = "星祭りの織姫"
    case scoopMero = "金魚すくいメロ"
    case nightSuzaku = "夜空の朱雀"
    case hoshigaruma = "夜空獣ホシガルマ"
    case tenka = "花火龍・天華"
    case pumpkinLime = "かぼちゃライム"
    case ghostPyonkichi = "おばけピョン吉"
    case candyLuika = "キャンディールイーカ"
    case blackCatUssan = "黒猫うっさん"
    case witchNecky = "魔女ネッキー"
    case mummyMoriko = "ミイラもりこう"
    case batKirikirin = "コウモリキリキリン"
    case maskedMitchy = "仮面ミッチー"
    case werewolfLimeBrother = "狼男ライム兄"
    case curseCat = "呪術師キャット夫人"
    case vampireRaon = "吸血鬼ラオン"
    case nightmareDel = "悪夢の騎士デル"
    case moonRainbow = "月影レインボードラゴン"
    case snowLime = "スノーライム"
    case noel = "雪だるまノエル"
    case miniBell = "星鈴ミニベル"
    case snowPanda = "雪遊びパンダ"
    case cookie = "お菓子職人クッキ"
    case deliveryMouse = "配送メカマウス"
    case frostFox = "雪原キツネ・フロスト"
    case holyShinryushi = "聖夜の神龍子"
    case ribbon = "贈り物の妖精リボン"
    case starLumi = "星灯クラゲ・ルミ"
    case holyPhoenix = "聖夜の鳳凰"
    case holyGran = "聖夜守護獣グラン"
    case auroria = "極光龍オーロリア"
    case polari = "星詠みポラリ"
    case kuon = "朝焼けのクオン"
    case ciel = "天輪のシエル"
    case nagi = "流星灯ナギ"
    case tetra = "白銀のテトラ"
    case mil = "虹環のミル"
    case kanata = "静寂のカナタ"
    case orfe = "黄昏のオルフェ"
    case astra = "天秤のアストラ"
    case vera = "万華鏡ヴェラ"
    case lumina = "彗星のリュミナ"
    case sora = "虚空のソラ"
    case aurelio = "星海王アウレリオ"
    case chronoa = "時護神クロノア"
    case ether = "創世の極煌竜エーテル"

    struct Visual: Equatable {
        enum Motion: String {
            case split, hop, thrust, bloom, breathe, tether, rebound, pincer, scatter, spiral
            case cross, open, fan, ground, pulse, ring, ripple, packet, scan, dash
            case rewind, curtain, dissolve, assemble, deflect, strike, ribbon, wall, glow, orbit, slash, drift, ascend, rain, sway, unravel, glide
        }

        let symbol: String
        let motion: Motion
        let hue: Double
    }

    struct Details {
        let title: String
        let description: String
        let visual: Visual

        init(_ title: String, _ description: String, _ symbol: String, _ motion: Visual.Motion, _ hue: Double) {
            self.title = title
            self.description = description
            visual = Visual(symbol: symbol, motion: motion, hue: hue / 360)
        }
    }

    init?(companionName: String?) {
        guard let companionName else { return nil }
        let name = companionName.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard let skill = Self(rawValue: name) ?? Self.seasonalSkillTemplates[name] else { return nil }
        self = skill
    }

    /// 新しい季節衣装は元のおとものスキルを継承し、新規おともは既存の同系統スキルを使う。
    /// リーグ戦側の seasonal-companion-skills.json と同じ対応を保つ。
    static let seasonalSkillTemplates: [String: OtomoSkill] = [
        "レインコートライム": .lime,
        "しずくるん": .ussan,
        "あじさいポポ": .momon,
        "雨がくれ忍太": .ninta,
        "てるてるモコ": .komori,
        "雨傘ロボノコ": .robonoko,
        "かたつむりコロネ": .youngGenbu,
        "あじさい天狗丸": .tengumaru,
        "傘の妖精パララ": .fujin,
        "雨灯のピカリ": .pikari,
        "雨池の玄武": .genbu,
        "紫陽花守護獣ハイドラ": .granshell,
        "虹雨龍プルヴィア": .auroria,
        "星飾りライム": .lime,
        "短冊の精ササラ": .miniBell,
        "笹舟うさぎルナ": .pyonkichi,
        "七夕ぴょこん": .pyokon,
        "流れ星モモ": .luika,
        "星織りメカベアー": .mechaBear,
        "天の川カワウソミオ": .mero,
        "星見の月読命": .tsukuyomi,
        "織姫の妖精ベガ": .orihime,
        "星飾りクリスタ": .crista,
        "星笹の白虎": .byakko,
        "彦星獣アルタ": .hoshigaruma,
        "天河龍ミルキーラ": .auroria,
    ]

    var preparesOnEnemy: Bool {
        switch self {
        case .redDragon, .luke, .oryu, .suzaku, .abyss, .nightSuzaku: return true
        default: return false
        }
    }

    var details: Details {
        switch self {
        case .necky: return .init("きつねの身代わり", "最初の不正解で受けるダメージを50%軽減。", "leaf.fill", .split, 37)
        case .pyonkichi: return .init("ホップ・ステップ・キック", "3連続正解ごとに攻撃力の45%で追撃。", "pawprint.fill", .hop, 53)
        case .luika: return .init("先手の一撃", "バトル最初の正解で攻撃力の65%で追撃。", "triangle.fill", .thrust, 179)
        case .moriko: return .init("木陰のひと休み", "被ダメージ後にHPが半分以下で残った最初の1回、HPを10%回復。", "tree.fill", .bloom, 117)
        case .ussan: return .init("のんびり深呼吸", "累計3問正解するごとにHPを4%回復。", "cloud.fill", .breathe, 169)
        case .kirikirin: return .init("遠見のひと突き", "HP80%以上の敵に正解すると攻撃力の20%で追撃。", "diamond.fill", .thrust, 48)
        case .kagerou: return .init("影縫い", "2連続正解ごとに、次に受ける1回のダメージを30%軽減。", "scribble", .tether, 263)
        case .lime: return .init("ぷるんと反発", "不正解の次の問題に正解すると攻撃力の40%で追撃。1戦2回。", "drop.fill", .rebound, 95)
        case .raon: return .init("獅子の追い込み", "HP35%以下の敵に正解すると攻撃力の35%で追撃。", "pawprint.fill", .pincer, 24)
        case .redDragon: return .init("炎牙の残り火", "累計4問正解するごとに、その敵への次の正解2回で攻撃力の35%ずつ追撃。", "flame.fill", .scatter, 6)
        case .blueDragon: return .init("氷翼の守り", "累計4問正解するごとに、次に受ける2回のダメージを25%ずつ軽減。", "snowflake", .split, 195)
        case .rainbowDragon: return .init("七色の息吹", "累計3問正解するごとに、攻撃力の60%で追撃、HPを8%回復、HPの10%分のシールドの順で発動を繰り返す。", "rainbow", .spiral, 294)
        case .ninta: return .init("三手目の手裏剣", "同じ敵への3回目の正解で、攻撃力の25%の追撃を2発。", "sparkle", .cross, 238)
        case .pyokon: return .init("ころんでも大ジャンプ", "不正解の直後に2連続正解するとHPを8%回復。1戦2回。", "carrot.fill", .hop, 26)
        case .kamizo: return .init("ひとつ先のお告げ", "累計3問目の正解で、次に受ける1回のダメージを60%軽減。", "scroll.fill", .open, 53)
        case .catMadam: return .init("淑女のたしなみ", "HP満タンで正解するとHPの5%分のシールドを張る。", "fan.fill", .open, 324)
        case .mitchy: return .init("勝ちどきステップ", "敵を倒した後、次の敵への最初の正解で攻撃力の40%で追撃。単体戦では、敵のHPが初めて半分以下になった後の次の正解で発動。", "shoeprints.fill", .hop, 33)
        case .limeBrother: return .init("兄貴の踏ん張り", "自分のHPが半分以下の間、受けるダメージを20%軽減。", "drop.fill", .ground, 125)
        case .happyPanda: return .init("福もちのおすそ分け", "敵を倒すとHPを4%回復。1戦3回。", "circle.grid.2x2.fill", .hop, 348)
        case .heroDel: return .init("守りの誓剣", "4連続正解ごとに攻撃力の45%で追撃し、HPの6%分のシールドを張る。", "shield.lefthalf.filled", .cross, 43)
        case .awakenedLime: return .init("ぷるぷる覚醒", "正解するたびに追撃が攻撃力の3%ずつ増える。最大18%。不正解で積み上げをリセット。", "drop.circle.fill", .pulse, 81)
        case .tama: return .init("福玉の加護", "バトル開始時にHPの12%分のシールド。最初にそのシールドを使い切った後、次の正解でHPを5%回復。", "circle.circle.fill", .ring, 42)
        case .fukuten: return .init("福天のうちわ", "累計4問正解するごとに、HPが半分以下ならHPを9%回復。半分より多ければ攻撃力の50%で追撃。", "fan.fill", .fan, 41)
        case .kinmantoku: return .init("黄金の祝い太鼓", "累計6問以上正解して敵を倒したときHPを15%回復。1戦1回。", "circle.dotted", .ripple, 44)
        case .mechaMouse: return .init("パケット連射", "累計2問正解するごとに、攻撃力の10%の追撃を2発。", "square.stack.3d.up.fill", .packet, 174)
        case .mechaDog: return .init("番犬プロトコル", "最初に受ける2回のダメージを30%ずつ軽減。", "pawprint.circle.fill", .scan, 188)
        case .mechaBear: return .init("耐衝撃フレーム", "バトル開始時にHPの15%分のシールドを張る。", "shield.fill", .pincer, 31)
        case .robon: return .init("自動パッチ", "最初にダメージを受けた後、次の正解でHPを10%回復。", "plus.square.fill", .scan, 141)
        case .robonoko: return .init("ドリル穿孔", "同じ敵に正解するたびに追撃が攻撃力の5%ずつ増える。最大20%。敵が変わるとリセット。", "circle.dotted", .spiral, 47)
        case .robocar: return .init("スタートダッシュ", "最初の2問に両方正解すると、2問目で攻撃力の75%で追撃。", "steeringwheel", .dash, 173)
        case .burst: return .init("バースト充電", "累計3問目の正解で充電し、その後の正解2回で攻撃力の35%ずつ追撃。1戦1セット。", "battery.100.bolt", .packet, 27)
        case .ancientMark: return .init("再起動シーケンス", "HPが0になる攻撃をHP1で耐える。次の問題に正解するとHPを10%回復。1戦1回。", "cpu.fill", .rewind, 165)
        case .mechaLionel: return .init("フルチャージファング", "自分のHPが80%以上のとき、正解で攻撃力の22%で追撃。", "bolt.horizontal.fill", .pincer, 52)
        case .chiefBerg: return .init("指令・セーフモード", "累計4問正解で待機。以降、初めて被ダメージ後にHPが半分以下で残ったとき、HPの15%分のシールドを張る。1戦1回。", "hexagon.fill", .curtain, 207)
        case .luke: return .init("侵食コード", "同じ敵に3問正解すると侵食。その敵から受ける次のダメージを35%軽減し、侵食を解除する。その敵で再発動できる。", "point.topleft.down.to.point.bottomright.curvepath.fill", .dissolve, 277)
        case .ultimateBerg: return .init("フルアーマー展開", "累計5問正解でHPの14%分のシールドを張る。シールドが残っている間、正解ごとに攻撃力の20%で追撃。1戦1回の展開。", "shield.checkered", .assemble, 218)
        case .tengumaru: return .init("木の葉隠れ", "不正解の次の問題に正解すると、次に受ける1回のダメージを50%軽減。1戦2回。", "leaf.fill", .deflect, 136)
        case .shinryushi: return .init("小さな神火", "累計4問正解するごとに攻撃力の60%で追撃。", "flame.circle.fill", .hop, 17)
        case .raijin: return .init("雷鳴二連", "4連続正解ごとに、攻撃力の30%の追撃を2発。", "bolt.fill", .strike, 51)
        case .fujin: return .init("追い風の羽衣", "バトル開始時、次に受ける1回のダメージを40%軽減する加護を得る。敵を倒すと加護を張り直す。", "wind", .ribbon, 153)
        case .ashura: return .init("三面六臂", "累計6問正解するごとに、攻撃力の15%の追撃を6発。", "triangle.fill", .cross, 3)
        case .fudo: return .init("不動の結界", "自分のHPが30%以下の間、受けるダメージを35%軽減。", "flame.fill", .wall, 357)
        case .bishamon: return .init("戦勝の矛", "不正解の直後に3連続正解すると、3問目で攻撃力の90%で追撃。1戦2回。", "flag.fill", .thrust, 338)
        case .amaterasu: return .init("日輪のぬくもり", "累計5問正解するごとにHPを8%回復。回復しきれない分は最大HPの6%を上限にシールドになる。", "sun.max.fill", .glow, 48)
        case .tsukuyomi: return .init("満ちゆく月", "累計3・6・9問目の正解で、順に攻撃力の30%・50%・80%で追撃。", "moon.fill", .orbit, 219)
        case .susanoo: return .init("八雲の剣", "HP半分以下の同じ敵に2回正解すると攻撃力の70%で追撃。敵1体につき1回。", "water.waves", .slash, 187)
        case .okuninushi: return .init("因幡の手当て", "自分のHPが半分以下のとき、正解するたびにHPを4%回復。1戦3回。", "leaf.circle.fill", .drift, 63)
        case .izanagi: return .init("国生みの息吹", "累計5問目の正解でHPを10%回復し、HPの10%分のシールドを張る。その次の正解で攻撃力の60%で追撃。", "drop.triangle.fill", .spiral, 46)
        case .youngSouryu: return .init("若葉のしずく", "バトル最初の正解でHPを6%回復。", "leaf.fill", .drift, 104)
        case .youngByakko: return .init("子虎のとびかかり", "同じ敵への2回目の正解で攻撃力の30%で追撃。", "pawprint.fill", .dash, 205)
        case .youngSuzaku: return .init("火の粉はばたき", "2問以上連続で正解した直後の不正解で、受けるダメージを40%軽減。1戦2回。", "flame.fill", .deflect, 13)
        case .youngGenbu: return .init("こがめの甲羅", "自分のHPが満タンのとき、受けるダメージを45%軽減。", "shield.fill", .ripple, 124)
        case .kirin: return .init("瑞光の足跡", "被ダメージ後の次の問題に正解すると、直前に失ったHPの40%を回復。1戦2回。", "sparkles", .rewind, 68)
        case .phoenix: return .init("金羽の再生", "HPが0になる攻撃を耐え、最大HPの16%まで回復。1戦1回。", "bird.fill", .ascend, 38)
        case .oryu: return .init("雨雲の翼", "同じ敵に4問正解すると、次の被ダメージを45%軽減。発動後の次の正解で攻撃力の35%で追撃。敵1体につき1回。", "cloud.rain.fill", .rain, 198)
        case .suzaku: return .init("南天の火環", "正解の攻撃で敵のHPを半分以下にし、敵が生き残ると、その敵への次の正解で攻撃力の60%で追撃。敵1体につき1回。", "flame.fill", .ascend, 12)
        case .genbu: return .init("北天の大盾", "累計4問正解するごとに、次の被ダメージを最大HPの10%分まで防ぐ。1回の被弾で使い切る。", "mountain.2.fill", .wall, 113)
        case .seiryu: return .init("東天の昇竜", "5連続正解ごとに、攻撃力の85%で追撃。", "wave.3.right", .ascend, 201)
        case .byakko: return .init("西天の双爪", "HP40%以下の敵に正解すると攻撃力の20%の追撃を2発。", "slash.circle.fill", .cross, 189)
        case .huanglong: return .init("中央の護陣", "累計4問目の正解でHPの12%分のシールド。累計8問目の正解で、残っているシールドを消費して残量と同じダメージを追加し、HPを8%回復。", "location.north.circle.fill", .ring, 47)
        case .lumi: return .init("海底の道しるべ", "自分のHPが60%以下なら、2連続正解ごとにHPを5%回復。1戦2回。", "lightbulb.fill", .sway, 180)
        case .mero: return .init("ふわりと受け流し", "受けたダメージの15%を、次の問題に正解すると回復。1戦3回。", "bubbles.and.sparkles", .bloom, 317)
        case .pikari: return .init("目くらましの灯", "最初に敵を倒すと、次に受ける1回のダメージを55%軽減。単体戦では、敵のHPが初めて半分以下になったときに効果を得る。", "lightbulb.max.fill", .fan, 53)
        case .ganzo: return .init("重ね鎧", "受けるダメージを最初の1回は40%、2回目は25%、3回目は10%軽減。", "square.stack.fill", .split, 24)
        case .crista: return .init("結晶の返礼", "被ダメージ後の次の正解で、直前に失ったHPの45%分を追加ダメージにする。追加は攻撃力の50%分まで。1戦2回。", "diamond.fill", .rebound, 290)
        case .shadowShark: return .init("海溝の奇襲", "敵がHP満タンのとき、正解で攻撃力の45%で追撃。", "water.waves", .dash, 227)
        case .granshell: return .init("潮待ちの甲羅", "累計5問正解するごとにHPの12%分のシールド。自分のHPが30%以下ならHPの18%分になる。", "tortoise.fill", .ring, 169)
        case .phantom: return .init("深海のこだま", "同じ敵への3問目と6問目の正解で攻撃力の55%で追撃。", "waveform", .ripple, 212)
        case .kraken: return .init("八腕のしめつけ", "同じ敵への5問目の正解で、攻撃力の10%の追撃を8発。", "circle.grid.cross.fill", .pincer, 299)
        case .abyss: return .init("深淵の毒牙", "3連続正解でその敵に毒。以後、その敵への正解2回に攻撃力の35%ずつ追加ダメージ。毒は更新できる。", "drop.fill", .scatter, 276)
        case .dunkle: return .init("海皇の逆鱗", "1回の攻撃で最大HPの20%以上を失うと、次の正解で攻撃力の75%で追撃。1戦2回。", "diamond.lefthalf.filled", .pincer, 192)
        case .levias: return .init("深海の満ち潮", "累計6問正解するごとに攻撃力の80%で追撃。自分のHPが半分以下なら、さらにHPを8%回復。", "water.waves", .rain, 193)
        case .redOniLime: return .init("鬼の負けん気", "不正解の次の問題に正解すると攻撃力の45%で追撃。自分のHPが半分以下なら65%。1戦1回。", "flame.fill", .rebound, 8)
        case .mamemaru: return .init("三粒の豆鉄砲", "累計3問正解するごとに、攻撃力の12%の追撃を3発。", "circle.fill", .hop, 36)
        case .komainu: return .init("福鈴の音", "最初の2連続正解でHPの10%分のシールドを張る。", "bell.fill", .ring, 55)
        case .ehomakiPanda: return .init("まるかぶりの福", "最初に4連続正解するとHPを14%回復。", "circle.hexagongrid.fill", .unravel, 93)
        case .koharu: return .init("福跳び", "不正解を挟まず敵を2体倒すとHPを10%回復。発動後は倒した数を数え直す。単体戦では、敵のHPを半分以下にしてから不正解・時間切れを挟まず倒すと発動。", "gift.fill", .hop, 13)
        case .beanMechaMouse: return .init("自動豆まきモード", "累計2問目と4問目の正解で、それぞれ攻撃力の15%の追撃を3発。", "shippingbox.fill", .packet, 73)
        case .kurobe: return .init("影にまぎれる鬼", "自分のHPが40%以下の状態で受けるダメージを65%軽減。1戦1回。", "theatermask.and.paintbrush.fill", .dissolve, 285)
        case .oniRaijin: return .init("鬼雷の追い打ち", "3連続正解ごとに、次の正解で攻撃力の30%の追撃を2発。間の問題を間違えると効果を失う。", "bolt.horizontal.fill", .strike, 357)
        case .whiteFox: return .init("福結び", "被ダメージでHPが半分以下になり生き残ると、直後にHPの8%分のシールド。次の問題に正解するとHPを5%回復。1戦1回。", "leaf.circle.fill", .tether, 48)
        case .maskLumi: return .init("鬼灯のしびれ", "累計3問目の正解で、次に受ける1回のダメージを45%軽減。その攻撃を受けた後の次の正解でHPを5%回復。", "theatermasks.fill", .glow, 312)
        case .gateSeiryu: return .init("鬼門を封ずる爪", "5連続正解ごとに攻撃力の65%で追撃し、次に受ける1回のダメージを35%軽減。", "door.left.hand.open", .slash, 199)
        case .garuma: return .init("金棒の振り下ろし", "HP半分以下の敵に正解した最初の1回だけ、攻撃力の85%で追撃。敵1体につき1回。", "hammer.fill", .strike, 31)
        case .enga: return .init("鬼王の逆火", "不正解の直後に2連続正解すると、2問目で攻撃力の90%で追撃し、HPを6%回復。1戦1回。", "flame.fill", .pincer, 358)
        case .schoolLime: return .init("はじめての予習", "不正解の後、次の問題への正解で攻撃力の35%で追撃。その次も正解するとHPを4%回復。1戦1セット。", "paperplane.fill", .glide, 102)
        case .sakuran: return .init("花びらの手当て", "累計4問正解するごとにHPを6%回復。", "camera.macro", .bloom, 339)
        case .momon: return .init("花びらグライド", "最初の3連続正解で、次に受ける2回のダメージを20%ずつ軽減。", "camera.macro", .deflect, 321)
        case .flowerCat: return .init("花守りのティータイム", "HPが90%以上で敵を倒すとHPの8%分のシールドを張る。", "cup.and.saucer.fill", .bloom, 342)
        case .komori: return .init("春風のひと息", "不正解の後もHPが残り、半分以下ならHPを7%回復。1戦2回。", "wind", .sway, 161)
        case .schoolMechaMouse: return .init("朝礼の点呼", "最初の3問のうち、1問目と3問目の両方に正解すると3問目で攻撃力の60%で追撃。", "checkmark.square.fill", .scan, 195)
        case .tick: return .init("花時計の合図", "4問に解答するごとに、次の正解1回に攻撃力の45%で追撃を予約する。予約は1回分まで。", "clock.fill", .orbit, 329)
        case .sakuraFujin: return .init("花吹雪の屏風", "敵を倒した直後に出る1問で、不正解の被ダメージを70%軽減。1戦2回。単体戦では、敵のHPを初めて半分以下にした直後の1問が対象。", "rectangle.split.2x1.fill", .curtain, 334)
        case .yura: return .init("桜灯をともす", "最初に不正解になった後の正解2回で、HPを3%ずつ回復。", "flame.circle.fill", .drift, 324)
        case .flowerMero: return .init("花灯りの帳", "被ダメージ後、次の正解で、失ったHPの35%分をシールドにする。1戦2回。", "umbrella.fill", .assemble, 332)
        case .sakuraPhoenix: return .init("花霞の再生", "HPが0になる攻撃を耐え、最大HPの10%まで回復。次の問題に正解するとさらにHPを10%回復。1戦1回。", "bird.fill", .bloom, 343)
        case .flora: return .init("花園の守り手", "3連続正解ごとにHPを4%回復。発動前にHPが満タンなら、HPの8%分のシールドを張る。", "leaf.arrow.triangle.circlepath", .tether, 131)
        case .sakurahime: return .init("千年花開く", "累計6問正解でHPを12%回復し、次の正解2回に攻撃力の30%ずつ追撃。1戦1回。", "tree.fill", .rain, 348)
        case .goldfishLime: return .init("水はね返し", "不正解の後の次の正解で攻撃力の30%で追撃し、HPを2%回復。1戦2回。", "fish.fill", .rebound, 21)
        case .hotaru: return .init("蛍火の目印", "最初の3連続正解で、次の正解2回に攻撃力の20%ずつ追撃。", "lightbulb.min.fill", .glide, 68)
        case .churo: return .init("できたてチュロス", "累計3問正解で、次に敵を倒したときHPを9%回復。1戦1回。", "takeoutbag.and.cup.and.straw.fill", .scatter, 34)
        case .stallPanda: return .init("おかわり休憩", "敵を倒した次の問題に正解するとHPを5%回復。単体戦では、敵のHPを初めて半分以下にした直後の1問で発動。", "cup.and.saucer.fill", .breathe, 36)
        case .kohaku: return .init("お囃子のリズム", "累計2・4・6問目の正解で、順に攻撃力の15%・30%・45%で追撃。", "fan.fill", .cross, 326)
        case .lanternDog: return .init("見回りランタン", "最初に出会う2体の敵からの初被ダメージを、それぞれ35%軽減。", "flashlight.on.fill", .scan, 51)
        case .pukuri: return .init("水風船クッション", "受けるダメージが最大HPの15%以上なら、そのダメージを50%軽減。1戦1回。", "balloon.fill", .ripple, 183)
        case .festivalRaijin: return .init("雷太鼓の三打", "累計5問正解するごとに、攻撃力の25%の追撃を3発。", "bolt.circle.fill", .strike, 22)
        case .orihime: return .init("星糸のおまもり", "累計4問正解でHPの6%分のシールドを張る。残っている間に敵を倒すとHPを6%回復。1戦1回。", "star.fill", .tether, 276)
        case .scoopMero: return .init("やぶれないポイ", "最初の1回だけ、被ダメージでHPが0になりそうなときに被ダメージを半減する。半減後もHPが0になる場合はHP1で耐える。", "fish.fill", .deflect, 181)
        case .nightSuzaku: return .init("夜空に上がる火輪", "正解の攻撃で敵のHPを半分以下にし、敵が生き残ると、その敵への次の正解2回で攻撃力の35%ずつ追撃。敵1体につき1回。", "bird.fill", .spiral, 350)
        case .hoshigaruma: return .init("星屑の金棒", "自分も敵もHPが半分以下のとき、正解で攻撃力の60%で追撃。1戦2回。", "star.fill", .strike, 258)
        case .tenka: return .init("大輪の打ち上げ", "累計6問正解するごとに攻撃力の100%で追撃。その一撃で敵を倒すとHPを5%回復。", "fireworks", .scatter, 33)
        case .pumpkinLime: return .init("かぼちゃの反撃", "不正解後の次の正解で、直前に失ったHPの半分を追加ダメージにする。追加は攻撃力の50%分まで。1戦2回。", "face.smiling.inverse", .rebound, 24)
        case .ghostPyonkichi: return .init("おばけホップ", "3連続正解ごとに、攻撃力の20%の追撃を2発。自分のHPが半分以下なら3発になる。", "pawprint.circle.fill", .hop, 266)
        case .candyLuika: return .init("あめ玉の先制攻撃", "最初に正解したときと最初にHP半分以下の敵へ正解したとき、それぞれ攻撃力の35%で追撃。同じ正解で両方発動できる。", "capsule.fill", .thrust, 327)
        case .blackCatUssan: return .init("黒猫のお昼寝", "累計3問正解するごとにHPを3%回復。直前の問題が不正解ならHPを6%回復。", "moon.zzz.fill", .breathe, 280)
        case .witchNecky: return .init("きつね火の分身", "最初に2連続正解すると分身を作り、次に受ける1回のダメージを無効にする。", "flame.fill", .dissolve, 274)
        case .mummyMoriko: return .init("包帯ぐるぐる", "初めて被ダメージ後にHP半分以下で生き残ったとき、以降の正解2回でHPを5%ずつ回復。", "bandage.fill", .unravel, 44)
        case .batKirikirin: return .init("夜空の先読み", "バトル開始から最初の2回の正解で、敵がHP75%以上なら攻撃力の35%で追撃。", "waveform.path", .glide, 239)
        case .maskedMitchy: return .init("マスカレードステップ", "敵を倒すと、次の敵に対して最初に受ける1回のダメージを45%軽減。単体戦では、敵のHPが初めて半分以下になった後の最初の被ダメージに発動。", "theatermasks.fill", .deflect, 304)
        case .werewolfLimeBrother: return .init("月夜の遠吠え", "自分のHPが半分以下のとき、正解で攻撃力の30%で追撃。", "moon.circle.fill", .ripple, 257)
        case .curseCat: return .init("月影の結界", "自分のHPが満タンのとき、次に受ける被ダメージを55%軽減。1戦2回。", "eye.fill", .wall, 309)
        case .vampireRaon: return .init("夜の狩り", "HP30%以下の敵を正解の攻撃で倒すとHPを7%回復。1戦3回。", "drop.fill", .rewind, 345)
        case .nightmareDel: return .init("悪夢払いの剣", "4連続正解ごとに攻撃力の60%で追撃し、次の被ダメージを25%軽減。", "shield.slash.fill", .slash, 252)
        case .moonRainbow: return .init("月下の七色", "累計3問正解するごとに、HP半分以下ならHPを8%回復。HP半分より多く、敵HPが半分以下なら攻撃力の70%で追撃。それ以外はHPの9%分のシールド。", "moon.stars.fill", .orbit, 270)
        case .snowLime: return .init("雪玉カウンター", "不正解の後の次の正解で攻撃力の30%で追撃し、その次に受ける1回のダメージを20%軽減。1戦2回。", "snowflake", .rebound, 203)
        case .noel: return .init("雪だるまの壁", "1問目に正解するとHPの8%分のシールドを張る。1問目が不正解ならそのダメージを30%軽減。", "snowflake", .wall, 190)
        case .miniBell: return .init("ふたつ星の鈴", "最初の2連続正解でHPを3%回復。続けて次の問題にも正解するとさらにHPを4%回復。", "bell.and.waves.left.and.right.fill", .sway, 210)
        case .snowPanda: return .init("雪うさぎの差し入れ", "敵を倒した時点で自分のHPが半分以下ならHPを9%回復。1戦2回。", "hare.fill", .hop, 198)
        case .cookie: return .init("焼きたてクッキー", "累計3問正解するごとに、次の被ダメージ後もHPが残っていればHPを5%回復する効果を得る。効果は1回分まで。", "oven.fill", .open, 30)
        case .deliveryMouse: return .init("速達パケット", "敵を倒すと、次の敵への正解2回で攻撃力の15%ずつ追撃。単体戦では、敵のHPが初めて半分以下になった後の正解2回に発動。", "shippingbox.fill", .dash, 11)
        case .frostFox: return .init("雪上の足跡", "不正解を挟まず同じ敵に2問正解すると、その敵から受ける次のダメージを40%軽減。敵1体につき1回。", "pawprint.fill", .dissolve, 191)
        case .holyShinryushi: return .init("聖なる灯火", "累計4問正解するごとに攻撃力の40%で追撃し、HPを3%回復。", "flame.fill", .glide, 43)
        case .ribbon: return .init("ほどける贈り物", "累計3問目と6問目の正解でHPの6%分のシールド。前のシールドが残っている状態で6問目を迎えるとHPも6%回復。", "gift.fill", .unravel, 341)
        case .starLumi: return .init("星明かりの誘導", "自分のHPが半分以下で正解すると、次に受ける1回のダメージを30%軽減。1戦3回。", "star.circle.fill", .scatter, 208)
        case .holyPhoenix: return .init("聖夜の羽根", "HPが0になる攻撃をHP1で耐え、HPの18%分のシールドを張る。1戦1回。", "bird.fill", .assemble, 37)
        case .holyGran: return .init("雪城の守護", "自分のHPが半分以下の状態で受けるダメージを40%軽減。1戦2回。", "building.columns.fill", .wall, 205)
        case .auroria: return .init("極光の三色", "3連続正解ごとに、攻撃力の65%で追撃、HPを7%回復、次の被ダメージを50%軽減の順で発動を繰り返す。", "rainbow", .ribbon, 171)
        case .polari: return .init("北極星の導き", "同じ敵への2問目の正解でHPの5%分のシールドを張り、4問目の正解で攻撃力の45%で追撃。", "location.north.fill", .tether, 215)
        case .kuon: return .init("夜明けの一歩", "バトル最初の正解で攻撃力の45%で追撃。自分のHPが60%以下ならHPを5%回復。", "sunrise.fill", .ascend, 32)
        case .ciel: return .init("天輪のめぐり", "累計4問正解するごとに、次の被ダメージを40%軽減する効果と次の正解で攻撃力の40%で追撃する効果を交互に得る。", "circle.hexagongrid.circle.fill", .orbit, 230)
        case .nagi: return .init("星送りの灯", "敵を倒した正解が3連続以上ならHPを7%回復。1戦2回。", "sparkles", .glide, 197)
        case .tetra: return .init("四面の銀盾", "受けるダメージを最初の4回まで18%ずつ軽減。", "square.on.square.fill", .split, 219)
        case .mil: return .init("虹環の三重奏", "累計2・4・6問目の正解で順に攻撃力の35%で追撃、HPを6%回復、HPの9%分のシールドを発動。", "circle.grid.3x3.fill", .ring, 301)
        case .kanata: return .init("静寂の帳", "2問続けて不正解になったとき、2問目の被ダメージを65%軽減。1戦2回。", "water.waves", .wall, 245)
        case .orfe: return .init("黄昏のレクイエム", "HP25%以下の敵に正解すると攻撃力の55%で追撃。敵を倒したらHPも4%回復。敵1体につき1回。", "music.note", .ripple, 39)
        case .astra: return .init("星の天秤", "累計4問正解するごとに、自分のHP割合が敵より低ければHPを8%回復。同じか高ければ攻撃力の60%で追撃。", "scale.3d", .sway, 279)
        case .vera: return .init("万華鏡の返光", "シールドを持たずに受けたダメージを蓄え、次の正解でその合計の35%分のシールドを張る。最大HPの12%分まで。1戦2回。", "diamond.circle.fill", .assemble, 326)
        case .lumina: return .init("彗星の尾", "4連続正解ごとに攻撃力の40%で追撃し、その次の問題にも正解すると攻撃力の45%で追撃。", "sparkle", .dash, 208)
        case .sora: return .init("無音の空域", "1問目が不正解なら被ダメージを無効にする。1問目に正解した場合は、2問目にも正解すると攻撃力の65%で追撃。", "circle.lefthalf.filled", .dissolve, 250)
        case .aurelio: return .init("星海の航路", "累計3問目の正解でHPの10%分のシールド。累計6問目の正解で攻撃力の65%で追撃し、シールドが残っていればHPを6%回復。", "location.north.line.fill", .thrust, 203)
        case .chronoa: return .init("時のしおり", "HPが0になる攻撃をHP1で耐える。次の問題に正解すると、被弾前のHPまで回復する。回復量は最大HPの20%分まで。1戦1回。", "hourglass", .rewind, 44)
        case .ether: return .init("極煌の創世", "5連続正解ごとに攻撃力の70%で追撃。自分のHPが半分以下ならHPを7%回復し、半分より多ければHPの9%分のシールドを張る。", "sparkles", .spiral, 47)
        }
    }
}
