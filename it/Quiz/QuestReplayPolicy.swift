import Foundation

/// Only public learning destinations are eligible. New screens default to private.
extension QuestScreen {
    var replayName: String? {
        switch self {
        case .learning: return "学習モード"
        case .practice: return "問題演習"
        case .review: return "間違えた問題の復習"
        case .results: return "学習結果"
        case .weakness: return "苦手克服"
        case .topics: return "テーマ別学習"
        case .topicPractice: return "テーマ別演習"
        case .bookmarks: return "ブックマークした問題"
        case .videoTopic: return "動画の詳細"
        case .videoPractice: return "動画の確認問題"
        case .dungeon: return "ダンジョン"
        case .dungeonBattle: return "ダンジョンのバトル"
        case .dungeonResult: return "ダンジョンの結果"
        default: return nil
        }
    }
}

struct QuestReplayPolicy {
    var foreground = false
    var screen: QuestScreen?
    var presentingAds: Set<ObjectIdentifier> = []
    var privateInputs: Set<UUID> = []
    var account: String?
    var consentAccount: String?

    var authorized: Bool {
        guard let account, !account.isEmpty else { return false }
        return account == consentAccount
    }

    var destination: String? {
        guard authorized, foreground, presentingAds.isEmpty, privateInputs.isEmpty else { return nil }
        return screen?.replayName
    }
}
