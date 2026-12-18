/// One self-contained question per selected video topic, keyed by the last two
/// components of its practice ID. Keep video draws and fixed sessions independent.
enum VideoStudyQuestions {
    private static let variants: [QuizLevel: [String: String]] = [
        .itBasic: [
            "auth": "1.1", "binary": "1.1", "cache": "1.1", "cia": "1.1",
            "cloud": "1.1", "cpu": "1.1", "malware": "1.1", "ml": "1.1",
            "backup": "4.2", "stackqueue": "1.1", "pseudo": "1.1", "sheet": "1.1"
        ],
        .itTechnology: [
            "dns": "5.2", "raid": "3.2", "dhcp_nat": "1.1", "subnet": "1.1",
            "database": "1.1", "firewall": "1.1", "logic": "1.1", "isms": "1.1",
            "osi": "1.1", "iot": "1.1", "soceng": "2.2", "binsearch": "1.1",
            "https": "2.2", "er": "3.2"
        ],
        .itStrategy: [
            "abc": "1.1", "bsc": "1.1", "breakeven": "1.1", "crm_scm": "1.1",
            "finance": "1.1", "fintech": "1.1", "ipr": "1.1", "mix4p": "1.1",
            "ppm": "1.1", "rfp": "1.1", "roi": "1.1", "swot": "4.2", "dx": "2.2"
        ],
        .itManagement: [
            "arrow": "1.1", "audit": "1.1", "boxtest": "2.2", "devmodel": "1.1",
            "facility": "1.1", "fp": "1.1", "incident": "1.1", "internal": "1.1",
            "pmbok": "1.1", "sla": "1.1", "wbs": "1.1"
        ],
        .infoBasic: [
            "fe_complement": "1.1", "fe_bitmask": "1.1", "fe_float": "1.1", "fe_stats": "1.1",
            "fe_huffman": "1.1", "fe_rpn": "1.1", "fe_radix": "1.1", "fe_array": "2.2",
            "fe_recursion": "1.1", "fe_paging": "1.1", "fe_task": "1.1", "fe_interrupt": "1.1",
            "fe_pipeline": "1.1", "fe_list": "1.1", "fe_sort": "3.2", "fe_traceb": "4.2",
            "fe_hash": "1.1"
        ],
        .infoTechnology: [
            "fe_acid": "1.1", "fe_er": "1.1", "fe_lock": "1.1", "fe_normal": "1.1",
            "fe_sql": "6.2", "fe_cidr": "1.1", "fe_tcpip": "1.1", "fe_transfer": "1.1",
            "fe_routing": "1.1", "fe_authn": "4.2", "fe_secb": "2.2", "fe_hybrid": "3.2",
            "fe_oop": "1.1", "fe_waf": "1.1", "fe_uml": "1.1", "fe_mtbf": "1.1",
            "fe_coverage": "1.1", "fe_testtech": "4.2", "fe_pki": "4.2", "fe_cache": "1.1",
            "fe_graph": "1.1", "fe_errdetect": "1.1"
        ],
        .infoStrategy: [
            "fe_breakeven": "1.1", "fe_decision": "1.1", "fe_ppm": "2.2", "fe_eoq": "1.1",
            "fe_law": "4.2"
        ],
        .infoManagement: [
            "fe_critical": "1.1", "fe_audit": "1.1", "fe_estimate": "1.1",
            "fe_evm": "3.2", "fe_itsm": "2.2", "fe_devmodel": "1.1"
        ]
    ]

    // Reserve multi-step calculations, tracing and scheduling for study.
    private static let studyOnly: Set<String> = [
        "sheet", "subnet", "logic", "breakeven", "roi", "arrow",
        "fe_complement", "fe_rpn", "fe_radix", "fe_recursion", "fe_pipeline", "fe_traceb",
        "fe_cidr", "fe_transfer", "fe_mtbf", "fe_cache", "fe_graph", "fe_breakeven",
        "fe_eoq", "fe_critical", "fe_evm"
    ]

    static func study(_ base: [QuizQuestion], level: QuizLevel) -> [QuizQuestion] {
        shuffled(base, levels: [level], dungeon: false)
    }

    static func dungeon(_ base: [QuizQuestion], exam: LearningVideoExam) -> [QuizQuestion] {
        let levels: [QuizLevel]
        switch exam {
        case .itPassport: levels = [.itBasic, .itTechnology, .itStrategy, .itManagement]
        case .basicInfo: levels = [.infoBasic, .infoTechnology, .infoStrategy, .infoManagement]
        case .appliedInfo, .strategy: return base.shuffled()
        }
        return shuffled(base, levels: levels, dungeon: true)
    }

    private static func shuffled(_ base: [QuizQuestion], levels: [QuizLevel], dungeon: Bool) -> [QuizQuestion] {
        var questions = base
        var prompts = Set(base.map(\.question))
        var ids = Set(base.compactMap(\.id))
        for level in levels {
            for (topic, variant) in variants[level] ?? [:] {
                guard !dungeon || !studyOnly.contains(topic),
                      var question = LearningVideoPracticeQuestions.supplement(topic: topic, variant: variant),
                      let id = question.id, question.isFourChoices, question.hasValidAnswer,
                      !dungeon || question.recommendedTimeLimit == 30,
                      !ids.contains(id), prompts.insert(question.question).inserted else { continue }
                ids.insert(id)
                question.sourceQuizLevel = level.description
                questions.append(question)
            }
        }
        return questions.shuffled()
    }
}
