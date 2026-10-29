import Foundation
import Combine

/// ブックマークした用語のID。UID別に端末へ保存し、引き継ぎバックアップの対象にする。
final class GlossaryBookmarkStore: ObservableObject {
    static let shared = GlossaryBookmarkStore()

    @Published private(set) var ids: [String] = []
    private let defaults: UserDefaults
    private static let key = "glossaryBookmarksV1"
    private var storageKey = GlossaryBookmarkStore.key

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = defaults.stringArray(forKey: Self.key) ?? []
    }

    var hasUnassignedLegacyBookmarks: Bool {
        defaults.string(forKey: "glossaryBookmarksV1.legacyOwner") == nil
            && !(defaults.stringArray(forKey: Self.key) ?? []).isEmpty
    }

    /// Old saves have no owner. Keep them on the device until the user confirms ownership.
    func configure(userID: String?) {
        let owner = defaults.string(forKey: "glossaryBookmarksV1.legacyOwner")
        let accountKey = userID.map { "\(Self.key).\($0)" } ?? "\(Self.key).signedOut"
        let nextKey: String
        if owner == nil && hasUnassignedLegacyBookmarks && defaults.object(forKey: accountKey) == nil { nextKey = Self.key }
        else { nextKey = accountKey }
        guard storageKey != nextKey else { return }
        storageKey = nextKey
        ids = defaults.stringArray(forKey: nextKey) ?? []
    }

    func assignLegacyBookmarks(userID: String) {
        guard hasUnassignedLegacyBookmarks else { return }
        let key = "\(Self.key).\(userID)"
        let existing = defaults.stringArray(forKey: key) ?? []
        let legacy = defaults.stringArray(forKey: Self.key) ?? []
        var seen = Set<String>()
        defaults.set((existing + legacy).filter { seen.insert($0).inserted }, forKey: key)
        defaults.set(userID, forKey: "glossaryBookmarksV1.legacyOwner")
        configure(userID: userID)
    }

    /// 新しくブックマークした順。用語集から消えた用語は除く。
    var terms: [GlossaryTerm] { ids.reversed().compactMap(Glossary.term) }

    func isBookmarked(_ term: GlossaryTerm) -> Bool { ids.contains(term.id) }

    @discardableResult
    func toggle(_ term: GlossaryTerm, subscribed: Bool) -> Bool {
        guard LearningLibraryAccessPolicy.canToggleBookmark(
            count: terms.count, isBookmarked: isBookmarked(term), subscribed: subscribed
        ) else { return false }
        if let index = ids.firstIndex(of: term.id) {
            ids.remove(at: index)
        } else {
            ids.append(term.id)
        }
        defaults.set(ids, forKey: storageKey)
        return true
    }
}
