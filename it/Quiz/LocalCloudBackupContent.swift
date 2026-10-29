import Foundation

/// Decode using the same models as the feature, before uploading or restoring.
enum LocalCloudBackupContent {
    static func summary(_ envelope: LocalBackupEnvelope) -> String {
        let decoder = JSONDecoder()
        let fields = envelope.payload.fields
        switch envelope.section {
        case .chapter1:
            if let data = fields["progress"], let value = try? decoder.decode(AdventureProgress.self, from: data) {
                return "\(value.currentNode.name)・HP \(value.hp)" + (value.battle == nil ? "" : "・戦闘途中")
            }
        case .chapter2:
            if let data = fields["progress"], let value = try? decoder.decode(ChapterTwoProgress.self, from: data) {
                return value.isComplete ? "クリア済み" : "進行 \(value.stageIndex + 1)・HP \(value.hp)"
            }
        case .chapter3, .chapter4, .chapter5:
            if let data = fields["progress"], let value = try? decoder.decode(ChapterProgress.self, from: data) {
                return value.isComplete ? "クリア済み" : "進行 \(value.stageIndex + 1)・HP \(value.hp)"
            }
        case .glossary:
            if let data = fields["terms"], let ids = try? decoder.decode([String].self, from: data) { return "\(ids.count)語" }
        case .reviews:
            let count = fields["incorrect"].flatMap { try? JSONSerialization.jsonObject(with: $0) as? [Any] }?.count ?? 0
            let schedules = fields["schedule"].flatMap { try? decoder.decode([LocalScheduledReview].self, from: $0) } ?? []
            return "端末内の誤答 \(count)件・復習予定 \(schedules.count)件"
        }
        return "保存内容を読み込めませんでした"
    }

    static func validate(_ payload: LocalBackupPayload, section: LocalBackupSection) throws {
        let decoder = JSONDecoder()
        for (field, data) in payload.fields {
            switch section {
            case .chapter1:
                guard try decoder.decode(AdventureProgress.self, from: data).isValid else { throw LocalBackupError.invalid }
            case .chapter2:
                guard try decoder.decode(ChapterTwoProgress.self, from: data).isValid else { throw LocalBackupError.invalid }
            case .chapter3, .chapter4, .chapter5:
                let progress = try decoder.decode(ChapterProgress.self, from: data)
                let expected = [.chapter3, .chapter4, .chapter5].firstIndex(of: section)! + 3
                guard progress.chapterID == expected, progress.isValid else { throw LocalBackupError.invalid }
            case .glossary:
                let ids = try decoder.decode([String].self, from: data)
                guard Set(ids).count == ids.count else { throw LocalBackupError.invalid }
            case .reviews:
                switch field {
                case "incorrect": try LocalIncorrectAnswerStore.validateBackup(data)
                case "schedule":
                    let records = try decoder.decode([LocalScheduledReview].self, from: data)
                    guard Set(records.map(\.id)).count == records.count,
                          records.allSatisfy({ $0.question.hasValidAnswer && (0...3).contains($0.progress.stage)
                              && ($0.progress.nextReviewAt != nil || $0.progress.masteredAt != nil) }) else {
                        throw LocalBackupError.invalid
                    }
                case "days": _ = try decoder.decode([String].self, from: data)
                case "daily", "quick":
                    let state = try decoder.decode(DailyReviewState.self, from: data)
                    guard Set(state.answeredKeys).isSubset(of: Set(state.questionKeys)) else { throw LocalBackupError.invalid }
                case "allowance":
                    struct Usage: Decodable { let day: String; let answeredKeys: Set<String>; let consumedCount: Int? }
                    let usage = try decoder.decode(Usage.self, from: data)
                    guard !usage.day.isEmpty, (usage.consumedCount ?? 0) >= 0 else { throw LocalBackupError.invalid }
                case "activity":
                    struct Day: Decodable { let day: String; let activities: [ReviewDailyActivity] }
                    _ = try decoder.decode(Day.self, from: data)
                case "initialPlan": _ = try decoder.decode(InitialLearningPlan.self, from: data)
                default: throw LocalBackupError.invalid
                }
            }
        }
    }
}
