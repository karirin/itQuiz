//
//  MissionManager.swift
//  it
//
//  Created by hashimo ryoya on 2025/12/16.
//

import Foundation
import Firebase

private var missionResetCalendar: Calendar {
    var calendar = Calendar.current
    calendar.firstWeekday = 2 // Monday
    return calendar
}

class MissionManager: ObservableObject {
    @Published var missions: [Mission] = []
    @Published var isLoading = false
    @Published var selectedCategory: MissionCategory = .daily

    static let shared = MissionManager()
    private let authManager = AuthManager.shared
    private var loadedUserId: String?
    private var fetchingUserId: String?
    private var pendingFetchCompletions: [(Bool) -> Void] = []
    private var missionSaveRevision = 0
    private var countedEvents: [MissionCategory: Set<String>] = [:]

    // リセット日時の管理
    @Published var lastDailyReset: Date?
    @Published var lastWeeklyReset: Date?

    private init() {
        missions = MissionCatalog.definitions
    }

    // MARK: - Filtered Missions

    var dailyMissions: [Mission] {
        missions.filter { $0.category == .daily }
    }

    var weeklyMissions: [Mission] {
        missions.filter { $0.category == .weekly }
    }

    var normalMissions: [Mission] {
        missions.filter { $0.category == .normal }
    }

    func missionsForCategory(_ category: MissionCategory) -> [Mission] {
        missions.filter { $0.category == category }
    }

    var currentCategoryMissions: [Mission] {
        missionsForCategory(selectedCategory)
    }

    // MARK: - Completion Bonus

    func bonusProgress(for category: MissionCategory) -> (cleared: Int, total: Int) {
        MissionCatalog.bonusProgress(in: missions, for: category)
    }

    func completedCount(for category: MissionCategory) -> Int {
        missionsForCategory(category).filter { $0.isCompleted && !$0.isClaimed }.count
    }

    var totalClaimableCount: Int {
        missions.filter { $0.isCompleted && !$0.isClaimed }.count
    }

    // MARK: - Reset Timer

    var nextDailyReset: Date {
        let now = Date()
        return missionResetCalendar.dateInterval(of: .day, for: now)?.end ?? now
    }

    var nextWeeklyReset: Date {
        let now = Date()
        return missionResetCalendar.dateInterval(of: .weekOfYear, for: now)?.end ?? now
    }

    func timeUntilReset(for category: MissionCategory) -> TimeInterval {
        switch category {
        case .daily:
            return max(nextDailyReset.timeIntervalSince(Date()), 0)
        case .weekly:
            return max(nextWeeklyReset.timeIntervalSince(Date()), 0)
        case .normal:
            return 0
        }
    }

    func itemRewards(for mission: Mission) -> [InventoryReward] {
        guard let rewardItemType = mission.rewardItemType, mission.rewardItemAmount > 0 else {
            return []
        }
        return [InventoryReward(type: rewardItemType, amount: mission.rewardItemAmount)]
    }

    func rewardSummary(coinAmount: Int, itemRewards: [InventoryReward]) -> String {
        var components: [String] = []
        if coinAmount > 0 {
            components.append("\(coinAmount)コイン")
        }
        components.append(contentsOf: itemRewards.map { "\($0.type.displayName)x\($0.amount)" })
        return components.joined(separator: " / ")
    }

    // MARK: - Firebase Operations

    func fetchMissions(completion: @escaping (Bool) -> Void) {
        guard let userId = authManager.currentUserId else {
            completion(false)
            return
        }

        if fetchingUserId == userId {
            pendingFetchCompletions.append(completion)
            return
        }

        let previousCompletions = pendingFetchCompletions
        pendingFetchCompletions = [completion]
        fetchingUserId = userId
        isLoading = true
        previousCompletions.forEach { $0(false) }

        let revision = missionSaveRevision
        let ref = Database.database().reference().child("missions").child(userId)
        ref.observeSingleEvent(of: .value, with: { [weak self] snapshot in
            guard let self, self.fetchingUserId == userId else { return }
            guard self.authManager.currentUserId == userId else {
                self.finishFetch(for: userId, success: false)
                return
            }

            if self.loadedUserId == userId, self.missionSaveRevision != revision {
                self.finishFetch(for: userId, success: true)
                return
            }

            let data = snapshot.value as? [String: Any]
            let legacyList = snapshot.value as? [[String: Any]]
            guard !snapshot.exists() || legacyList != nil || data?["list"] is [[String: Any]] else {
                self.finishFetch(for: userId, success: false)
                return
            }

            let formatter = ISO8601DateFormatter()
            let resetDates = data?["resetDates"] as? [String: String]
            self.lastDailyReset = resetDates?["lastDailyReset"].flatMap(formatter.date(from:))
            self.lastWeeklyReset = resetDates?["lastWeeklyReset"].flatMap(formatter.date(from:))
            let savedEvents = data?["countedEvents"] as? [String: [String]] ?? [:]
            self.countedEvents = Dictionary(uniqueKeysWithValues: MissionCategory.allCases.map {
                ($0, Set(savedEvents[$0.rawValue] ?? []))
            })

            let rows = data?["list"] as? [[String: Any]] ?? legacyList ?? []
            let savedMissions = rows.compactMap { Self.decodeMission($0, legacy: legacyList != nil) }
            self.missions = savedMissions
            self.loadedUserId = userId
            let reset = self.checkAndResetMissions(at: Date(), mergingCatalog: true)
            if legacyList != nil || reset || self.missions.count != savedMissions.count {
                self.saveMissions { _ in }
            }
            self.finishFetch(for: userId, success: true)
            if !snapshot.exists(), self.authManager.currentUserId == userId {
                self.authManager.fetchUserExperienceAndLevel()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard self?.authManager.currentUserId == userId else { return }
                    self?.refreshAllMissions()
                }
            }
        }, withCancel: { [weak self] _ in
            self?.finishFetch(for: userId, success: false)
        })
    }

    private func finishFetch(for userId: String, success: Bool) {
        guard fetchingUserId == userId else { return }
        fetchingUserId = nil
        isLoading = false
        let completions = pendingFetchCompletions
        pendingFetchCompletions.removeAll()
        completions.forEach { $0(success) }
    }

    private static func decodeMission(_ data: [String: Any], legacy: Bool) -> Mission? {
        guard let id = data["id"] as? String,
              let typeString = data["type"] as? String,
              let type = MissionType(rawValue: typeString),
              let title = data["title"] as? String,
              let description = data["description"] as? String,
              let targetCount = data["targetCount"] as? Int, targetCount > 0,
              let currentCount = data["currentCount"] as? Int,
              let rewardCoin = data["rewardCoin"] as? Int,
              let rewardIcon = data["rewardIcon"] as? String,
              let isCompleted = data["isCompleted"] as? Bool,
              let isClaimed = data["isClaimed"] as? Bool else { return nil }

        let category = legacy ? .normal : MissionCategory(rawValue: data["category"] as? String ?? "") ?? .normal
        let rewardItemType = (data["rewardItemType"] as? String).flatMap(InventoryItemType.init(rawValue:))
        return Mission(id: id, type: type, category: category,
                       title: title, description: description,
                       targetCount: targetCount, currentCount: currentCount,
                       rewardCoin: rewardCoin, rewardIcon: rewardIcon,
                       rewardItemType: rewardItemType, rewardItemAmount: data["rewardItemAmount"] as? Int ?? 0,
                       isCompleted: isCompleted, isClaimed: isClaimed)
    }

    // MARK: - Reset Logic

    private func checkAndResetMissions(at now: Date, mergingCatalog: Bool = false) -> Bool {
        let calendar = missionResetCalendar
        let weekStart = MissionCatalog.periodStart(for: .weekly, containing: now, calendar: calendar)
        let changedWeek = lastWeeklyReset.map { $0 < weekStart } ?? false
        let changedDay = lastDailyReset.map { !calendar.isDate($0, inSameDayAs: now) } ?? false

        if changedDay {
            let dailyBonus = bonusProgress(for: .daily)
            if dailyBonus.total > 0 && dailyBonus.cleared == dailyBonus.total {
                if let lastDailyReset, lastDailyReset >= weekStart, !changedWeek {
                    _ = incrementLoadedMissions(type: .dailyComplete, category: .weekly, increment: 1)
                }
                GuildManager.shared.recordDailyMissionCompleted()
            }
            missions.removeAll { $0.category == .daily }
            countedEvents.removeValue(forKey: .daily)
        }
        if changedWeek {
            missions.removeAll { $0.category == .weekly }
            countedEvents.removeValue(forKey: .weekly)
        }

        let datesChanged = changedDay || changedWeek || lastDailyReset == nil || lastWeeklyReset == nil
        if datesChanged || mergingCatalog {
            missions = MissionCatalog.missions(for: now, calendar: calendar, merging: missions)
        }
        if changedDay || lastDailyReset == nil { lastDailyReset = now }
        if changedWeek || lastWeeklyReset == nil { lastWeeklyReset = now }
        return datesChanged
    }

    // MARK: - Save

    private func saveMissions(completion: @escaping (Bool) -> Void) {
        guard let userId = authManager.currentUserId, loadedUserId == userId else {
            completion(false)
            return
        }

        let missionsRef = Database.database().reference().child("missions").child(userId)
        let formatter = ISO8601DateFormatter()

        let missionsData = missions.map { mission -> [String: Any] in
            return [
                "id": mission.id,
                "type": mission.type.rawValue,
                "category": mission.category.rawValue,
                "title": mission.title,
                "description": mission.description,
                "targetCount": mission.targetCount,
                "currentCount": mission.currentCount,
                "rewardCoin": mission.rewardCoin,
                "rewardIcon": mission.rewardIcon,
                "rewardItemType": mission.rewardItemType?.rawValue ?? "",
                "rewardItemAmount": mission.rewardItemAmount,
                "isCompleted": mission.isCompleted,
                "isClaimed": mission.isClaimed
            ]
        }

        let saveData: [String: Any] = [
            "list": missionsData,
            "countedEvents": Dictionary(uniqueKeysWithValues: countedEvents.map { ($0.key.rawValue, $0.value.sorted()) }),
            "resetDates": [
                "lastDailyReset": formatter.string(from: lastDailyReset ?? Date()),
                "lastWeeklyReset": formatter.string(from: lastWeeklyReset ?? Date())
            ]
        ]

        missionSaveRevision += 1
        missionsRef.setValue(saveData) { error, _ in
            completion(error == nil)
        }
    }

    // MARK: - Progress Updates

    func recordEvent(_ id: String, types: [MissionType], userId: String, occurredAt: Date = Date()) {
        guard authManager.currentUserId == userId else { return }
        ensureMissionsLoaded { [weak self] success in
            guard let self, success, self.authManager.currentUserId == userId else { return }
            var updated = self.missions
            guard MissionCatalog.recordEvent(id, types: types, occurredAt: occurredAt, now: Date(),
                                             calendar: missionResetCalendar, missions: &updated,
                                             countedEvents: &self.countedEvents) else { return }
            self.missions = updated
            self.saveMissions { _ in }
        }
    }

    func updateMissionProgress(type: MissionType, increment: Int = 1, completion: @escaping (Bool) -> Void) {
        ensureMissionsLoaded { [weak self] success in
            guard let self = self, success else {
                completion(false)
                return
            }
            self.updateLoadedMissionProgress(type: type, increment: increment, completion: completion)
        }
    }

    func updateMissionProgressWithValue(type: MissionType, currentValue: Int, completion: @escaping (Bool) -> Void) {
        ensureMissionsLoaded { [weak self] success in
            guard let self = self, success else {
                completion(false)
                return
            }
            self.updateLoadedMissionProgressWithValue(type: type, currentValue: currentValue, completion: completion)
        }
    }

    func recordAnswerProgress(isCorrect: Bool, additionalCorrectType: MissionType? = nil,
                              completion: @escaping (Bool) -> Void = { _ in }) {
        ensureMissionsLoaded { [weak self] success in
            guard let self = self, success else {
                completion(false)
                return
            }
            let updatedAnswer = self.incrementLoadedMissions(type: .answer, increment: 1)
            var updatedCorrectAnswer = false
            if isCorrect {
                updatedCorrectAnswer = self.incrementLoadedMissions(type: .correctAnswer, increment: 1)
                if let additionalCorrectType,
                   self.incrementLoadedMissions(type: additionalCorrectType, increment: 1) {
                    updatedCorrectAnswer = true
                }
            }
            guard updatedAnswer || updatedCorrectAnswer else { completion(false); return }
            self.saveMissions(completion: completion)
        }
    }

    private func ensureMissionsLoaded(completion: @escaping (Bool) -> Void) {
        guard let userId = authManager.currentUserId else {
            completion(false)
            return
        }

        guard loadedUserId == userId else {
            fetchMissions(completion: completion)
            return
        }

        if checkAndResetMissions(at: Date()) {
            saveMissions { _ in }
        }
        completion(true)
    }

    private func updateLoadedMissionProgress(type: MissionType, increment: Int, completion: @escaping (Bool) -> Void) {
        guard incrementLoadedMissions(type: type, increment: increment) else {
            completion(false)
            return
        }
        saveMissions(completion: completion)
    }

    private func incrementLoadedMissions(type: MissionType, category: MissionCategory? = nil, increment: Int) -> Bool {
        MissionCatalog.updateProgress(in: &missions, type: type, category: category) { $0 + increment }
    }

    private func updateLoadedMissionProgressWithValue(type: MissionType, currentValue: Int, completion: @escaping (Bool) -> Void) {
        let changed = MissionCatalog.updateProgress(in: &missions, type: type) { _ in currentValue }
        guard changed else {
            completion(false)
            return
        }
        saveMissions(completion: completion)
    }

    // MARK: - Claim Rewards

    func claimReward(missionId: String, completion: @escaping (Bool, Int, [InventoryReward]) -> Void) {
        guard let userId = authManager.currentUserId, loadedUserId == userId,
              let index = missions.firstIndex(where: { $0.id == missionId }),
              missions[index].isCompleted && !missions[index].isClaimed else {
            completion(false, 0, [])
            return
        }

        let reward = missions[index].rewardCoin
        let items = itemRewards(for: missions[index])

        authManager.grantRewardBundle(
            idempotencyKey: "missionReward:\(missionId)",
            coinAmount: reward,
            itemRewards: items
        ) { rewardSuccess in
            guard rewardSuccess, self.authManager.currentUserId == userId, self.loadedUserId == userId,
                  let currentIndex = self.missions.firstIndex(where: { $0.id == missionId }) else {
                completion(false, 0, [])
                return
            }

            self.missions[currentIndex].isClaimed = true
            self.saveMissions { saveSuccess in
                if saveSuccess {
                    completion(true, reward, items)
                } else {
                    if self.loadedUserId == userId,
                       let index = self.missions.firstIndex(where: { $0.id == missionId }) {
                        self.missions[index].isClaimed = false
                    }
                    completion(false, 0, [])
                }
            }
        }
    }

    func claimAllRewards(for category: MissionCategory? = nil, completion: @escaping (Bool, Int, [InventoryReward]) -> Void) {
        guard let userId = authManager.currentUserId, loadedUserId == userId else {
            completion(false, 0, [])
            return
        }

        let targets: [Mission]
        if let category {
            targets = missions.filter { $0.category == category && $0.isCompleted && !$0.isClaimed }
        } else {
            targets = missions.filter { $0.isCompleted && !$0.isClaimed }
        }

        guard !targets.isEmpty else {
            completion(false, 0, [])
            return
        }

        let totalReward = targets.reduce(0) { $0 + $1.rewardCoin }
        let totalItems = InventoryReward.merged(targets.flatMap { itemRewards(for: $0) })

        grantRewardsSequentially(for: targets, userId: userId) { rewardSuccess in
            guard rewardSuccess, self.authManager.currentUserId == userId, self.loadedUserId == userId else {
                completion(false, 0, [])
                return
            }

            let claimedIDs = Set(targets.map(\.id))
            for index in self.missions.indices where claimedIDs.contains(self.missions[index].id) {
                self.missions[index].isClaimed = true
            }

            self.saveMissions { saveSuccess in
                if saveSuccess {
                    completion(true, totalReward, totalItems)
                } else {
                    if self.loadedUserId == userId {
                        for index in self.missions.indices where claimedIDs.contains(self.missions[index].id) {
                            self.missions[index].isClaimed = false
                        }
                    }
                    completion(false, 0, [])
                }
            }
        }
    }

    private func grantRewardsSequentially(
        for targets: [Mission],
        userId: String,
        at index: Int = 0,
        completion: @escaping (Bool) -> Void
    ) {
        guard authManager.currentUserId == userId else {
            completion(false)
            return
        }
        guard index < targets.count else {
            completion(true)
            return
        }

        let mission = targets[index]
        authManager.grantRewardBundle(
            idempotencyKey: "missionReward:\(mission.id)",
            coinAmount: mission.rewardCoin,
            itemRewards: itemRewards(for: mission)
        ) { success in
            guard success else {
                completion(false)
                return
            }
            self.grantRewardsSequentially(
                for: targets,
                userId: userId,
                at: index + 1,
                completion: completion
            )
        }
    }

    // MARK: - Refresh

    func refreshAdventureMissions(userId: String) {
        guard authManager.currentUserId == userId else { return }
        var treasureCount = 0
        var chapterCount = 0
        if let forest = try? AdventureSaveRepository(defaults: .standard, accountID: userId).load() {
            treasureCount = AdventureWorld.nodes.filter { $0.kind == .treasure && forest.clearedNodeIDs.contains($0.id) }.count
            if forest.isChapterComplete { chapterCount += 1 }
        }
        for world in ChapterMapWorld.all {
            let repository = ChapterMapSaveRepository(defaults: .standard, accountID: userId, chapterID: world.id)
            guard let chapter = try? repository.load() else { continue }
            treasureCount += world.nodes.filter { $0.kind == .treasure && chapter.clearedNodeIDs.contains($0.id) }.count
            if chapter.isChapterComplete { chapterCount += 1 }
        }
        updateMilestones([.adventureTreasure: treasureCount, .adventureChapter: chapterCount], userId: userId)
    }

    func refreshCompanionMissions(_ companions: [Avatar], userId: String) {
        updateMilestones([
            .distinctCompanions: Set(companions.map(\.name)).count,
            .companionLevel: companions.map { $0.otomoProgress.level }.max() ?? 0,
        ], userId: userId)
    }

    private func updateMilestones(_ milestones: [MissionType: Int], userId: String) {
        guard authManager.currentUserId == userId else { return }
        ensureMissionsLoaded { [weak self] success in
            guard let self, success, self.authManager.currentUserId == userId else { return }
            var updated = self.missions
            var changed = false
            for (type, value) in milestones {
                if MissionCatalog.updateProgress(in: &updated, type: type, category: .normal,
                                                 value: { max($0, value) }) {
                    changed = true
                }
            }
            guard changed else { return }
            self.missions = updated
            self.saveMissions { _ in }
        }
    }

    func refreshAllMissions() {
        guard let userId = authManager.currentUserId, loadedUserId == userId else { return }

        refreshAdventureMissions(userId: userId)
        let now = Date()
        if let state = DailyQuickQuizStore.load(userId: userId),
           DailyQuickQuizStore.progress(state: state, now: now)?.isCompleted == true {
            recordEvent("quickQuiz-\(state.dayKey)", types: [.quickQuiz], userId: userId, occurredAt: now)
        }
        updateMissionProgressWithValue(type: .level, currentValue: authManager.level) { _ in }
        updateMissionProgressWithValue(type: .experience, currentValue: authManager.experience) { _ in }

        authManager.getUserMoney { [weak self] money in
            guard self?.authManager.currentUserId == userId else { return }
            self?.updateMissionProgressWithValue(type: .money, currentValue: money) { _ in }
        }

        authManager.fetchAvatars { [weak self] in
            guard let self, self.authManager.currentUserId == userId else { return }
            let avatarCount = self.authManager.avatars.reduce(0) { $0 + $1.count }
            self.updateMissionProgressWithValue(type: .avatar, currentValue: avatarCount) { _ in }
        }
    }
}

// MARK: - AuthManager Extension

extension AuthManager {
    func recordAnswer(isCorrect: Bool) {
        MissionManager.shared.recordAnswerProgress(isCorrect: isCorrect)
        GuildManager.shared.recordAnswer(isCorrect: isCorrect)
    }

    func recordLearningAnswer(isCorrect: Bool, quizLevel: QuizLevel, isReview: Bool) {
        let correctType: MissionType?
        if isReview {
            correctType = .reviewCorrect
        } else {
            switch quizLevel.localReviewCategory {
            case .itPassport: correctType = .itPassportCorrect
            case .fundamentalInformation: correctType = .fundamentalCorrect
            case .appliedInformation: correctType = .appliedCorrect
            case .embeddedSystems: correctType = .embeddedCorrect
            case .itStrategist: correctType = .itStrategistCorrect
            case .general, .securityManagement, .securitySpecialist, .networkSpecialist, .databaseSpecialist:
                correctType = nil
            }
        }
        MissionManager.shared.recordAnswerProgress(isCorrect: isCorrect, additionalCorrectType: correctType)
        GuildManager.shared.recordAnswer(isCorrect: isCorrect)
    }

    func recordGachaUsed(count: Int = 1) {
        MissionManager.shared.updateMissionProgress(type: .gacha, increment: count) { _ in }
    }

    func recordAvatarObtained() {
        let avatarCount = self.avatars.reduce(0) { $0 + $1.count }
        MissionManager.shared.updateMissionProgressWithValue(type: .avatar, currentValue: avatarCount) { _ in }
    }

    func recordStoryCompleted(isBoss: Bool = false) {
        MissionManager.shared.updateMissionProgress(type: .story, increment: 1) { _ in }
        GuildManager.shared.recordStoryCompleted(isBoss: isBoss)
    }

    func recordDungeonStep(position: Int, advanced: Bool = false) {
        if advanced, let userId = currentUserId {
            MissionManager.shared.recordEvent("dungeonTravel-\(position)", types: [.dungeonTravel], userId: userId)
        }
        MissionManager.shared.updateMissionProgressWithValue(type: .dungeonStep, currentValue: position) { _ in }
    }

    func recordGuerrillaParticipation() {
        MissionManager.shared.updateMissionProgress(type: .guerrilla, increment: 1) { _ in }
        GuildManager.shared.recordGuerrillaParticipation()
    }

    func recordGuerrillaWin() {
        MissionManager.shared.updateMissionProgress(type: .guerrillaWin, increment: 1) { _ in }
    }
}
