import Foundation

/// Terrain drawn beneath a later chapter's map. Saves never store this value.
enum ChapterMapTheme: String {
    case islands, desert, mountains, capital
}

struct ChapterMapNode: Identifiable, Hashable {
    let id: Int
    let x: Double
    let y: Double
    let kind: AdventureNodeKind
    let name: String
    let detail: String
    var coins = 0
    var grantsPotion = false
    /// Artwork key of the chapter's monster (`StoryChapter{n}Monster_{id}`).
    var monster: String?
    var enemyHP = 0
    var enemyAttack = 0
    /// Story scenes read on the first arrival, before the stop's event.
    var arrivalScenes: [String] = []
    /// Story scenes read after this stop's battle is won.
    var victoryScenes: [String] = []

    var isBattle: Bool { kind == .monster || kind == .boss }
}

/// A later chapter laid out as an explorable map. Node IDs, scene IDs and
/// reward keys are durable save data; names and coordinates may change.
struct ChapterMapWorld: Identifiable {
    let id: Int
    let title: String
    let subtitle: String
    let symbol: String
    let theme: ChapterMapTheme
    let ending: String
    let keyName: String
    let quest: String
    let scenes: [ChapterScene]
    let nodes: [ChapterMapNode]

    static let width: Double = 760
    static let height: Double = 1100
    static let startNodeID = 0
    static let keyNodeID = 9
    static let gateNodeID = 6
    static let bossNodeID = 7
    static let exitNodeID = 8
    /// The main route never loops, so story scenes are always reached in order.
    static let edges: [(Int, Int)] = [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 12), (12, 6), (6, 7), (7, 8),
        (1, 13), (1, 20), (20, 19), (19, 17),
        (3, 10), (10, 11), (11, 9), (10, 14),
        (4, 15), (12, 21), (21, 18), (18, 16), (7, 22)
    ]

    var background: String { "StoryChapter\(id)Background" }
    var chapterLabel: String { "第\(id)章 · \(title)" }
    var next: ChapterMapWorld? { Self.world(id + 1) }
    /// Alternate chapters flip the shared route left to right.
    var isMirrored: Bool { (node(13)?.x ?? Self.width) < Self.width / 2 }

    func node(_ id: Int) -> ChapterMapNode? { nodes.first { $0.id == id } }
    func scene(_ id: String) -> ChapterScene? { scenes.first { $0.id == id } }
    func artwork(for node: ChapterMapNode) -> String? { node.monster.map { "StoryChapter\(id)Monster_\($0)" } }
    func rewardKey(for nodeID: Int) -> String { "story-adventure.chapter\(String(format: "%02d", id))-map-v1.node-\(nodeID)" }

    static func neighbors(of id: Int) -> [Int] {
        edges.compactMap { a, b in a == id ? b : b == id ? a : nil }
    }

    /// Physical shortest trail that ignores locks. It only explains where a
    /// tapped, unavailable stop is.
    func guidanceRoute(from start: Int, to target: Int) -> [Int]? {
        guard node(start) != nil, node(target) != nil else { return nil }
        if start == target { return [start] }
        var paths = [start: [start]]
        var distances: [Int: Double] = [start: 0]
        var pending: Set<Int> = [start]
        var visited: Set<Int> = []
        while let current = pending.min(by: {
            let lhs = distances[$0] ?? .infinity, rhs = distances[$1] ?? .infinity
            return lhs == rhs ? $0 < $1 : lhs < rhs
        }) {
            if current == target { return paths[current] }
            pending.remove(current)
            visited.insert(current)
            guard let from = node(current), let path = paths[current] else { continue }
            for next in Self.neighbors(of: current) where !visited.contains(next) {
                guard let to = node(next) else { continue }
                let distance = (distances[current] ?? .infinity) + hypot(to.x - from.x, to.y - from.y)
                if distance < (distances[next] ?? .infinity) {
                    distances[next] = distance
                    paths[next] = path + [next]
                    pending.insert(next)
                }
            }
        }
        return nil
    }

    /// Scenes in the order the main route reaches them.
    var storyOrder: [String] {
        Self.mainRoute.flatMap { id -> [String] in
            guard let node = node(id) else { return [] }
            return node.arrivalScenes + node.victoryScenes
        }
    }
    static let mainRoute = [0, 1, 2, 3, 4, 5, 12, 6, 7, 8]

    static let all: [ChapterMapWorld] = [islands, desert, mountains, capital]
    static func world(_ number: Int) -> ChapterMapWorld? { all.first { $0.id == number } }
}

// MARK: - Shared layout

private struct ChapterMapStop {
    let id: Int
    let name: String
    let detail: String
    var monster: String? = nil
}

private extension ChapterMapWorld {
    /// Every later chapter shares one route shape so its rules stay the same.
    /// Alternate chapters mirror it, and each chapter draws its own terrain.
    static let template: [Int: (kind: AdventureNodeKind, x: Double, y: Double)] = [
        0: (.village, 380, 1020), 1: (.road, 380, 900), 2: (.monster, 445, 780),
        3: (.road, 360, 655), 4: (.road, 470, 530), 5: (.monster, 430, 420),
        12: (.camp, 320, 330), 6: (.bridge, 330, 225), 7: (.boss, 410, 135), 8: (.port, 575, 65),
        13: (.treasure, 600, 935), 20: (.road, 205, 895), 19: (.monster, 95, 795), 17: (.treasure, 145, 675),
        10: (.road, 200, 560), 11: (.monster, 90, 470), 9: (.shrine, 135, 355), 14: (.treasure, 300, 465),
        15: (.treasure, 645, 600), 21: (.road, 520, 315), 18: (.monster, 655, 235), 16: (.treasure, 640, 110),
        22: (.treasure, 205, 85)
    ]
    static let coins: [Int: Int] = [13: 90, 17: 110, 14: 120, 15: 100, 16: 200, 22: 180,
                                    19: 50, 2: 60, 11: 70, 5: 80, 18: 90, 7: 250]
    static let potionTreasures: Set<Int> = [13, 14, 15, 22]
    static let enemies: [Int: (hp: Int, attack: Int)] = [19: (220, 40), 2: (260, 42), 11: (300, 45),
                                                         5: (360, 50), 18: (420, 55), 7: (1200, 85)]

    static func build(id: Int, title: String, subtitle: String, symbol: String, theme: ChapterMapTheme,
                      ending: String, keyName: String, quest: String, mirrored: Bool, scale: Double,
                      scenes: [ChapterScene], placement: [Int: (arrival: [String], victory: [String])],
                      stops: [ChapterMapStop]) -> ChapterMapWorld {
        let nodes = stops.compactMap { stop -> ChapterMapNode? in
            guard let shape = template[stop.id] else { return nil }
            let reward = Int((Double(coins[stop.id] ?? 0) * scale / 10).rounded()) * 10
            let enemy = enemies[stop.id]
            return ChapterMapNode(
                id: stop.id, x: mirrored ? width - shape.x : shape.x, y: shape.y, kind: shape.kind,
                name: stop.name, detail: stop.detail, coins: reward,
                grantsPotion: potionTreasures.contains(stop.id), monster: stop.monster,
                enemyHP: enemy.map { Int((Double($0.hp) * scale / 10).rounded()) * 10 } ?? 0,
                enemyAttack: enemy.map { Int((Double($0.attack) * scale).rounded()) } ?? 0,
                arrivalScenes: placement[stop.id]?.arrival ?? [], victoryScenes: placement[stop.id]?.victory ?? [])
        }
        return ChapterMapWorld(id: id, title: title, subtitle: subtitle, symbol: symbol, theme: theme,
                               ending: ending, keyName: keyName, quest: quest, scenes: scenes, nodes: nodes)
    }

    /// Chapters 3–5 share the same nine-scene structure.
    static let laterPlacement: [Int: (arrival: [String], victory: [String])] = [
        0: (["arrival"], []), 2: (["witness"], ["firstProof"]), 3: (["archive"], []),
        5: (["secondProof"], ["decision"]), 7: (["guardian"], ["restored"]), 8: (["departure"], [])
    ]
}

// MARK: - Chapters

extension ChapterMapWorld {
    private static let islands = build(
        id: 2, title: "潮風の群島", subtitle: "届かなかった返事", symbol: "sailboat.fill", theme: .islands,
        ending: "潮風の群島に、返事の光が戻った。", keyName: "潮鳴りの鍵",
        quest: "霧を晴らして、潮の番人に返事を届けよう", mirrored: false, scale: 1,
        scenes: ChapterTwoScene.allCases.map(\.mapScene),
        placement: [0: (["lighthouse", "oldSignal", "redSail"], []), 2: (["shellBeach"], ["pier"]),
                    5: (["cave"], []), 6: (["fog"], []), 7: (["guardian"], ["rescue"]),
                    8: (["calmNight", "reunion", "blankPage"], [])],
        stops: [
            .init(id: 0, name: "潮風の港町", detail: "灯台守と船乗りが暮らす港。ここで休んでHPを回復できる。"),
            .init(id: 1, name: "港の石段", detail: "白い石段を下ると、浜へ続く道がのびている。"),
            .init(id: 2, name: "黒藻の魔物", detail: "貝殻の浜で、黒い藻をまとった魔物が道をふさいでいる。", monster: "kelp"),
            .init(id: 3, name: "古い桟橋", detail: "沈みかけた桟橋。板のすき間から波が見える。"),
            .init(id: 4, name: "潮の洞窟前", detail: "洞窟の奥から、かすかな光が漏れている。"),
            .init(id: 5, name: "光を抱えた魔物", detail: "洞窟の光を抱えこんだ魔物が、奥への道を守っている。", monster: "cave"),
            .init(id: 12, name: "灯台守の休憩所", detail: "毛布と温かい紅茶が置かれた小屋。ここで休める。"),
            .init(id: 6, name: "霧の門", detail: "濃い霧が道を閉ざしている。潮鳴りの鍵で霧を払おう。"),
            .init(id: 7, name: "潮の番人", detail: "中央灯台で、三年前の声を待ち続ける番人。", monster: "guardian"),
            .init(id: 8, name: "砂の国への船着き場", detail: "白い航海日誌を手に、次の土地へ向かう船が待っている。"),
            .init(id: 13, name: "漁師小屋の宝箱", detail: "網の下に、古い宝箱が隠れている。"),
            .init(id: 20, name: "岬への小道", detail: "海鳥の声が聞こえる、岬へ続く小道。"),
            .init(id: 19, name: "はぐれ黒藻", detail: "岩場に打ち上げられた黒藻が、こちらに気づいた。", monster: "kelp"),
            .init(id: 17, name: "岬の宝箱", detail: "潮風にさらされた岬の先に、宝箱がぽつんと置かれている。"),
            .init(id: 10, name: "干潟の小道", detail: "潮が引いた干潟に、足あとが続いている。"),
            .init(id: 11, name: "潮だまりの魔物", detail: "潮だまりの光を抱えた魔物が、祠への道にいる。", monster: "cave"),
            .init(id: 9, name: "潮鳴りの祠", detail: "波の音が響く祠。霧を払う鍵が眠っている。"),
            .init(id: 14, name: "干潟の宝箱", detail: "砂に半分埋まった宝箱を見つけた。"),
            .init(id: 15, name: "洞窟の宝箱", detail: "光る貝に囲まれて、宝箱が置かれている。"),
            .init(id: 21, name: "北の岩礁道", detail: "岩礁をつたって、北の沖へ進む道。"),
            .init(id: 18, name: "岩礁の黒藻", detail: "岩礁に根を張った、大きな黒藻の魔物。", monster: "kelp"),
            .init(id: 16, name: "沈没船の宝箱", detail: "沈没船の船倉に、重たい宝箱が残っている。"),
            .init(id: 22, name: "灯台の頂の宝箱", detail: "中央灯台のてっぺんに、灯台守の宝箱が残されていた。")
        ])

    private static let desert = build(
        id: 3, title: "砂に埋もれた遺跡", subtitle: "消せなかった名前", symbol: "building.columns.fill", theme: .desert,
        ending: StoryChapter.chapter(3)?.ending ?? "", keyName: "砂時計の鍵",
        quest: "石扉の封印を解いて、名前のない守り手に会おう", mirrored: true, scale: 1.15,
        scenes: StoryChapter.chapter(3)?.scenes ?? [], placement: laterPlacement,
        stops: [
            .init(id: 0, name: "隊商の宿", detail: "旅人が集まるオアシスの宿。ここで休んでHPを回復できる。"),
            .init(id: 1, name: "砂丘の入口", detail: "風紋が刻まれた砂丘が、遺跡まで続いている。"),
            .init(id: 2, name: "忘れ砂のこぎつね", detail: "名札の欠片を背負った砂の獣が、道をふさいでいる。", monster: "sand"),
            .init(id: 3, name: "遺跡の入口", detail: "崩れた柱の奥に、地下へ続く階段がある。"),
            .init(id: 4, name: "地下の記録庫", detail: "壺と石板が並ぶ、ひんやりとした記録庫。"),
            .init(id: 5, name: "陶片のスカラベ", detail: "記録庫の回廊で、壺を守るスカラベが待ち構えている。", monster: "scarab"),
            .init(id: 12, name: "オアシスの野営地", detail: "ヤシの木陰に張られたテント。ここで休める。"),
            .init(id: 6, name: "封印の石扉", detail: "最深部へ続く石扉。砂時計の鍵で封印を解こう。"),
            .init(id: 7, name: "砂碑の守り手", detail: "図書遺跡の最深部で、消えた名前を守り続ける守り手。", monster: "guardian"),
            .init(id: 8, name: "山越えの隊商路", detail: "止まった鐘の噂がある、歯車の山脈へ続く道。"),
            .init(id: 13, name: "隊商の荷箱", detail: "置き去りにされた荷箱に、旅の道具が残っている。"),
            .init(id: 20, name: "風紋の道", detail: "砂に描かれた模様をたどる、静かな道。"),
            .init(id: 19, name: "はぐれ忘れ砂", detail: "群れからはぐれた忘れ砂が、足あとを消している。", monster: "sand"),
            .init(id: 17, name: "砂に埋もれた宝箱", detail: "砂丘のくぼみから、宝箱の角がのぞいている。"),
            .init(id: 10, name: "崩れた回廊", detail: "天井の割れ目から、細い光が差しこむ回廊。"),
            .init(id: 11, name: "陶片の番兵", detail: "祭壇へ続く道を、陶片の番兵が守っている。", monster: "scarab"),
            .init(id: 9, name: "砂時計の祭壇", detail: "砂が止まった大きな砂時計。封印を解く鍵が眠っている。"),
            .init(id: 14, name: "石棺の宝箱", detail: "石棺のそばに、小さな宝箱が置かれている。"),
            .init(id: 15, name: "記録庫の宝箱", detail: "石板の棚の裏に、宝箱が隠されている。"),
            .init(id: 21, name: "星見の砂丘", detail: "夜になると星がよく見える、高い砂丘。"),
            .init(id: 18, name: "夜の忘れ砂", detail: "月明かりの下で、大きな忘れ砂が目を覚ました。", monster: "sand"),
            .init(id: 16, name: "王墓の宝箱", detail: "古い王の墓に、金色の宝箱が眠っている。"),
            .init(id: 22, name: "最深部の宝箱", detail: "守り手の背後に、名前の刻まれた宝箱があった。")
        ])

    private static let mountains = build(
        id: 4, title: "歯車の山脈", subtitle: "一秒先を信じて", symbol: "gearshape.2.fill", theme: .mountains,
        ending: StoryChapter.chapter(4)?.ending ?? "", keyName: "歯車の鍵",
        quest: "昇降橋を動かして、時計塔の心臓部へ向かおう", mirrored: false, scale: 1.3,
        scenes: StoryChapter.chapter(4)?.scenes ?? [], placement: laterPlacement,
        stops: [
            .init(id: 0, name: "山麓の工房", detail: "歯車の音が響く職人の工房。ここで休んでHPを回復できる。"),
            .init(id: 1, name: "石畳の坂道", detail: "風車の並ぶ登山道へ続く、急な坂道。"),
            .init(id: 2, name: "ねじ羽の蛾", detail: "ねじの羽を持つ蛾が、登山道を飛び回っている。", monster: "moth"),
            .init(id: 3, name: "中継鐘の記録室", detail: "鐘の記録が積まれた、小さな石造りの部屋。"),
            .init(id: 4, name: "昇降橋の下", detail: "止まった昇降橋の機関室が、崖の上に見える。"),
            .init(id: 5, name: "くり返す修理番", detail: "同じ修理を何度も繰り返す機械が、機関室を守っている。", monster: "golem"),
            .init(id: 12, name: "峠の山小屋", detail: "薪ストーブのある山小屋。ここで休める。"),
            .init(id: 6, name: "止まった昇降橋", detail: "時計塔へ渡る橋。歯車の鍵で動かそう。"),
            .init(id: 7, name: "停刻の機工竜", detail: "時計塔の心臓部で、時を止め続ける機工竜。", monster: "guardian"),
            .init(id: 8, name: "王都へ下る街道", detail: "王都からの請求書を手に、山を下る街道。"),
            .init(id: 13, name: "職人の工具箱", detail: "置き忘れられた工具箱に、旅に役立つものが入っている。"),
            .init(id: 20, name: "風車の小道", detail: "大きな風車がゆっくり回る、尾根の小道。"),
            .init(id: 19, name: "はぐれねじ羽", detail: "風車小屋の周りを、ねじ羽の蛾が飛んでいる。", monster: "moth"),
            .init(id: 17, name: "風車小屋の宝箱", detail: "粉ひき小屋の隅に、宝箱が置かれている。"),
            .init(id: 10, name: "蒸気の吊り橋", detail: "白い蒸気が吹き上がる、揺れる吊り橋。"),
            .init(id: 11, name: "錆びた修理番", detail: "祠への道で、錆びた修理番が動き出した。", monster: "golem"),
            .init(id: 9, name: "歯車の祠", detail: "大きな歯車がまつられた祠。橋を動かす鍵が眠っている。"),
            .init(id: 14, name: "滝裏の宝箱", detail: "滝の裏側の岩棚に、宝箱が隠れている。"),
            .init(id: 15, name: "機関室の宝箱", detail: "止まった機械のそばに、宝箱が置かれている。"),
            .init(id: 21, name: "雪の尾根道", detail: "雪が残る尾根を、慎重に進む細い道。"),
            .init(id: 18, name: "雪のねじ羽", detail: "雪の中で、大きなねじ羽の蛾が羽ばたいている。", monster: "moth"),
            .init(id: 16, name: "尾根の宝箱", detail: "山頂近くの岩陰に、古い宝箱が残っている。"),
            .init(id: 22, name: "時計塔の宝箱", detail: "時計塔の文字盤の裏に、宝箱が隠されていた。")
        ])

    private static let capital = build(
        id: 5, title: "商人たちの王都", subtitle: "白紙にしない約束", symbol: "building.2.fill", theme: .capital,
        ending: StoryChapter.chapter(5)?.ending ?? "", keyName: "記録院の鍵",
        quest: "記録院の大扉を開けて、白紙の司書と向き合おう", mirrored: true, scale: 1.45,
        scenes: StoryChapter.chapter(5)?.scenes ?? [], placement: laterPlacement,
        stops: [
            .init(id: 0, name: "王都の門前広場", detail: "旅人と商人が行き交う広場。ここで休んでHPを回復できる。"),
            .init(id: 1, name: "朝の市場", detail: "色とりどりの露店が並ぶ、にぎやかな市場。"),
            .init(id: 2, name: "受取票ミミック", detail: "受取票に化けたミミックが、市場の石畳にひそんでいる。", monster: "mimic"),
            .init(id: 3, name: "トワの工房", detail: "記録院の前にある、製本師トワの工房。"),
            .init(id: 4, name: "記録院の回廊", detail: "帳簿の棚が果てしなく続く、長い回廊。"),
            .init(id: 5, name: "さまよう大帳簿", detail: "誰にも読めなくなった大帳簿が、回廊をさまよっている。", monster: "ledger"),
            .init(id: 12, name: "噴水の広場", detail: "水音が心地よい広場のベンチ。ここで休める。"),
            .init(id: 6, name: "記録院の大扉", detail: "記録塔へ続く大扉。記録院の鍵で開けよう。"),
            .init(id: 7, name: "白紙の司書", detail: "王都の記録塔で、すべてを白紙に戻そうとする司書。", monster: "guardian"),
            .init(id: 8, name: "旅人の郵便窓口", detail: "五つの土地へ便りを送る、旅人の郵便窓口。"),
            .init(id: 13, name: "露店の宝箱", detail: "店じまいした露店の奥に、宝箱が残っている。"),
            .init(id: 20, name: "職人通り", detail: "鍛冶屋や仕立て屋が並ぶ、細い通り。"),
            .init(id: 19, name: "迷子の受取票", detail: "持ち主を探して、受取票のミミックがさまよっている。", monster: "mimic"),
            .init(id: 17, name: "路地裏の宝箱", detail: "猫が丸くなる路地裏で、宝箱を見つけた。"),
            .init(id: 10, name: "運河の橋", detail: "小舟が行き交う運河に架かった、石の橋。"),
            .init(id: 11, name: "散らばる帳簿", detail: "ページが散らばった帳簿が、礼拝堂への道をふさいでいる。", monster: "ledger"),
            .init(id: 9, name: "古い礼拝堂", detail: "記録院の古い鍵が預けられている、静かな礼拝堂。"),
            .init(id: 14, name: "運河の宝箱", detail: "船着き場の杭に、宝箱がつながれている。"),
            .init(id: 15, name: "書庫の宝箱", detail: "閲覧室の机の下に、宝箱が置かれている。"),
            .init(id: 21, name: "時計通り", detail: "時計職人の店が並ぶ、夕暮れの通り。"),
            .init(id: 18, name: "夜市のミミック", detail: "夜市の屋台に化けた、大きなミミック。", monster: "mimic"),
            .init(id: 16, name: "金庫室の宝箱", detail: "商人組合の金庫室に、重たい宝箱が眠っている。"),
            .init(id: 22, name: "記録塔の宝箱", detail: "記録塔の最上階に、白紙ではない日誌と宝箱があった。")
        ])
}

private extension ChapterTwoScene {
    var mapScene: ChapterScene {
        let monster: String?
        switch self {
        case .shellBeach: monster = ChapterTwoEncounter.kelp.rawValue
        case .cave: monster = ChapterTwoEncounter.cave.rawValue
        case .guardian: monster = ChapterTwoEncounter.guardian.rawValue
        default: monster = nil
        }
        return ChapterScene(id: rawValue, title: title, location: location, monster: monster, lines: lines)
    }
}
