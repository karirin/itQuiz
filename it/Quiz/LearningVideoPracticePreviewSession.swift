import Foundation

/// Shared practice state. The default DNS questions are used only by the design preview.
struct LearningVideoPracticePreviewSession {
    enum Phase { case videoEnd, question, result, nextVideo, replay }
    static let questions: [QuizQuestion] = [
        QuizQuestion(id: "video-preview.dns.1",
            question: "example.comのようなドメイン名から、対応するIPアドレスを調べる仕組みはどれか。",
            choices: ["DNS", "DHCP", "SMTP", "HTTP"], correctAnswerIndex: 0,
            explanation: "DNSは、ドメイン名に対応するIPアドレスを調べる仕組みです。この処理を「名前解決」といいます。\n\nDHCPはネットワーク設定の自動割当て、SMTPはメール送信、HTTPはWebのデータ通信に使います。"),
        QuizQuestion(id: "video-preview.dns.2",
            question: "ネットワークに接続した端末へ、IPアドレスなどの設定を自動で割り当てる仕組みはどれか。",
            choices: ["DNS", "DHCP", "SMTP", "FTP"], correctAnswerIndex: 1,
            explanation: "DHCPは、端末へIPアドレスなどのネットワーク設定を自動で割り当てます。\n\nDNSは名前から通信先を調べる役割、DHCPは端末のネットワーク設定を行う役割です。"),
        QuizQuestion(id: "video-preview.dns.3",
            question: "ドメイン名ではWebサイトを開けず、IPアドレスを指定すると開けた。まず確認したい設定はどれか。",
            choices: ["画面の解像度", "プリンタの設定", "DNSサーバの設定", "キーボードの設定"], correctAnswerIndex: 2,
            explanation: "IPアドレスでは接続できるため、ドメイン名からIPアドレスを調べる名前解決に問題がある可能性があります。\n\nこの場合は、DNSサーバの設定や応答状況を確認します。")
    ]

    let practiceQuestions: [QuizQuestion]
    init(questions: [QuizQuestion] = Self.questions) {
        precondition(!questions.isEmpty && questions.allSatisfy { $0.hasValidAnswer })
        practiceQuestions = questions
        answers = Array(repeating: nil, count: questions.count)
        queue = Array(questions.indices)
    }

    var phase: Phase = .videoEnd
    private(set) var answers: [Int?] = Array(repeating: nil, count: 3)
    private(set) var queue = [0, 1, 2]
    private(set) var position = 0
    private(set) var isReviewingVideo = false
    private var isRetry = false

    var originalIndex: Int { queue[position] }
    var question: QuizQuestion { practiceQuestions[originalIndex] }
    var selected: Int? { answers[originalIndex] }
    var isLastQuestion: Bool { position + 1 == queue.count }
    var correctCount: Int { practiceQuestions.indices.filter { answers[$0] == practiceQuestions[$0].correctAnswerIndex }.count }
    var completedRoundCorrectCount: Int? {
        guard !isRetry, !answers.contains(nil) else { return nil }
        return correctCount
    }
    var incorrectIndices: [Int] { practiceQuestions.indices.filter { answers[$0] != practiceQuestions[$0].correctAnswerIndex } }

    mutating func start() {
        answers = Array(repeating: nil, count: practiceQuestions.count)
        queue = Array(practiceQuestions.indices)
        position = 0
        isReviewingVideo = false
        isRetry = false
        phase = .question
    }

    @discardableResult mutating func answer(_ index: Int) -> Bool {
        guard phase == .question, selected == nil,
              index == -1 || question.choices.indices.contains(index) else { return false }
        answers[originalIndex] = index
        return true
    }

    mutating func advance() {
        guard phase == .question, selected != nil else { return }
        if isLastQuestion { phase = .result } else { position += 1 }
    }

    mutating func retry() {
        guard phase == .result, !incorrectIndices.isEmpty else { return }
        isRetry = true
        queue = incorrectIndices
        for index in queue { answers[index] = nil }
        position = 0
        phase = .question
    }

    mutating func reviewVideo() {
        guard phase == .question, selected != nil else { return }
        isReviewingVideo = true
        phase = .replay
    }

    mutating func returnFromVideo() {
        phase = isReviewingVideo ? .question : .videoEnd
        isReviewingVideo = false
    }
}
