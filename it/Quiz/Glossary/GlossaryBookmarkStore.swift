import Foundation

/// ブックマークした用語のID。端末にだけ保存する。
final class GlossaryBookmarkStore: ObservableObject {
    static let shared = GlossaryBookmarkStore()

    @Published private(set) var ids: [String] = []
    private let defaults: UserDefaults
    private static let key = "glossaryBookmarksV1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        ids = defaults.stringArray(forKey: Self.key) ?? []
    }

    /// 新しくブックマークした順。用語集から消えた用語は除く。
    var terms: [GlossaryTerm] { ids.reversed().compactMap(Glossary.term) }

    func isBookmarked(_ term: GlossaryTerm) -> Bool { ids.contains(term.id) }

    func toggle(_ term: GlossaryTerm) {
        if let index = ids.firstIndex(of: term.id) {
            ids.remove(at: index)
        } else {
            ids.append(term.id)
        }
        defaults.set(ids, forKey: Self.key)
    }
}
