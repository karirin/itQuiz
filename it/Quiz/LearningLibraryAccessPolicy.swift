import Foundation

/// ブックマークの無料枠と、用語集の無料公開範囲。
enum LearningLibraryAccessPolicy {
    enum TermLookupDestination: Equatable {
        case meaning
        case premium
        case checkingSubscription
    }

    static let freeBookmarkLimit = 10

    /// 全カテゴリから代表的な50語を公開。並び替えや用語の追加で無料対象が変わらないようIDで固定する。
    static let freeGlossaryTermIDs: Set<String> = [
        "s.philosophy", "s.csr", "s.pdca",
        "s.copyright", "s.industrialproperty",
        "s.swot", "s.ppm",
        "s.mot", "s.innovatorsdilemma",
        "s.erp", "s.pos",
        "s.dx", "s.ea",
        "s.rfi", "s.rfp",
        "m.waterfall", "m.agile",
        "m.unittest", "m.integrationtest",
        "m.project", "m.pmbok",
        "m.itil", "m.sla",
        "m.systemaudit", "m.internalcontrol",
        "t.binary", "t.hex", "t.bit", "t.byte", "t.ai",
        "t.algorithm", "t.flowchart",
        "t.cpu", "t.clock",
        "t.clientserver", "t.thinclient",
        "t.os", "t.oss",
        "t.sensor", "t.actuator",
        "t.gui", "t.usability",
        "t.jpeg", "t.mpeg",
        "t.dbms", "t.rdb",
        "t.lan", "t.wan",
        "t.cia", "t.malware"
    ]

    static func canToggleBookmark(count: Int, isBookmarked: Bool, subscribed: Bool) -> Bool {
        isBookmarked || subscribed || count < freeBookmarkLimit
    }

    static func canReadTerm(_ id: String, subscribed: Bool) -> Bool {
        subscribed || freeGlossaryTermIDs.contains(id)
    }

    static func termLookupDestination(_ id: String, subscribed: Bool,
                                      subscriptionResolved: Bool) -> TermLookupDestination {
        if canReadTerm(id, subscribed: subscribed) { return .meaning }
        return subscriptionResolved ? .premium : .checkingSubscription
    }
}
