import Foundation
import Combine
import UIKit
import FirebaseAuth
import FirebaseDatabase

/// One worker per signed-in account, driven by Firebase connectivity and app lifecycle.
@MainActor
final class LearningSyncCoordinator {
    static let shared = LearningSyncCoordinator()
    private var started = false
    private var userID: String?
    private var generation = UUID()
    private var connected = false
    private var reviewsLoaded = false
    private var needsAnotherPass = false
    private var worker: Task<Void, Never>?
    private var retry: Task<Void, Never>?
    private var retryAttempt = 0
    private var observers = Set<AnyCancellable>()
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var connectionHandle: DatabaseHandle?
    private var connectionReference: DatabaseReference?

    func start() {
        guard !started else { return }
        started = true
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in self?.configure(userID: user?.uid) }
        }
        let reference = Database.database().reference(withPath: ".info/connected")
        connectionReference = reference
        connectionHandle = reference.observe(.value) { [weak self] snapshot in
            let connected = snapshot.value as? Bool == true
            Task { @MainActor in self?.connectionChanged(connected) }
        }
        NotificationCenter.default.publisher(for: Notification.Name("itquiz.learningSyncPending"))
            .merge(with: NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification))
            .sink { [weak self] _ in Task { @MainActor in self?.flush() } }
            .store(in: &observers)
        AppState.shared.$isSubscribed
            .sink { [weak self] _ in Task { @MainActor in self?.flush() } }
            .store(in: &observers)
        ConnectivityMonitor.shared.$isConnected
            .sink { [weak self] _ in Task { @MainActor in self?.flush() } }
            .store(in: &observers)
    }

    private func configure(userID: String?) {
        guard userID == Auth.auth().currentUser?.uid else { return }
        guard self.userID != userID else { flush(); return }
        generation = UUID()
        worker?.cancel(); worker = nil
        retry?.cancel(); retry = nil
        self.userID = userID
        reviewsLoaded = false
        retryAttempt = 0
        needsAnotherPass = false
        flush()
    }

    private func connectionChanged(_ value: Bool) {
        if connected != value {
            generation = UUID()
            worker?.cancel(); worker = nil
            retry?.cancel(); retry = nil
            reviewsLoaded = false
            retryAttempt = 0
        }
        connected = value
        if value { flush() }
    }

    private func isActive(userID: String, generation: UUID) -> Bool {
        self.generation == generation && self.userID == userID
            && Auth.auth().currentUser?.uid == userID && connected
            && ConnectivityMonitor.shared.isConnected && !Task.isCancelled
    }

    func flush() {
        guard started, connected, ConnectivityMonitor.shared.isConnected,
              let userID, Auth.auth().currentUser?.uid == userID else { return }
        if worker != nil { needsAnotherPass = true; return }
        retry?.cancel(); retry = nil
        needsAnotherPass = false
        let request = generation
        worker = Task { [weak self] in
            guard let self else { return }
            var rewardsReady = true
            for reward in ProgressionRewardOutbox.pending(userID: userID) {
                guard self.isActive(userID: userID, generation: request) else { return }
                let success = await self.syncReward(reward, generation: request)
                guard self.isActive(userID: userID, generation: request) else { return }
                guard success else { rewardsReady = false; break }
                ProgressionRewardOutbox.acknowledge(reward)
            }
            let subscribed = AppState.shared.isSubscribed
            let canSyncDays = subscribed || LocalReviewScheduleStore.records(userID: userID).contains { $0.remoteID != nil }
            let hasReviewWork = !LocalReviewScheduleStore.pendingRecords(userID: userID, subscribed: subscribed).isEmpty
                || (canSyncDays && !LocalReviewScheduleStore.pendingDays(userID: userID).isEmpty)
            var reviewsReady = true
            if hasReviewWork && !self.reviewsLoaded {
                reviewsReady = await Self.refreshReviews(userID: userID)
                guard self.isActive(userID: userID, generation: request) else { return }
                self.reviewsLoaded = reviewsReady
            }
            let batch = LearningSyncBatch(
                isActive: { [weak self] in self?.isActive(userID: userID, generation: request) == true },
                isSubscribed: { AppState.shared.isSubscribed },
                uploadReview: { record, userID in
                    await withCheckedContinuation { continuation in
                        ReviewScheduleService.uploadLocalReview(record, userId: userID) {
                            continuation.resume(returning: $0)
                        }
                    }
                },
                uploadDay: { day, completedAt, userID in
                    await withCheckedContinuation { continuation in
                        Database.database().reference().child(ReviewScheduleService.reviewActivityPath)
                            .child(userID).child(day)
                            .setValue(["completedAt": Int64(completedAt * 1_000)]) { error, _ in
                                continuation.resume(returning: error == nil)
                            }
                    }
                },
                uploadStats: Self.uploadStats
            )
            let outcome = await batch.drain(userID: userID, reviewsReady: reviewsReady)
            guard self.generation == request else { return }
            self.worker = nil
            switch rewardsReady ? outcome : .retry {
            case .retry:
                self.scheduleRetry()
            case .complete:
                self.retryAttempt = 0
                if self.needsAnotherPass { self.flush() }
            case .interrupted:
                break
            }
        }
    }

    private func syncReward(_ reward: ProgressionReward, generation: UUID) async -> Bool {
        var dungeonReceipt: DungeonSettlementMutation.Receipt?
        if reward.dungeon != nil {
            dungeonReceipt = await withCheckedContinuation { continuation in
                PositionViewModel.shared.commitDungeonSettlement(reward) { continuation.resume(returning: $0) }
            }
            guard let dungeonReceipt, isActive(userID: reward.userID, generation: generation) else { return false }
            if dungeonReceipt == .superseded {
                return PositionViewModel.shared.finishDungeonSettlement(reward, receipt: dungeonReceipt)
            }
        }

        let committed: Bool = await withCheckedContinuation { continuation in
            AuthManager.shared.commitProgressionReward(reward) { continuation.resume(returning: $0) }
        }
        guard committed, isActive(userID: reward.userID, generation: generation) else { return false }
        guard let dungeonReceipt else { return true }

        if let settlement = reward.dungeon, let rivalID = settlement.rivalID {
            let applied: Bool = await withCheckedContinuation { continuation in
                AuthManager.shared.recordDungeonRivalResult(
                    battleID: reward.id, userID: reward.userID, rivalID: rivalID,
                    victory: settlement.kind == .victory
                ) { continuation.resume(returning: $0) }
            }
            guard applied, isActive(userID: reward.userID, generation: generation) else { return false }
        }
        return PositionViewModel.shared.finishDungeonSettlement(reward, receipt: dungeonReceipt)
    }

    private func scheduleRetry() {
        guard connected, let userID else { return }
        reviewsLoaded = false
        retryAttempt = min(retryAttempt + 1, 6)
        let delay = UInt64(min(60, 1 << retryAttempt)) * 1_000_000_000
        let request = generation
        retry = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: delay) } catch { return }
            guard let self, self.isActive(userID: userID, generation: request) else { return }
            self.retry = nil
            self.flush()
        }
    }

    private static func refreshReviews(userID: String) async -> Bool {
        let dueLoaded: Bool = await withCheckedContinuation { continuation in
            ReviewScheduleService.fetchDueQuestions(userId: userID) { result in
                if case .success = result { continuation.resume(returning: true) }
                else { continuation.resume(returning: false) }
            }
        }
        guard dueLoaded, Auth.auth().currentUser?.uid == userID, !Task.isCancelled else { return false }
        return await withCheckedContinuation { continuation in
            ReviewScheduleService.fetchMasteredQuestions(userId: userID) { result in
                if case .success = result { continuation.resume(returning: true) }
                else { continuation.resume(returning: false) }
            }
        }
    }

    private static func uploadStats(_ event: LearningStatsEvent, destination: LearningStatsMutation.Destination) async -> Bool {
        guard Auth.auth().currentUser?.uid == event.userID, !Task.isCancelled else { return false }
        let path = destination == .rates ? "rates" : "answers"
        return await withCheckedContinuation { continuation in
            Database.database().reference().child(path).child(event.userID).runTransactionBlock({ data in
                guard let value = LearningStatsMutation.apply(event, to: data.value, destination: destination) else {
                    return .abort()
                }
                data.value = value
                return .success(withValue: data)
            }, andCompletionBlock: { error, committed, _ in
                continuation.resume(returning: error == nil && committed)
            }, withLocalEvents: false)
        }
    }
}
