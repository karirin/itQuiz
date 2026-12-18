import Foundation

struct LearningVideoEndSuggestion: Identifiable {
    var id: String { item.id }
    let item: LearningVideoItem
    let heading: String
    let completed: Bool
}

/// Catalog metadata and local viewing records are enough to choose the next
/// lessons. This never fetches videos or changes viewing/access records.
enum LearningVideoEndSuggestions {
    private static let relatedGroups = [
        ["dns", "dhcp_nat", "subnet", "osi", "https", "firewall", "iot", "mailproto"],
        ["pubkey", "signature", "https", "auth", "cia", "isms", "soceng", "malware", "hash", "fusei"],
        ["raid", "backup", "availability", "cloud", "facility", "sla"],
        ["cpu", "cache", "binary", "logic", "memory", "iface", "datasize"],
        ["stackqueue", "binsearch", "pseudo", "sheet", "filepath"],
        ["database", "er", "cloud", "dx", "ml", "genai", "toukei"],
        ["swot", "ppm", "mix4p", "crm_scm", "bsc", "fiveforce", "techstrat", "bpr"],
        ["breakeven", "finance", "roi", "abc", "company", "qc7"],
        ["wbs", "arrow", "pmbok", "fp", "devmodel", "boxtest"],
        ["incident", "sla", "audit", "internal", "isms", "rfp"],
        ["ipr", "privacy", "labor", "fintech", "oss", "shitauke"],
        ["ux", "iface", "datasize", "sheet"]
    ]

    private static let libraryGroups = relatedGroups + [
        ["fe_tcpip", "fe_cidr", "fe_routing", "fe_ipv6", "fe_transfer", "fe_errdetect", "fe_waf", "fe_lan"],
        ["fe_pki", "fe_hybrid", "fe_authn", "fe_secure", "fe_waf", "fe_attack", "fe_secb", "fe_risk", "fe_bcp"],
        ["fe_pipeline", "fe_cache", "fe_paging", "fe_task", "fe_interrupt", "fe_mtbf", "fe_lock", "fe_sysconf"],
        ["fe_complement", "fe_bitmask", "fe_radix", "fe_float", "fe_huffman", "fe_logicgate", "fe_charcode"],
        ["fe_pseudo", "fe_array", "fe_traceb", "fe_order", "fe_sort", "fe_recursion", "fe_list", "fe_tree", "fe_hash", "fe_graph"],
        ["fe_sql", "fe_normal", "fe_er", "fe_acid", "fe_lock", "fe_btree"],
        ["fe_coverage", "fe_testtech", "fe_devmodel", "fe_uml", "fe_oop", "fe_pattern"],
        ["fe_fiveforce", "fe_ppm", "fe_decision", "fe_breakeven", "fe_ml", "fe_bcp"]
    ]

    fileprivate static func groups(in catalog: LearningVideoCatalog, library: Bool) -> [[String]] {
        guard catalog.exam == LearningVideoExam.appliedInfo.title || catalog.exam == LearningVideoExam.strategy.title else {
            return library ? libraryGroups : relatedGroups
        }
        return Dictionary(grouping: catalog.topics, by: \.category).values.map { $0.map(\.id) }
    }

    static func choices(after current: LearningVideoItem, in catalog: LearningVideoCatalog,
                        records: [String: LearningVideoProgress]) -> [LearningVideoEndSuggestion] {
        guard let currentIndex = catalog.topics.firstIndex(where: { $0.id == current.topicID }) else { return [] }
        let ranked = rankedCandidates(after: current, in: catalog, records: records, currentIndex: currentIndex)
        var items = Array(ranked.prefix(2))
        if current.isShort {
            let shorts = catalog.shorts
            guard let index = shorts.firstIndex(where: { $0.id == current.id }) else { return [] }
            let remaining = shorts.filter { $0.id != current.id }
            let next = shorts.dropFirst(index + 1).first ?? ranked.first ?? remaining.first
            items = next.map { [$0] } ?? []
            if let recommendation = ranked.first(where: { $0.id != next?.id })
                ?? remaining.first(where: { $0.id != next?.id }) {
                items.append(recommendation)
            }
        }
        return items.enumerated().map { position, item in
            LearningVideoEndSuggestion(item: item, heading: position == 0 ? "次の動画" : "おすすめ",
                                       completed: records[item.id]?.completed == true)
        }
    }

    private static func rankedCandidates(after current: LearningVideoItem, in catalog: LearningVideoCatalog,
                                         records: [String: LearningVideoProgress], currentIndex: Int) -> [LearningVideoItem] {
        let topic = catalog.topics[currentIndex]
        var related: [String] = []
        for group in groups(in: catalog, library: false) where group.contains(current.topicID) {
            let position = group.firstIndex(of: current.topicID)!
            related += group.dropFirst(position + 1) + group.prefix(position)
        }
        let candidates = catalog.topics.enumerated().compactMap { index, topic -> (offset: Int, element: LearningVideoItem, category: String)? in
            guard topic.id != current.topicID else { return nil }
            let items = topic.items(shorts: current.isShort)
            guard let item = items.first(where: { records[$0.id]?.completed != true }) ?? items.first else { return nil }
            return (index, item, topic.category)
        }
        let ranked = candidates.sorted { lhs, rhs in
            let left = lhs.element, right = rhs.element
            let leftCompleted = records[left.id]?.completed == true
            let rightCompleted = records[right.id]?.completed == true
            if leftCompleted != rightCompleted { return !leftCompleted }
            let leftRelated = related.firstIndex(of: left.topicID) ?? Int.max
            let rightRelated = related.firstIndex(of: right.topicID) ?? Int.max
            if leftRelated != rightRelated { return leftRelated < rightRelated }
            if (lhs.category == topic.category) != (rhs.category == topic.category) {
                return lhs.category == topic.category
            }
            // Keep future manifest additions usable without editing this list.
            let leftDistance = (lhs.offset - currentIndex + catalog.topics.count) % catalog.topics.count
            let rightDistance = (rhs.offset - currentIndex + catalog.topics.count) % catalog.topics.count
            return leftDistance < rightDistance
        }
        return ranked.map(\.element)
    }
}

/// Only clips from the active catalog and the current account participate.
/// Collapse shorts and the main lesson into one signal per topic.
struct LearningVideoRecommendations {
    let source: LearningVideoTopic
    let topics: [LearningVideoTopic]

    static func make(in catalog: LearningVideoCatalog,
                     records: [String: LearningVideoProgress]) -> Self? {
        guard !records.isEmpty else { return nil }
        var recent: [(index: Int, date: Date)] = []
        var unseen = Set<Int>()
        for (index, topic) in catalog.topics.enumerated() {
            let dates = ([topic.main] + topic.shorts).compactMap { clip -> Date? in
                guard let record = records[clip.file],
                      record.watchedFraction(duration: clip.seconds) > 0 else { return nil }
                return record.updatedAt ?? .distantPast
            }
            if let date = dates.max() {
                recent.append((index, date))
            } else {
                unseen.insert(index)
            }
        }
        guard !unseen.isEmpty else { return nil }
        recent.sort { $0.date == $1.date ? $0.index < $1.index : $0.date > $1.date }

        // Keep the explanation accurate. The most recent topic that still has
        // unseen matches sets the pool. Other recent topics refine its order.
        let groups = LearningVideoEndSuggestions.groups(in: catalog, library: true)
        func neighbors(_ index: Int) -> [String] {
            let id = catalog.topics[index].id
            return groups.flatMap { group -> [String] in
                guard let i = group.firstIndex(of: id) else { return [] }
                return Array(group.dropFirst(i + 1)) + group.prefix(i)
            }
        }
        let interests = recent.prefix(6).map { Set(neighbors($0.index)) }
        for seed in recent {
            let source = catalog.topics[seed.index]
            let related = neighbors(seed.index)
            var pool = unseen.filter { related.contains(catalog.topics[$0].id) }
            if pool.isEmpty {
                pool = unseen.filter { catalog.topics[$0].category == source.category }
            }
            guard !pool.isEmpty else { continue }
            let count = catalog.topics.count
            var ranked: [(topic: LearningVideoTopic, score: Int, order: Int)] = []
            for index in pool {
                let topic = catalog.topics[index]
                let score = interests.filter { $0.contains(topic.id) }.count
                let distance = (index - seed.index + count) % count
                let order = related.firstIndex(of: topic.id) ?? distance
                ranked.append((topic, score, order))
            }
            ranked.sort { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.order < rhs.order
            }
            return Self(source: source, topics: ranked.prefix(6).map(\.topic))
        }
        return nil
    }
}
