#!/usr/bin/env python3
"""Exercise the production quiz completion adapters without Firebase or live accounts."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def declaration(path, marker):
    source = (ROOT / path).read_text()
    start = source.index(marker)
    opening = source.index("{", start)
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end].replace("private func", "func", 1)


support = r'''
import Foundation
enum Category { case itPassport }
enum QuizLevel {
    case itBasic
    var description: String { "itBasic" }
    var localReviewCategory: Category { .itPassport }
}
final class AuthManager { var currentUserId: String? }
final class Connection { var isConnected = false }
final class WeaknessCourseStore {
    static let shared = WeaknessCourseStore()
    var userID: String?
    func sync() {}
}
final class PushNotificationService {
    static let shared = PushNotificationService()
    func recordLearningActivity(userId: String) {}
}
@MainActor final class LearningSyncCoordinator {
    static let shared = LearningSyncCoordinator()
    func flush() {}
}
struct WeeklyLeagueQuizContext { let results: [Int]; let quizLevel: QuizLevel; let didClear: Bool }
final class WeeklyLeagueService {
    static let shared = WeeklyLeagueService()
    func recordQuizResult(userId: String, context: WeeklyLeagueQuizContext, sessionId: String) {}
}
final class RateManager {
    static let shared = RateManager()
'''
support += declaration("Managers/RateManager.swift", "@discardableResult\n    func recordQuizSession") + "\n}\n"

probes = []
for name, path in [
    ("NormalQuiz", "Quiz/QuizView.swift"),
    ("StoryQuiz", "Quiz/StoryQuizView.swift"),
    ("StoryUserQuiz", "Quiz/StoryUserQuizView.swift"),
]:
    probes.append(f"final class {name} {{" + r'''
    let authManager = AuthManager()
    let connectivity = Connection()
    var reviewSessionUserID: String?
    var learningSessionUserID: String?
    var hasPersistedQuizStats = false
    var isInfiniteMode = false
    var answerCount = 5
    var correctAnswerCount = 3
    var quizLevel = QuizLevel.itBasic
    var leagueSessionId = UUID().uuidString
    var quizResults: [Int] = []
    var monsterHP = 0
    var victoryFlag = true
''' + declaration(path, "private func persistQuizStatsIfPossible()") + "\n}\n")

checks = r'''
@main struct Tests {
    @MainActor static func main() {
        let owner = "LearningSyncIntegrationTests-" + UUID().uuidString
        let other = owner + "-other"
        defer {
            UserDefaults.standard.removeObject(forKey: "learningStatsOutbox.v1." + owner)
            UserDefaults.standard.removeObject(forKey: "learningStatsOutbox.v1." + other)
        }
        let normal = NormalQuiz()
        normal.authManager.currentUserId = owner
        normal.reviewSessionUserID = owner
        normal.persistQuizStatsIfPossible()
        precondition(normal.hasPersistedQuizStats, "Offline completion is accepted after local enqueue")
        precondition(LearningStatsOutbox.pending(userID: owner).count == 1)
        normal.persistQuizStatsIfPossible()
        precondition(LearningStatsOutbox.pending(userID: owner).count == 1, "Repeated completion stays single")

        let story = StoryQuiz()
        story.authManager.currentUserId = owner
        story.learningSessionUserID = owner
        story.persistQuizStatsIfPossible()
        story.persistQuizStatsIfPossible()
        precondition(story.hasPersistedQuizStats && LearningStatsOutbox.pending(userID: owner).count == 2)

        let user = StoryUserQuiz()
        user.authManager.currentUserId = owner
        user.learningSessionUserID = owner
        user.persistQuizStatsIfPossible()
        user.persistQuizStatsIfPossible()
        precondition(user.hasPersistedQuizStats && LearningStatsOutbox.pending(userID: owner).count == 3)

        let switched = NormalQuiz()
        switched.reviewSessionUserID = owner
        switched.authManager.currentUserId = other
        switched.persistQuizStatsIfPossible()
        precondition(!switched.hasPersistedQuizStats && LearningStatsOutbox.pending(userID: other).isEmpty,
                     "A completion cannot be charged to a different signed-in account")
        let switchedStory = StoryQuiz()
        switchedStory.learningSessionUserID = owner
        switchedStory.authManager.currentUserId = other
        switchedStory.persistQuizStatsIfPossible()
        let switchedUser = StoryUserQuiz()
        switchedUser.learningSessionUserID = owner
        switchedUser.authManager.currentUserId = other
        switchedUser.persistQuizStatsIfPossible()
        precondition(!switchedStory.hasPersistedQuizStats && !switchedUser.hasPersistedQuizStats)
        precondition(LearningStatsOutbox.pending(userID: owner).count == 3 && LearningStatsOutbox.pending(userID: other).isEmpty)

        let empty = NormalQuiz()
        empty.reviewSessionUserID = owner
        empty.authManager.currentUserId = owner
        empty.answerCount = 0
        empty.persistQuizStatsIfPossible()
        precondition(!empty.hasPersistedQuizStats)
        let infinite = NormalQuiz()
        infinite.reviewSessionUserID = owner
        infinite.authManager.currentUserId = owner
        infinite.isInfiniteMode = true
        infinite.persistQuizStatsIfPossible()
        precondition(!infinite.hasPersistedQuizStats)
        let signedInDuringPractice = NormalQuiz()
        signedInDuringPractice.authManager.currentUserId = owner
        signedInDuringPractice.persistQuizStatsIfPossible()
        precondition(signedInDuringPractice.hasPersistedQuizStats,
                     "An initial guest practice can attach to the account obtained before completion")
        print("Quiz completion sync integration checks passed (normal, story, user battle, offline, duplicates, account switch)")
    }
}
'''
files = [
    "Quiz/QuizQuestion.swift", "Quiz/ReviewQuestionContent.swift", "Quiz/HomeLearningActivity.swift", "Quiz/DailyReviewStore.swift",
    "Quiz/DailyQuickQuizStore.swift", "Quiz/LearningEntryContext.swift", "Quiz/ReviewAccessPolicy.swift",
    "Quiz/LearningAnalytics.swift", "Quiz/LearningSyncQueue.swift",
]
with tempfile.TemporaryDirectory(prefix="learning-sync-integration-") as directory:
    path = Path(directory)
    (path / "Tests.swift").write_text(support + "\n".join(probes) + checks)
    subprocess.run(["xcrun", "swiftc", *[str(ROOT / file) for file in files],
                    str(path / "Tests.swift"), "-o", str(path / "tests")], check=True)
    subprocess.run([str(path / "tests")], check=True)
