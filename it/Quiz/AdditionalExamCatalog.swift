import Foundation

enum AdditionalExam: String, CaseIterable {
    case securityManagement = "sg"
    case securitySpecialist = "sc"
    case networkSpecialist = "nw"
    case databaseSpecialist = "db"

    var title: String {
        switch self {
        case .securityManagement: return "情報セキュリティマネジメント"
        case .securitySpecialist: return "情報処理安全確保支援士"
        case .networkSpecialist: return "ネットワークスペシャリスト"
        case .databaseSpecialist: return "データベーススペシャリスト"
        }
    }

    struct Category: Identifiable {
        let level: QuizLevel
        let title: String
        let subtitle: String
        let symbol: String
        var id: String { level.description }
        var questions: [QuizQuestion] { AdditionalExamQuestionBank.questions(for: level) }
    }

    var categories: [Category] {
        switch self {
        case .securityManagement:
            return [
                .init(level: .sgBasic, title: "セキュリティの基礎", subtitle: "情報資産・リスク・基本用語", symbol: "book.fill"),
                .init(level: .sgThreats, title: "脅威と対策", subtitle: "サイバー攻撃・認証・暗号", symbol: "shield.fill"),
                .init(level: .sgManagement, title: "管理とルール", subtitle: "情報管理・関連法規", symbol: "checklist"),
                .init(level: .sgPractice, title: "事例問題", subtitle: "業務の場面から考える", symbol: "bubble.left.and.bubble.right.fill")
            ]
        case .securitySpecialist:
            return [
                .init(level: .scTechnology, title: "セキュリティ技術", subtitle: "暗号・認証・アクセス制御", symbol: "lock.shield.fill"),
                .init(level: .scAttacks, title: "攻撃と対策", subtitle: "脆弱性・サイバー攻撃", symbol: "shield.fill"),
                .init(level: .scManagement, title: "セキュリティ管理", subtitle: "リスク管理・運用", symbol: "checklist"),
                .init(level: .scRelated, title: "関連知識", subtitle: "ネットワーク・開発・法規", symbol: "square.stack.3d.up.fill")
            ]
        case .networkSpecialist:
            return [
                .init(level: .nwBasic, title: "ネットワークの基礎", subtitle: "プロトコル・通信の仕組み", symbol: "network"),
                .init(level: .nwDesign, title: "ネットワーク設計", subtitle: "構成・性能・可用性", symbol: "point.3.connected.trianglepath.dotted"),
                .init(level: .nwOperations, title: "運用と障害対応", subtitle: "監視・調査・復旧", symbol: "waveform.path.ecg"),
                .init(level: .nwSecurity, title: "セキュリティ", subtitle: "安全なネットワークの構築", symbol: "shield.fill")
            ]
        case .databaseSpecialist:
            return [
                .init(level: .dbBasic, title: "データベースの基礎", subtitle: "データモデル・正規化", symbol: "externaldrive.fill"),
                .init(level: .dbSQL, title: "SQL", subtitle: "検索・集計・データ操作", symbol: "chevron.left.forwardslash.chevron.right"),
                .init(level: .dbDesign, title: "設計と実装", subtitle: "制約・索引・トランザクション", symbol: "square.stack.3d.up.fill"),
                .init(level: .dbOperations, title: "運用と管理", subtitle: "性能・バックアップ・権限", symbol: "gearshape.fill")
            ]
        }
    }

    var reviewLevel: QuizLevel {
        switch self {
        case .securityManagement: return .incorrectSGAnswer
        case .securitySpecialist: return .incorrectSCAnswer
        case .networkSpecialist: return .incorrectNWAnswer
        case .databaseSpecialist: return .incorrectDBAnswer
        }
    }
}

extension QuizLevel {
    var additionalExam: AdditionalExam? {
        AdditionalExam.allCases.first { exam in
            self == exam.reviewLevel || exam.categories.contains { $0.level == self }
        }
    }

    /// Each practice field has its own artwork; legacy levels retain their existing names.
    var battleAssetLevel: QuizLevel { self }

    var additionalExamBackgroundName: String? {
        guard let exam = additionalExam,
              exam.categories.contains(where: { $0.level == self }) else { return nil }
        return "\(description)Background"
    }
}

enum AdditionalExamQuestionBank {
    static func questions(for level: QuizLevel) -> [QuizQuestion] {
        switch level {
        case .sgBasic: return sgBasic + sgBasicSupplement
        case .sgThreats: return sgThreats + sgThreatsSupplement
        case .sgManagement: return sgManagement + sgManagementSupplement
        case .sgPractice: return sgPractice + sgPracticeSupplement
        case .scTechnology: return scTechnology + scTechnologySupplement
        case .scAttacks: return scAttacks + scAttacksSupplement
        case .scManagement: return scManagement + scManagementSupplement
        case .scRelated: return scRelated + scRelatedSupplement
        case .nwBasic: return nwBasic + nwBasicSupplement
        case .nwDesign: return nwDesign + nwDesignSupplement
        case .nwOperations: return nwOperations + nwOperationsSupplement
        case .nwSecurity: return nwSecurity + nwSecuritySupplement
        case .dbBasic: return dbBasic + dbBasicSupplement
        case .dbSQL: return dbSQL + dbSQLSupplement
        case .dbDesign: return dbDesign + dbDesignSupplement
        case .dbOperations: return dbOperations + dbOperationsSupplement
        default: return []
        }
    }

    /// Rotation is deterministic: saved reviews retain the same answer order across launches.
    static func q(_ id: String, _ prompt: String, _ answer: String, _ distractors: [String], _ explanation: String) -> QuizQuestion {
        let original = [answer] + distractors
        let offset = id.utf8.reduce(0) { $0 + Int($1) } % 4
        let choices = Array(original[offset...]) + Array(original[..<offset])
        return QuizQuestion(id: id, question: prompt, choices: choices,
                            correctAnswerIndex: (4 - offset) % 4, explanation: explanation,
                            sourceQuizLevel: String(id.split(separator: ".")[0]))
    }
}
