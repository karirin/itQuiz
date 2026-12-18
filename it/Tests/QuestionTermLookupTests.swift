import Foundation

// No bank, account, or network is needed to exercise the real glossary matcher.
enum ITPassportQuestionBank { static let all: [QuizQuestion] = [] }

@main
struct QuestionTermLookupTests {
    static func main() {
        func names(_ text: String) -> [String] {
            QuestionTermLookup.matches(in: text).map(\.term.term)
        }
        precondition(names("DNSでIPアドレスを取得する。DNSは名前を変換する。") == ["DNS", "IPアドレス", "DNS"])
        precondition(names("ＤＮＳとｄｎｓを使う") == ["DNS", "DNS"])
        precondition(names("HTTPSとHTTP、OSSとOS、生成AIとAI、無線LANとLAN") == ["HTTPS", "HTTP", "OSS", "OS", "生成AI", "AI", "無線LAN", "LAN"])
        precondition(names("XDNS DNS2 DNS_name PAID iOS") == [])
        precondition(names("アルバイトとキューピッド") == [])
        precondition(names("") == [] && names("説明が登録されていない単語") == [])
        precondition(QuestionTermLookup.matches(in: "DNS", terms: []).isEmpty)
        let text = "🧑‍💻DNSを使う。\nIPアドレスを確認する。"
        let matches = QuestionTermLookup.matches(in: text)
        precondition(matches.count == 2)
        precondition(matches.map { (text as NSString).substring(with: $0.range) } == ["DNS", "IPアドレス"])
        for left in matches.indices {
            for right in matches.indices where left != right {
                precondition(NSIntersectionRange(matches[left].range, matches[right].range).length == 0)
            }
        }
        func excluded(_ stem: String, _ choices: [String], _ explanation: String,
                      correct: Int = 0) -> Set<String> {
            QuestionTermLookup.excludedTermIDs(for: QuizQuestion(
                question: stem, choices: choices, correctAnswerIndex: correct, explanation: explanation))
        }
        // 用語そのものの定義を聞く問題。説明文の選択肢でも下線を出さない。
        precondition(excluded("DNSの役割はどれか。", ["名前をアドレスに変換", "通信を暗号化"],
                              "DNSはドメイン名をIPアドレスに変換する。").contains("t.dns"))
        precondition(excluded("「DNS（Domain Name System）」の役割は？", ["名前を解決する", "暗号化する"],
                              "名前から通信先を調べる。").contains("t.dns"))
        precondition(excluded("オペレーティングシステム(OS)の主な役割は何か？",
                              ["資源の管理", "メールの送信"], "基本ソフトウェアの働き。").contains("t.os"))
        // 正誤にかかわらず全選択肢を除外し、消去法のヒントにしない。
        let choices = ["DNS", "HTTP", "HTTPS", "IPアドレス"]
        let first = excluded("DNSとHTTPを比較する。", choices, "通信方式を選ぶ。")
        precondition(first.contains("t.dns") && first.contains("t.http"))
        precondition(first == excluded("DNSとHTTPを比較する。", choices.reversed(), "通信方式を選ぶ。", correct: 3))
        // 関連語の定義に答えが含まれる場合も隠す（DNSの説明にIPアドレス）。
        precondition(excluded("DNSを使う。", ["IPアドレス", "識別子"], "対応先を選ぶ。").contains("t.dns"))
        // 解答に関係しない背景の用語は引き続き確認できる。
        precondition(!excluded("DNSを使う部署の予算を計算する。", ["100万円", "200万円"],
                               "費用を合計すると100万円になる。").contains("t.dns"))
        precondition(excluded("ＤＮＳの役割は？", ["ｄｎｓ", "HTTP"], "通信を選ぶ。").contains("t.dns"))
        precondition(excluded("DNSの役割は？", ["名前解決"], "").contains("t.dns"))
        precondition(excluded("DNSの役割は？", ["名前解決"], "説明", correct: 4).contains("t.dns"))
        precondition(LearningLibraryAccessPolicy.canReadTerm("t.malware", subscribed: false))
        precondition(!LearningLibraryAccessPolicy.canReadTerm("t.dns", subscribed: false))
        precondition(LearningLibraryAccessPolicy.canReadTerm("t.dns", subscribed: true))
        print("QuestionTermLookupTests passed: longest terms, Latin boundaries, fullwidth/case, repeated terms, Japanese boundaries, UTF-16 and existing access policy")
    }
}
