import Foundation

// The standalone access tests do not need the production question bank.
enum ITPassportQuestionBank {
    static let all: [QuizQuestion] = []
}

@main
struct LearningLibraryAccessTests {
    static func main() {
        typealias Policy = LearningLibraryAccessPolicy
        assert(Policy.freeBookmarkLimit == 10)
        assert(Policy.canToggleBookmark(count: 9, isBookmarked: false, subscribed: false))
        assert(!Policy.canToggleBookmark(count: 10, isBookmarked: false, subscribed: false))
        assert(!Policy.canToggleBookmark(count: 30, isBookmarked: false, subscribed: false))
        assert(Policy.canToggleBookmark(count: 30, isBookmarked: true, subscribed: false))
        assert(Policy.canToggleBookmark(count: 30, isBookmarked: false, subscribed: true))

        let freeTerms = Glossary.all.filter { Policy.freeGlossaryTermIDs.contains($0.id) }
        assert(freeTerms.count == 50 && freeTerms.count == Policy.freeGlossaryTermIDs.count)
        assert(Set(freeTerms.map(\.category)) == Set(GlossaryCategory.allCases))
        for term in Glossary.all {
            assert(Policy.canReadTerm(term.id, subscribed: true))
            assert(Policy.canReadTerm(term.id, subscribed: false) == Policy.freeGlossaryTermIDs.contains(term.id))
        }
        assert(!Policy.canReadTerm("future.term", subscribed: false))

        // 未解放の用語は直接プレミアムへ。購入状況が不明なら確認を待つ。
        assert(Policy.termLookupDestination("t.dns", subscribed: false, subscriptionResolved: true) == .premium)
        assert(Policy.termLookupDestination("t.dns", subscribed: false, subscriptionResolved: false) == .checkingSubscription)
        assert(Policy.termLookupDestination("t.dns", subscribed: true, subscriptionResolved: true) == .meaning)
        assert(Policy.termLookupDestination("t.malware", subscribed: false, subscriptionResolved: true) == .meaning)
        assert(Policy.termLookupDestination("t.malware", subscribed: false, subscriptionResolved: false) == .meaning)
        assert(Policy.termLookupDestination("future.term", subscribed: false, subscriptionResolved: true) == .premium)

        let locked = Glossary.term("t.decimal")!
        assert(!Glossary.search(locked.summary, subscribed: false).contains(locked))
        assert(Glossary.search(locked.summary, subscribed: true).contains(locked))
        assert(Glossary.search(locked.term, subscribed: false).contains(locked))
        assert(Glossary.search(locked.reading, subscribed: false).contains(locked))
        assert(Glossary.search(freeTerms[0].summary, subscribed: false).contains(freeTerms[0]))

        let suiteName = "LearningLibraryAccessTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = GlossaryBookmarkStore(defaults: defaults)
        let terms = Array(Glossary.all.prefix(12))
        for term in terms.prefix(10) {
            assert(store.toggle(term, subscribed: false))
        }
        assert(store.terms.count == 10)
        assert(!store.toggle(terms[10], subscribed: false))
        assert(store.terms.count == 10 && !store.isBookmarked(terms[10]))
        assert(store.toggle(terms[0], subscribed: false)) // Removing at the limit stays free.
        assert(store.toggle(terms[10], subscribed: false)) // Freed slots can be reused.
        assert(store.toggle(terms[0], subscribed: true)) // Premium can exceed ten.
        assert(store.toggle(terms[11], subscribed: true))
        assert(store.terms.count == 12)

        let restored = GlossaryBookmarkStore(defaults: defaults)
        assert(restored.terms.count == 12) // Expiration / reload does not discard saved terms.
        assert(!restored.toggle(Glossary.all[12], subscribed: false))
        assert(restored.toggle(terms[0], subscribed: false))
        assert(restored.terms.count == 11)
        assert(!restored.toggle(terms[0], subscribed: false))
        assert(restored.toggle(terms[1], subscribed: false))
        assert(restored.toggle(terms[2], subscribed: false))
        assert(restored.toggle(terms[0], subscribed: false))
        assert(restored.terms.count == 10)
        restored.configure(userID: "alice")
        assert(restored.terms.count == 10 && restored.hasUnassignedLegacyBookmarks)
        assert(defaults.object(forKey: "glossaryBookmarksV1.alice") == nil) // Legacy has no provable owner.
        defaults.set([terms[11].id], forKey: "glossaryBookmarksV1.restored")
        restored.configure(userID: "restored")
        assert(restored.ids == [terms[11].id]) // Restored account data takes precedence over unassigned device data.
        restored.configure(userID: "alice")
        restored.assignLegacyBookmarks(userID: "alice")
        assert(restored.terms.count == 10 && !restored.hasUnassignedLegacyBookmarks)
        restored.configure(userID: "bob")
        assert(restored.terms.isEmpty) // No cross-account copying.
        restored.assignLegacyBookmarks(userID: "bob")
        assert(restored.terms.isEmpty) // A second account cannot claim the same legacy copy.
        restored.configure(userID: "alice")
        assert(restored.terms.count == 10)
        print("LearningLibraryAccessTests passed (limits, persistence, restricted search, legacy ownership and account isolation)")
    }
}
