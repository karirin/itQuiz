import Foundation

enum LearningVideoExam: String, CaseIterable {
    // strategy は学習モードの LearningQualification.strategy と同じ値(動画タブの色と見出しを共有する)
    case itPassport, basicInfo, appliedInfo, strategy
    static let selectionKey = "learningVideo.qualification"

    // 初回起動時に一度だけコピーし、動画を開く前に学習タブを変えても影響させない。
    static func migrateSelectionIfNeeded(from learningKey: String, defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: selectionKey) == nil else { return }
        let previous = defaults.string(forKey: learningKey).flatMap(Self.init(rawValue:)) ?? .itPassport
        defaults.set(previous.rawValue, forKey: selectionKey)
    }

    init(identifier: String) {
        if identifier.hasPrefix("fe_") { self = .basicInfo }
        else if identifier.hasPrefix("ap_") { self = .appliedInfo }
        else if identifier.hasPrefix("st_") { self = .strategy }
        else { self = .itPassport }
    }

    var title: String {
        switch self {
        case .itPassport: return "ITパスポート"
        case .basicInfo: return "基本情報技術者試験"
        case .appliedInfo: return "応用情報技術者試験"
        case .strategy: return "ITストラテジスト試験"
        }
    }

    var manifestFilename: String {
        switch self {
        case .itPassport: return "manifest.json"
        case .basicInfo: return "manifest-fe.json"
        case .appliedInfo: return "manifest-ap.json"
        case .strategy: return "manifest-st.json"
        }
    }
}

/// Decode the source manifest without rewriting its topics or video metadata.
struct LearningVideoCatalog: Codable {
    let exam: String
    let topics: [LearningVideoTopic]

    func validated() throws -> Self {
        guard let selected = LearningVideoExam.allCases.first(where: { $0.title == exam }), !topics.isEmpty,
              Set(topics.map(\.id)).count == topics.count,
              topics.allSatisfy({ LearningVideoExam(identifier: $0.id) == selected }) else { throw LearningVideoError.invalidCatalog }
        let clips = topics.flatMap { [$0.main] + $0.shorts }
        guard Set(clips.map(\.file)).count == clips.count,
              topics.allSatisfy({ !$0.id.isEmpty && !$0.title.isEmpty && !$0.category.isEmpty }),
              clips.allSatisfy({ Self.validFilename($0.file) && LearningVideoExam(identifier: $0.file) == selected
                  && $0.seconds.isFinite && $0.seconds > 0 })
        else { throw LearningVideoError.invalidCatalog }
        for topic in topics {
            if let preview = topic.main.preview {
                guard Self.validFilename(preview.file), preview.file != topic.main.file,
                      LearningVideoExam(identifier: preview.file) == selected,
                      preview.seconds.isFinite, preview.seconds > 0, preview.seconds < topic.main.seconds,
                      topic.main.access == "premium" else { throw LearningVideoError.invalidCatalog }
            }
            guard ([topic.main] + topic.shorts).allSatisfy({
                $0.access == nil || $0.access == "free" || $0.access == "premium"
            }) else { throw LearningVideoError.invalidCatalog }
        }
        return self
    }

    static func validFilename(_ file: String) -> Bool {
        file.hasSuffix(".mp4") && !file.hasPrefix(".") && !file.contains("/")
            && !file.contains("\\") && !file.contains("..")
            && file.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }

    /// Known exam fields have a stable order. Future fields remain discoverable.
    var categories: [String] {
        let present = Set(topics.map(\.category))
        let preferred = exam == LearningVideoExam.strategy.title ? ["企画", "設計", "開発", "運用保守"]
            : exam != LearningVideoExam.itPassport.title
            ? ["基礎理論", "アルゴリズム・科目B", "アルゴリズム", "コンピュータ", "コンピュータ構成", "システム構成",
               "データベース", "ネットワーク", "セキュリティ", "開発", "開発技術", "マネジメント", "ストラテジ", "午後対策"]
            : ["テクノロジ系", "ストラテジ系", "マネジメント系"]
        return preferred.filter { present.contains($0) } + present.subtracting(preferred).sorted()
    }

    var shorts: [LearningVideoItem] { topics.flatMap { $0.items(shorts: true) } }
}

struct LearningVideoTopic: Codable, Identifiable {
    let id: String
    let title: String
    let category: String
    let main: LearningVideoClip
    let shorts: [LearningVideoClip]

    func items(shorts: Bool) -> [LearningVideoItem] {
        (shorts ? self.shorts : [main]).map {
            LearningVideoItem(topicID: id, topicTitle: title, clip: $0, isShort: shorts)
        }
    }
}

struct LearningVideoClip: Codable {
    let file: String
    let title: String?
    let seconds: Double
    var access: String? = nil
    var preview: LearningVideoPreview? = nil

    var durationLabel: String {
        let seconds = Int(self.seconds.rounded())
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

struct LearningVideoPreview: Codable, Equatable {
    let file: String
    let seconds: Double
}

struct LearningVideoItem: Identifiable {
    var id: String { clip.file }
    let topicID: String
    let topicTitle: String
    let clip: LearningVideoClip
    let isShort: Bool
    var title: String { clip.title ?? topicTitle }
    var isFree: Bool { clip.access == "free" }
    var freePreview: LearningVideoPreview? { isShort ? nil : clip.preview }

    /// Describes the explanation after the published free-preview boundary.
    var premiumContinuation: String {
        let subject = Self.continuationSubjects[topicID] ?? topicTitle
        return "この先では、\(subject)を詳しく解説します。"
    }

    private static let continuationSubjects: [String: String] = [
        "dns": "DNSサーバへの問い合わせの流れ",
        "raid": "RAID0とRAID1の違い",
        "pubkey": "共通鍵暗号と公開鍵暗号の違い",
        "signature": "デジタル署名で改ざんを見つけるしくみ",
        "dhcp_nat": "プライベートIPアドレスとNATのしくみ",
        "subnet": "ネットワークアドレスの求め方",
        "binary": "10進数を2進数に変換する手順",
        "backup": "増分バックアップの保存と復元の手順",
        "availability": "並列システムの稼働率の求め方",
        "cache": "キャッシュメモリで処理が速くなるしくみ",
        "breakeven": "具体的な数字を使った損益分岐点の計算",
        "cia": "機密性・完全性・可用性の具体例",
        "stackqueue": "キューの取り出し順とスタックとの違い",
        "binsearch": "2分探索でデータを見つける手順",
        "malware": "ランサムウェアの被害と対策",
        "https": "サーバ証明書を使って安全に通信するしくみ",
        "database": "SQLを使ってデータを取り出す方法",
        "osi": "各階層の役割と通信の流れ",
        "cpu": "クロック数と命令の実行時間の計算",
        "swot": "カフェの例で考えるSWOT分析",
        "ppm": "金のなる木などの事業の特徴",
        "ipr": "著作権が守るものと産業財産権との違い",
        "abc": "ABC分析で優先順位を決める方法",
        "roi": "ROEの意味と計算方法",
        "wbs": "作業の漏れや重なりを防ぐ分け方",
        "devmodel": "アジャイル開発の進め方",
        "sla": "サービス水準の測定と確認の進め方",
        "audit": "システム監査の手順と証拠の集め方",
        "boxtest": "ホワイトボックステストとの違い",
        "finance": "損益計算書で利益を読み取る方法",
        "privacy": "不正アクセス禁止法で禁止される行為",
        "labor": "請負契約と労働者派遣の違い",
        "crm_scm": "CRMとSCMを見分けるキーワード",
        "dx": "ビッグデータとDXの関係",
        "mix4p": "お茶の販売を例にした4Pの考え方",
        "arrow": "クリティカルパスと全体の所要日数の求め方",
        "incident": "ITILに基づくITサービス管理",
        "internal": "ITガバナンスの役割",
        "fp": "機能数とプログラム行数による見積もりの違い",
        "logic": "ベン図で考える論理演算",
        "firewall": "VPNで安全な通信経路をつくるしくみ",
        "auth": "多要素認証の組み合わせ方",
        "cloud": "仮想化で複数のサーバを動かすしくみ",
        "er": "表を分けて整理する正規化の手順",
        "isms": "リスクの評価方法",
        "bsc": "KGIとKPIの違いと使い分け",
        "rfp": "RFIとRFPの違い",
        "fintech": "フィンテックの具体的なサービス",
        "pmbok": "スコープの決め方",
        "facility": "UPSで停電に備えるしくみ",
        "iot": "IoTで機器とネットワークをつなぐしくみ",
        "ml": "教師あり学習の具体例",
        "soceng": "情報をだまし取られないための対策",
        "pseudo": "擬似言語の代入と処理の読み方",
        "sheet": "相対参照と絶対参照の使い分け",
        "genai": "ハルシネーションなど生成AIを使うときの注意点",
        "hash": "ハッシュ値を比べて改ざんを見つける手順",
        "mailproto": "SMTPやPOP・IMAPによるメールの送受信",
        "memory": "フラッシュメモリなど記憶装置の特徴の違い",
        "qc7": "散布図で2つのデータの関係を読む方法",
        "bpr": "eビジネスの取引形態の違い",
        "oss": "GPLなどOSSライセンスの決まり",
        "toukei": "分散と標準偏差でばらつきを表す方法",
        "datasize": "可逆圧縮と非可逆圧縮の違い",
        "iface": "Bluetoothなど無線インタフェースの特徴",
        "filepath": "絶対パスと相対パスの書き方の違い",
        "fiveforce": "コアコンピタンスとM&Aの考え方",
        "techstrat": "持続的イノベーションと破壊的イノベーションの違い",
        "company": "CSRやSDGsなど企業の社会的責任",
        "shitauke": "下請法で禁止される行為",
        "fusei": "不正のトライアングルの3つの条件",
        "ux": "代替テキストなどアクセシビリティの工夫"
    ]
}

enum LearningVideoPreviewTransition {
    static func progress(position: Double, duration: Double, fadeDuration: Double = 2) -> Double {
        guard position.isFinite, duration.isFinite, duration > 0,
              fadeDuration.isFinite, fadeDuration > 0 else { return 0 }
        let window = min(fadeDuration, duration)
        let fraction = min(max((position - (duration - window)) / window, 0), 1)
        return fraction * fraction * (3 - 2 * fraction)
    }
}

enum LearningVideoError: LocalizedError {
    case invalidCatalog, unavailable, membershipUnconfirmed
    var errorDescription: String? {
        switch self {
        case .invalidCatalog: return "動画の一覧を読み込めませんでした。しばらくしてから再試行してください。"
        case .unavailable: return "動画に接続できませんでした。通信状況を確認して再試行してください。"
        case .membershipUnconfirmed: return "会員情報を確認できませんでした。通信状況を確認して再試行してください。"
        }
    }
}

enum LearningVideoDelivery {
    // Public educational content only. These download tokens grant no write or listing access.
    static var manifestURL: URL {
        URL(string: Bundle.main.object(forInfoDictionaryKey: "ITQuestVideoManifestURL") as? String
            ?? "https://firebasestorage.googleapis.com/v0/b/itquiz-9b027.firebasestorage.app/o/learning-videos%2Faccess-v1%2Fmanifest.json?alt=media&token=5dce6319-8cd5-4dc7-858a-b066e63ef0ab")!
    }

    static func manifestURL(for exam: LearningVideoExam) -> URL {
        let key: String
        switch exam {
        case .itPassport: return manifestURL
        case .basicInfo: key = "ITQuestFEVideoManifestURL"
        case .appliedInfo: key = "ITQuestAPVideoManifestURL"
        case .strategy: key = "ITQuestSTVideoManifestURL"
        }
        if let override = Bundle.main.object(forInfoDictionaryKey: key) as? String,
           let url = URL(string: override) { return url }
        var components = URLComponents(url: manifestURL, resolvingAgainstBaseURL: false)!
        components.path = String(components.path.prefix(through: components.path.lastIndex(of: "/")!)) + exam.manifestFilename
        // Preserve Firebase's encoded object key.
        let marker = components.path.range(of: "/o/")!.upperBound
        let api = String(components.path[..<marker])
        let object = String(components.path[marker...])
        components.percentEncodedPath = api + object.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        return components.url!
    }

    static func url(for file: String) -> URL {
        url(for: file, relativeTo: manifestURL(for: LearningVideoExam(identifier: file)))
    }

    static func url(for file: String, relativeTo manifest: URL) -> URL {
        precondition(LearningVideoCatalog.validFilename(file))
        var components = URLComponents(url: manifest, resolvingAgainstBaseURL: false)!
        // Firebase encodes the complete object key after /o/. Resolve media beside
        // the selected manifest so frozen editions never overwrite older videos.
        let path = components.path
        let directory = String(path.prefix(through: path.lastIndex(of: "/")!))
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/"))
        let objectMarker = "/o/"
        let markerEnd = directory.range(of: objectMarker)!.upperBound
        let apiPath = String(directory[..<markerEnd])
        let objectPath = String(directory[markerEnd...]) + file
        components.percentEncodedPath = apiPath.addingPercentEncoding(withAllowedCharacters: allowed)!
            + objectPath.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        return components.url!
    }
}

struct LearningVideoProgress: Codable, Equatable {
    var seconds: Double = 0
    var completed = false
    // Optional so records saved before the library redesign remain readable.
    var updatedAt: Date?

    /// Completion resets the resume position, but its viewing progress stays full.
    func watchedFraction(duration: Double) -> Double {
        guard duration.isFinite, duration > 0 else { return 0 }
        if completed { return 1 }
        guard seconds.isFinite else { return 0 }
        return min(max(seconds / duration, 0), 1)
    }

    mutating func record(seconds: Double, duration: Double, ended: Bool = false) {
        guard seconds.isFinite, duration.isFinite, duration > 0 else { return }
        self.seconds = min(max(0, seconds), duration)
        updatedAt = Date()
        // Seeking near the end alone does not mark a clip as watched.
        completed = completed || ended
        if ended { self.seconds = 0 }
    }

    func resumePosition(duration: Double) -> Double {
        guard !completed, seconds.isFinite, duration.isFinite, duration > 0,
              seconds < duration - 1 else { return 0 }
        return max(0, seconds)
    }
}
