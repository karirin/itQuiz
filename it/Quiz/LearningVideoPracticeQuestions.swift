import Foundation

/// Reviewed question-bank IDs plus the video scripts’ own questions where no bank match exists.
enum LearningVideoPracticeQuestions {
    static let questionIDs: [String: String] = [
        "dns": "it.3c86ade0256943e485137c29",
        "raid": "it.b5c0e410b1707d6dbeb69e12",
        "pubkey": "it.d9e63bceff07c7ca2ebc9802",
        "signature": "it.605b54b35d3450af833ab53a",
        "dhcp_nat": "it.e922f6bebc4f2cd05e254d13",
        "subnet": "it.5c4629aa5f151c0b3d244fbd",
        "binary": "it.594c0afeccd7a550bc8b5d11",
        "backup": "it.a05a23d47c3d2862f436d1fc",
        "availability": "it.c7734f9a1a769b262d3ce3e7",
        "cache": "it.10925b276cab6f6881250987",
        "breakeven": "it.a2da1c22b5ec30cebc5a0302",
        "cia": "it.a380b56324fe13c66a44109c",
        "stackqueue": "it.ec6a4a176ad9ef3f4ad5bd2d",
        "binsearch": "it.4e518e8870386cdd63020a8f",
        "malware": "it.0073c7d34cd09ebb32abdd33",
        "https": "it.8824f83719d100bf8511c933",
        "database": "it.e25022af0602c6d3b86c92f5",
        "osi": "it.225d7edbfdc2d2697c00f8bb",
        "cpu": "it.0827bc8f7fd937b996692f55",
        "swot": "it.290c8b555660d5124e01a24b",
        "ppm": "it.938b8c4f6bdfd6446c9ca690",
        "ipr": "it.40f9c3e8008a92397b089840",
        "abc": "it.91470958306fd87807279f61",
        "roi": "it.1559945da5ba7e9c96d69b61",
        "wbs": "it.bd94e8ddefcbbeb2011ed364",
        "devmodel": "it.08de118da82fa8dded8ddf63",
        "sla": "it.9591b174ccb134c7d2574df0",
        "audit": "it.410ef1a7d3d22314f9e2e8ca",
        "boxtest": "it.375c3f052f653f10e8e81360",
        "finance": "it.2652cd5726d1866b197d2052",
        "privacy": "it.f57b91cfaef484491b0c94a1",
        "labor": "it.bbad31641ba21f3b183164d2",
        "crm_scm": "it.982cb87b1fec9f23190622b7",
        "dx": "it.beff7ac9353e0a41d03d7a7d",
        "mix4p": "it.63890a015f22b8474f493cb3",
        "arrow": "it.ab20d3176ad946f55a8769fa",
        "incident": "it.e9c347c48916f5977418f605",
        "fp": "it.c95bb6d65879edbd9445d35b",
        "logic": "it.0a3730fae4ecec94235740ba",
        "firewall": "it.79c73d1d066ef0bd2a90218b",
        "auth": "it.85fb350a32dc4d13337dbd16",
        "cloud": "it.8ab8084ef3651cfa755c5b51",
        "er": "it.e17f76bca3667a7d54498062",
        "isms": "it.90c166c0f1e5810befefaa18",
        "bsc": "it.63fce64e93d2b41411eb075e",
        "rfp": "it.1bd6b05f0952338ef79fa65d",
        "fintech": "it.b0d3e3431cc3603ae90f0de3",
        "pmbok": "it.2f6e73f5cdc50f34ea029d27",
        "facility": "it.4b9859da5fabe19ec3f647e1",
        "iot": "it.76cded99081fec18c143691d",
        "ml": "it.fb950132b222f2a898cc288f",
        "soceng": "it.c881257683b26ba1d30f9ccc",
        "pseudo": "it.925762305190a7007fef6752",
        "sheet": "it.a15bf24286392d2f215bd120",
        "fe_complement": "fe.legacy.basic.118",
        "fe_float": "fe.legacy.basic.138",
        "fe_bitmask": "fe.20261018.basic.001",
        "fe_stats": "fe.legacy.basic.121",
        "fe_huffman": "fe.legacy.basic.122",
        "fe_rpn": "fe.legacy.basic.135",
        "fe_automaton": "fe.legacy.basic.124",
        "fe_pseudo": "fe.legacy.basic.133",
        "fe_array": "fe.legacy.basic.132",
        "fe_order": "fe.legacy.basic.131",
        "fe_sort": "fe.20261018.basic.016",
        "fe_recursion": "fe.legacy.basic.134",
        "fe_list": "fe.legacy.basic.136",
        "fe_tree": "fe.legacy.basic.127",
        "fe_hash": "fe.20261018.basic.018",
        "fe_traceb": "fe.legacy.basic.143",
        "fe_pipeline": "fe.legacy.technology.036",
        "fe_cache": "fe.legacy.technology.035",
        "fe_paging": "fe.legacy.technology.040",
        "fe_mtbf": "fe.legacy.management.065",
        "fe_task": "fe.legacy.technology.039",
        "fe_sql": "fe.legacy.technology.044",
        "fe_normal": "fe.legacy.technology.043",
        "fe_acid": "fe.legacy.technology.010",
        "fe_tcpip": "fe.legacy.technology.049",
        "fe_cidr": "fe.legacy.technology.048",
        "fe_routing": "fe.legacy.technology.052",
        "fe_hybrid": "fe.legacy.technology.053",
        "fe_pki": "fe.legacy.technology.032",
        "fe_attack": "fe.legacy.technology.057",
        "fe_secure": "fe.20261018.technology.006",
        "fe_waf": "fe.legacy.basic.089",
        "fe_oop": "fe.legacy.basic.025",
        "fe_evm": "fe.legacy.management.040",
        "fe_estimate": "fe.legacy.management.041",
        "fe_transfer": "fe.legacy.basic.140",
        "fe_errdetect": "fe.legacy.basic.147",
        "fe_lock": "fe.legacy.technology.046",
        "fe_er": "fe.legacy.basic.027",
        "fe_risk": "fe.20261018.management.009",
        "fe_breakeven": "fe.20261018.strategy.001",
        "fe_graph": "fe.20261018.basic.015",
        "fe_devmodel": "fe.legacy.management.048",
        "fe_itsm": "fe.20261018.management.006",
        "fe_audit": "fe.legacy.management.062",
        "fe_decision": "fe.20261018.strategy.004",
        "fe_law": "fe.legacy.strategy.066",
        "fe_ipv6": "fe.20261018.technology.003",
        "fe_secb": "fe.legacy.technology.056",
        "fe_ppm": "fe.legacy.strategy.058",
        "internal": "it.video.internal.1",
        "fe_mm1": "fe.video.mm1.1",
        "fe_uml": "fe.video.uml.1",
        "fe_coverage": "fe.video.coverage.1",
        "fe_lp": "fe.video.lp.1",
        "fe_eoq": "fe.video.eoq.1",
        "fe_radix": "fe.video.radix.1",
        "fe_critical": "fe.video.critical.1",
        "fe_authn": "fe.video.authn.1",
        "fe_interrupt": "fe.video.interrupt.1",
        "fe_testtech": "fe.video.testtech.1",
        "ap_amdahl": "ap.20261018.basic.001",
        "ap_cpi": "ap.20261018.basic.002",
        "ap_cachemap": "ap.20261018.basic.003",
        "ap_pagerep": "ap.20261018.basic.004",
        "ap_order": "ap.20261018.basic.006",
        "ap_dp": "ap.20261018.basic.008",
        "ap_bst": "ap.20261018.basic.009",
        "ap_heap": "ap.20261018.basic.010",
        "ap_hashtbl": "ap.20261018.basic.011",
        "ap_dijkstra": "ap.20261018.basic.012",
        "ap_normal": "ap.20261018.basic.013",
        "ap_multiprog": "ap.20261018.basic.015",
        "ap_prob": "ap.20261018.basic.016",
        "ap_confusion": "ap.20261018.basic.017",
        "ap_addr": "ap.20261018.basic.019",
        "ap_merge": "ap.20261018.basic.020",
        "ap_np": "ap.legacy.basic.047",
        "ap_quantum": "ap.legacy.basic.059",
        "ap_cap": "ap.legacy.basic.076",
        "ap_txlock": "ap.20261018.technology.001",
        "ap_join": "ap.20261018.technology.002",
        "ap_longest": "ap.20261018.technology.003",
        "ap_tcpwin": "ap.20261018.technology.004",
        "ap_lb": "ap.20261018.technology.005",
        "ap_mq": "ap.20261018.technology.006",
        "ap_csrf": "ap.20261018.technology.007",
        "ap_salt": "ap.20261018.technology.008",
        "ap_sso": "ap.20261018.technology.009",
        "ap_cachestrat": "ap.20261018.technology.010",
        "ap_zerotrust": "ap.legacy.technology.012",
        "ap_container": "ap.legacy.technology.003",
        "ap_microservice": "ap.legacy.technology.002",
        "ap_evm": "ap.20261018.management.001",
        "ap_pert": "ap.20261018.management.003",
        "ap_riskev": "ap.20261018.management.004",
        "ap_problem": "ap.20261018.management.006",
        "ap_audit": "ap.20261018.management.008",
        "ap_npv": "ap.20261018.strategy.001",
        "ap_abc": "ap.20261018.strategy.005",
        "ap_toc": "ap.20261018.strategy.010",
        "genai": "it.8daa4e99cd30b5001cd220b5",
        "hash": "it.ea0f8292942fae5b21556f51",
        "mailproto": "it.0edb16b1c20e2e7db2e3fab6",
        "memory": "it.45c43d3ede2b4923e62488de",
        "qc7": "it.ecfa3e0641c0fdb8b234eed6",
        "bpr": "it.91d3cd2494789e0c4440d4dd",
        "oss": "it.5f40a0d8e8595abeb9310778",
        "toukei": "it.fff9777416a32c1367059cf4",
        "datasize": "it.bc76762efc1c122ba8d8819f",
        "iface": "it.8fb5934ce3ce92c068500645",
        "fiveforce": "it.99bcc446a1119c462c257928",
        "techstrat": "it.d5acaa8ba0ca78ee6e4032e7",
        "company": "it.86f48879b2817ecf5be3ce18",
        "fusei": "it.d1b2176b53152c6c6589a742",
        "ux": "it.72613ac6cfde47725acfc68b",
        "fe_logicgate": "it.48be0a81742bc7fca745561d",
        "fe_charcode": "it.d6ab10a5af8a04963b57fc0c",
        "fe_ml": "fe.legacy.strategy.019",
        "fe_lan": "fe.legacy.technology.051",
        "fe_sysconf": "fe.20261018.technology.009",
        "fe_btree": "fe.legacy.technology.047",
        "fe_pattern": "fe.legacy.strategy.013",
        "fe_bcp": "fe.20261018.management.007",
        "ap_nosql": "ap.legacy.strategy.039",
        "ap_scrum": "ap.legacy.technology.032",
        "ap_change": "ap.legacy.management.010",
        "ap_bcp": "ap.legacy.strategy.068",
        // ITストラテジスト(試作)。学習モードの各分野一覧の n 問目(1始まり)を指す
        "st_governance": "st.kikaku.129",
        "st_ea": "st.sekkei.171",
        "st_requirement": "st.kaihatu.14",
        "st_sla": "st.unyouhoshu.16",
    ]

    /// The exact confirmation questions in the source videos, with reviewed explanations.
    /// These stay in video practice and do not change ordinary quiz pools or saved results.
    private static let videoQuestions: [String: QuizQuestion] = [
        "it.video.internal.1": QuizQuestion(id: "it.video.internal.1",
            question: "事業活動に関わる法令の遵守などを目的の一つとして, 統制環境, リスクの評価と対応, 統制活動, 情報と伝達, モニタリング, IT への対応から構成される取組はどれか。",
            choices: ["内部統制", "CMMI", "リスク管理", "ITIL"],
            correctAnswerIndex: 0,
            explanation: "内部統制は、業務の有効性・効率性、報告の信頼性、事業活動に関わる法令などの遵守、資産の保全を目的とする取組です。統制環境、リスクの評価と対応、統制活動、情報と伝達、モニタリング、ITへの対応の6つの基本的要素から構成されます。\n\nCMMIはプロセス改善のモデル、ITILはITサービスマネジメントのベストプラクティスをまとめたものです。リスク管理はリスクへの対応を扱いますが、設問の6要素から構成される取組は内部統制です。"),
        "fe.video.mm1.1": QuizQuestion(id: "fe.video.mm1.1",
            question: "平均到着間隔が10分、平均サービス時間が8分のM/M/1の待ち行列モデルで、平均待ち時間は何分か。",
            choices: ["8分", "32分", "40分", "10分"],
            correctAnswerIndex: 1,
            explanation: "利用率ρは、平均サービス時間÷平均到着間隔なので、8÷10＝0.8です。\n\nM/M/1の平均待ち時間は、ρ÷(1−ρ)×平均サービス時間です。したがって、0.8÷0.2×8＝32分となります。サービスを受ける8分も含めた平均応答時間は40分ですが、ここでは待ち時間を問われています。"),
        "fe.video.uml.1": QuizQuestion(id: "fe.video.uml.1",
            question: "UMLのクラス図で、全体が消滅すると部分も消滅する、強い全体―部分の関係を表すものはどれか。",
            choices: ["汎化", "集約", "コンポジション", "依存"],
            correctAnswerIndex: 2,
            explanation: "コンポジションは、全体と部分の強い所有関係を表します。部分は全体に属し、全体が消滅すると部分も消滅します。クラス図では、全体側に塗りつぶしたひし形を付けます。\n\n集約は白いひし形で表し、部分が全体とは独立して存在できる関係です。汎化は継承の関係、依存は一方の変更が他方に影響する関係を表します。"),
        "fe.video.coverage.1": QuizQuestion(id: "fe.video.coverage.1",
            question: "「x＞0 ならば y←1 とする（偽のときは何もしない）」処理について、判定条件網羅（分岐網羅）を満たすテストケースの組はどれか。",
            choices: ["x＝1 だけ", "x＝0 だけ", "x＝1 と x＝0", "x＝1 と x＝2"],
            correctAnswerIndex: 2,
            explanation: "判定条件網羅（分岐網羅）では、判定が真になる場合と偽になる場合を、どちらも少なくとも1回実行します。\n\nx＝1では「x＞0」が真となり、x＝0では偽となるので、この2つで分岐網羅を満たします。x＝1とx＝2は、どちらも真になるため偽側を確認できません。"),
        "fe.video.lp.1": QuizQuestion(id: "fe.video.lp.1",
            question: "製品A、Bの1個当たり利益は3万円、2万円である。機械時間はA、Bとも1個1時間で1日4時間まで、材料はAが2kg、Bが1kgで1日6kgまで使える。1日の利益の最大値は何万円か。",
            choices: ["8万円", "9万円", "10万円", "12万円"],
            correctAnswerIndex: 2,
            explanation: "Aの生産数をa、Bの生産数をbとすると、制約はa＋b≦4、2a＋b≦6、a≧0、b≧0です。利益は3a＋2b万円となります。\n\n制約を満たす領域の頂点で比較すると、(a,b)＝(0,0)で0万円、(0,4)で8万円、(3,0)で9万円、(2,2)で10万円です。したがってAを2個、Bを2個作ると、利益は最大10万円になります。"),
        "fe.video.eoq.1": QuizQuestion(id: "fe.video.eoq.1",
            question: "年間需要量が2,000個、1回当たりの発注費用が4,000円、1個当たりの年間保管費用が100円のとき、経済的発注量は何個か。",
            choices: ["283個", "400個", "800個", "160,000個"],
            correctAnswerIndex: 1,
            explanation: "経済的発注量は、発注費用と在庫保管費用の合計が最小になる1回当たりの発注量です。\n\n年間需要量をD、1回の発注費用をS、1個当たりの年間保管費用をHとすると、経済的発注量は√(2DS÷H)です。√(2×2,000×4,000÷100)＝√160,000＝400個となります。160,000は平方根を取る前の値です。"),
        "fe.video.radix.1": QuizQuestion(id: "fe.video.radix.1",
            question: "8進数の57を16進数で表したものはどれか。",
            choices: ["2F", "39", "57", "5E"],
            correctAnswerIndex: 0,
            explanation: "8進数57は、10進数では5×8＋7＝47です。47を16で割ると商が2、余りが15なので、16進数では2Fとなります。\n\n2進数を経由する場合は、8進数の各桁を3ビットにして101 111と表し、4ビットずつ区切り直して0010 1111にします。0010が2、1111がFです。"),
        "fe.video.critical.1": QuizQuestion(id: "fe.video.critical.1",
            question: "作業A〜Eの日数はA4日、B3日、C5日、D4日、E2日。CとEはAの後に、DはBとEの後に開始できる。CとDの完了で終了するとき、最短の所要日数は何日か。",
            choices: ["7日", "9日", "10日", "18日"],
            correctAnswerIndex: 2,
            explanation: "Aの完了は4日後、Bの完了は3日後です。CはAの後に始めるため、4＋5＝9日後に完了します。EはAの後なので、4＋2＝6日後に完了します。\n\nDはBとEの両方の完了を待つため、開始は6日後、完了は6＋4＝10日後です。CとDがどちらも終わるのは10日後となります。クリティカルパスはA→E→Dです。"),
        "fe.video.authn.1": QuizQuestion(id: "fe.video.authn.1",
            question: "チャレンジレスポンス認証方式で、利用者の端末からサーバへ送られるものはどれか。",
            choices: ["パスワードそのもの", "パスワードにチャレンジを付けた文字列", "パスワードとチャレンジから計算したハッシュ値", "サーバの秘密鍵"],
            correctAnswerIndex: 2,
            explanation: "チャレンジレスポンス認証では、サーバが送るチャレンジ（毎回変わる値）とパスワードなどの秘密情報から、端末がレスポンスを計算して送信します。この設問では、その計算結果であるハッシュ値を送ります。\n\nパスワードそのものは送信しません。また、パスワードにチャレンジをそのまま連結した文字列を送る方法では、パスワードを隠せません。"),
        "fe.video.interrupt.1": QuizQuestion(id: "fe.video.interrupt.1",
            question: "プログラムの実行中に、0による除算が行われたときに発生する割込みはどれか。",
            choices: ["入出力割込み", "タイマ割込み", "プログラム割込み", "機械チェック割込み"],
            correctAnswerIndex: 2,
            explanation: "0による除算や不正な命令の実行など、プログラムの実行に起因して発生するものは、プログラム割込みです。内的割込みに分類されます。\n\n入出力割込みは入出力処理の完了など、タイマ割込みは設定した時間の経過、機械チェック割込みはハードウェアの異常などによって発生します。"),
        "fe.video.testtech.1": QuizQuestion(id: "fe.video.testtech.1",
            question: "入力値が1以上100以下のとき有効とするプログラムを、限界値分析によってテストする。テストデータの組合せとして適切なものはどれか。",
            choices: ["0, 1, 100, 101", "1, 50, 100", "−1, 50, 101", "50, 51, 52"],
            correctAnswerIndex: 0,
            explanation: "限界値分析では、入力範囲の境界と、そのすぐ外側の値を重点的に確認します。\n\n有効範囲が1以上100以下なら、下限付近の0・1と上限付近の100・101を試すことで、境界の内外を確認できます。これにより「以上」と「より大きい」などの判定の誤りを見つけやすくなります。"),
    ]
    /// ITストラテジストの一覧(QuizSystem*ListView)には問題IDがないため、動画の確認問題と同じ1問を写して持つ。
    /// 一覧側と一字一句同じであることは Scripts/test-learning-video-practice-questions.sh で確認する。
    /// 通常の出題や復習の保存には影響しない。
    static let strategistQuestions: [String: QuizQuestion] = [
        "st.kikaku.129": QuizQuestion(id: "st.kikaku.129",
            question: "ITガバナンスにおいて、情報システムのリスクを評価するために用いるフレームワークはどれですか？",
            choices: ["ITIL", "COBIT", "PRINCE2", "PMBOK"],
            correctAnswerIndex: 1,
            explanation: "COBITは、情報システムのリスクを評価するために用いるフレームワークです。"),
        "st.sekkei.171": QuizQuestion(id: "st.sekkei.171",
            question: "エンタープライズアーキテクチャの利点は次のうちどれですか？",
            choices: ["開発スピードが遅くなる", "ユーザーインターフェースが複雑になる", "システムのパフォーマンスが低下する", "システムの一貫性と統合性を高める"],
            correctAnswerIndex: 3,
            explanation: "エンタープライズアーキテクチャは、システム全体の一貫性と統合性を高めるためのフレームワークを提供します。"),
        "st.kaihatu.14": QuizQuestion(id: "st.kaihatu.14",
            question: "要求工学（リクワイアメントエンジニアリング）の主要な目的は次のうちどれですか？",
            choices: ["コードの最適化を行う", "ユーザのニーズを正確に把握する", "システムの運用手順を定義する", "プロジェクトのスケジュールを作成する"],
            correctAnswerIndex: 1,
            explanation: "要求工学は、ユーザのニーズや要求を正確に把握し、それに基づいてシステムの要件を定義することを目的としています。"),
        "st.unyouhoshu.16": QuizQuestion(id: "st.unyouhoshu.16",
            question: "サービスレベルアグリーメント（SLA）の役割は何ですか？",
            choices: ["ユーザーの満足度を向上させるため", "システムのコストを削減するため", "サービスの提供者と受益者間で合意されたサービスの品質基準を明確にするため", "システムのパフォーマンスを向上させるため"],
            correctAnswerIndex: 2,
            explanation: "サービスレベルアグリーメント（SLA）は、サービスの提供者と受益者間で合意されたサービスの品質基準を明確にするための文書です。"),
    ]
    private static let itQuestions = Dictionary(ITPassportQuestionBank.all.compactMap { q in q.id.map { ($0, q) } }, uniquingKeysWith: { first, _ in first })
    private static let feQuestions = Dictionary(FundamentalQuestionBank.all.compactMap { q in q.id.map { ($0, q) } }, uniquingKeysWith: { first, _ in first })
    private static let apQuestions = Dictionary(AppliedQuestionBank.all.compactMap { q in q.id.map { ($0, q) } }, uniquingKeysWith: { first, _ in first })
    private static let additions: [String: [[QuizQuestion]]] = {
        guard let url = Bundle.main.url(forResource: "LearningVideoPracticeBank", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let bank = try? JSONDecoder().decode([String: [[QuizQuestion]]].self, from: data) else {
            assertionFailure("Missing or invalid video practice bank")
            return [:]
        }
        return bank
    }()

    /// Look up only the new variants. The original may already be in a study bank.
    static func supplement(topic: String, variant: String) -> QuizQuestion? {
        let prefix: String
        switch LearningVideoExam(identifier: topic) {
        case .itPassport: prefix = "it"
        case .basicInfo: prefix = "fe"
        case .appliedInfo, .strategy: return nil
        }
        let id = "\(prefix).video.\(topic).practice.\(variant)"
        return additions[topic]?.joined().first { $0.id == id }
    }

    /// Each family contains variations on one concept or calculation.
    static func families(for topicID: String) -> [[QuizQuestion]] {
        guard let id = questionIDs[topicID] else { return [] }
        let original: QuizQuestion?
        switch LearningVideoExam(identifier: topicID) {
        case .itPassport: original = itQuestions[id] ?? videoQuestions[id]
        // Some basic-info lessons confirm with the IT Passport question shown in the video.
        case .basicInfo: original = feQuestions[id] ?? (id.hasPrefix("it.") ? itQuestions[id] : nil) ?? videoQuestions[id]
        case .appliedInfo:
            // AP uses the matching in-app question from the lesson's quiz.
            guard let question = apQuestions[id], question.hasValidAnswer else { return [] }
            return [[question]]
        case .strategy:
            // 応用情報と同じく、動画の確認問題1問だけを使う。
            guard let question = strategistQuestions[id], question.hasValidAnswer else { return [] }
            return [[question]]
        }
        guard let question = original, question.hasValidAnswer else { return [] }
        // Lessons added without a reviewed variant pool use their video's question alone, as AP does.
        guard var groups = additions[topicID] else { return [[question]] }
        guard groups.count >= roundSize else { return [] }
        groups[0].insert(question, at: 0)
        return groups
    }

    static let roundSize = 5

    static func questionCount(for topicID: String) -> Int {
        min(roundSize, families(for: topicID).count)
    }

    static func draw(from groups: [[QuizQuestion]], excluding previous: [QuizQuestion] = []) -> [QuizQuestion] {
        var rng = SystemRandomNumberGenerator()
        return draw(from: groups, excluding: previous, using: &rng)
    }

    static func draw<R: RandomNumberGenerator>(from groups: [[QuizQuestion]], excluding previous: [QuizQuestion],
                                                using rng: inout R) -> [QuizQuestion] {
        let seen = Set(previous.compactMap(\.id))
        return groups.shuffled(using: &rng).prefix(roundSize).compactMap { group in
            group.filter { !seen.contains($0.id ?? "") }.randomElement(using: &rng)
        }
    }
}
