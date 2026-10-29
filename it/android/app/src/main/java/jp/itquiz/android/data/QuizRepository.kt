package jp.itquiz.android.data

import androidx.room.withTransaction
import java.util.UUID

data class LearningState(val sessions: List<SessionRecord>, val visible: SessionRecord?) {
    val active get() = sessions.firstOrNull { !it.completed }
    val history get() = sessions.filter { it.completed }
    val answerCount get() = sessions.sumOf { it.answers.size }
    val correctCount get() = sessions.sumOf { it.correctCount }
}

class QuizRepository(
    private val database: QuizDatabase,
    private val now: () -> Long = System::currentTimeMillis,
    private val select: (List<QuestionEntity>, Int) -> List<QuestionEntity> = { questions, count -> questions.shuffled().take(count) },
) {
    private val dao = database.quizDao()

    suspend fun installCatalog(catalog: QuestionCatalog) = database.withTransaction {
        if (dao.questionCount(catalog.version) != catalog.questions.size) {
            // Session snapshots survive catalog replacements, including changed explanations.
            dao.clearCatalog()
            dao.insertQuestions(catalog.questions)
        }
    }

    suspend fun load(ownerId: String): LearningState = database.withTransaction {
        val sessions = dao.sessions(ownerId)
        val visibleId = dao.launchState(ownerId)?.visibleSessionId
        LearningState(sessions, sessions.firstOrNull { it.session.id == visibleId })
    }

    suspend fun start(ownerId: String, category: QuizCategory, count: Int): String = database.withTransaction {
        require(count in setOf(5, 10))
        val active = dao.sessions(ownerId).firstOrNull { !it.completed }
        if (active != null) {
            dao.setLaunchState(LaunchStateEntity(ownerId, active.session.id))
            return@withTransaction active.session.id
        }
        val candidates = dao.questions(category.key).distinctBy { it.questionId }
        require(candidates.size >= count) { "Not enough questions" }
        val selected = select(candidates, count)
        require(selected.size == count && selected.map { it.questionId }.distinct().size == count)
        val id = UUID.randomUUID().toString()
        dao.insertSession(SessionEntity(id, ownerId, category.key, count, startedAt = now()))
        dao.insertSnapshots(selected.mapIndexed { ordinal, q ->
            SessionQuestionEntity(id, ordinal, q.questionId, q.prompt, q.choicesJson, q.correctIndex, q.explanation, q.contentVersion)
        })
        dao.setLaunchState(LaunchStateEntity(ownerId, id))
        id
    }

    suspend fun answer(ownerId: String, id: String, expectedOrdinal: Int, choice: Int) = database.withTransaction {
        val record = requireNotNull(dao.session(ownerId, id))
        val session = record.session
        // Stale tap events cannot answer the next question or overwrite an accepted answer.
        if (session.phase != SessionEntity.QUESTION || session.currentOrdinal != expectedOrdinal) return@withTransaction
        val question = record.orderedQuestions[expectedOrdinal]
        require(choice in decodeChoices(question.choicesJson).indices)
        dao.insertAnswer(AnswerEntity(id, expectedOrdinal, choice, choice == question.correctIndex, now()))
        dao.updateSession(session.copy(phase = SessionEntity.EXPLANATION))
    }

    suspend fun next(ownerId: String, id: String, expectedOrdinal: Int) = database.withTransaction {
        val record = requireNotNull(dao.session(ownerId, id))
        val session = record.session
        if (session.phase != SessionEntity.EXPLANATION || session.currentOrdinal != expectedOrdinal) return@withTransaction
        check(record.answers.any { it.ordinal == expectedOrdinal })
        val last = expectedOrdinal == session.questionCount - 1
        if (last) check(record.answers.size == session.questionCount)
        dao.updateSession(session.copy(
            currentOrdinal = if (last) expectedOrdinal else expectedOrdinal + 1,
            phase = if (last) SessionEntity.COMPLETED else SessionEntity.QUESTION,
            completedAt = if (last) now() else null,
        ))
    }

    suspend fun open(ownerId: String, id: String) = database.withTransaction {
        requireNotNull(dao.session(ownerId, id))
        dao.setLaunchState(LaunchStateEntity(ownerId, id))
    }

    suspend fun home(ownerId: String) = database.withTransaction {
        dao.setLaunchState(LaunchStateEntity(ownerId, null))
    }
}
