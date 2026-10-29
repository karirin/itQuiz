package jp.itquiz.android

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import jp.itquiz.android.data.*
import kotlinx.coroutines.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class QuizPersistenceTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val databaseName = "test-${UUID.randomUUID()}.db"
    private lateinit var database: QuizDatabase
    private lateinit var repository: QuizRepository
    private val owner = "guest:test-one"
    private lateinit var catalog: QuestionCatalog

    private fun open() {
        database = Room.databaseBuilder(context, QuizDatabase::class.java, databaseName).build()
        repository = QuizRepository(database, now = { 1_800_000_000_000L }, select = { questions, count -> questions.take(count) })
    }

    @Before fun setup() = runBlocking {
        open()
        catalog = QuestionCatalog.read(context)
        repository.installCatalog(catalog)
    }

    @After fun cleanup() {
        database.close()
        context.deleteDatabase(databaseName)
    }

    @Test fun importedContentPreservesAllFourBanksAndAnswerIndexes() = runBlocking {
        assertEquals(844, catalog.questions.size)
        assertEquals(841, catalog.questions.map { it.questionId }.distinct().size)
        assertEquals(listOf(156, 213, 258, 217), QuizCategory.entries.map { database.quizDao().questions(it.key).size })
        assertTrue(catalog.questions.all { it.correctIndex in decodeChoices(it.choicesJson).indices })
        QuizCategory.entries.forEach { category ->
            val id = repository.start("guest:${category.key}", category, 10)
            val questions = repository.load("guest:${category.key}").visible!!.questions
            assertEquals(10, questions.size)
            assertEquals(10, questions.map { it.questionId }.distinct().size)
            assertEquals(id, questions.first().sessionId)
        }
    }

    @Test fun questionsExplanationsAndResultsSurviveDatabaseReopen() = runBlocking {
        val id = repository.start(owner, QuizCategory.BASIC, 5)
        val original = repository.load(owner).visible!!.orderedQuestions
        database.close(); open()
        assertEquals(original, repository.load(owner).visible!!.orderedQuestions)
        assertEquals(SessionEntity.QUESTION, repository.load(owner).visible!!.session.phase)

        original.forEachIndexed { ordinal, question ->
            val choice = if (ordinal == 0) (question.correctIndex + 1) % 4 else question.correctIndex
            repository.answer(owner, id, ordinal, choice)
            database.close(); open()
            val restored = repository.load(owner).visible!!
            assertEquals(SessionEntity.EXPLANATION, restored.session.phase)
            assertEquals(choice, restored.answers.single { it.ordinal == ordinal }.selectedIndex)
            repository.next(owner, id, ordinal)
        }
        database.close(); open()
        val result = repository.load(owner).visible!!
        assertTrue(result.completed)
        assertEquals(4, result.correctCount)
        assertEquals(80, result.accuracy)
        assertEquals(1_800_000_000_000L, result.session.completedAt)
        repository.home(owner)
        database.close(); open()
        assertNull(repository.load(owner).visible)
        assertEquals(1, repository.load(owner).history.size)
        repository.open(owner, id)
        assertEquals(result, repository.load(owner).visible)
    }

    @Test fun duplicateAndStaleActionsCannotDoubleCountOrSkipQuestions() = runBlocking {
        val id = repository.start(owner, QuizCategory.BASIC, 5)
        coroutineScope {
            repeat(20) { launch(Dispatchers.IO) { repository.answer(owner, id, 0, 0) } }
        }
        assertEquals(1, repository.load(owner).answerCount)
        coroutineScope {
            repeat(20) { launch(Dispatchers.IO) { repository.next(owner, id, 0) } }
        }
        repository.answer(owner, id, 0, 1)
        assertEquals(1, repository.load(owner).visible!!.session.currentOrdinal)
        assertEquals(SessionEntity.QUESTION, repository.load(owner).visible!!.session.phase)
        assertEquals(1, repository.load(owner).answerCount)
        for (ordinal in 1..4) {
            repository.answer(owner, id, ordinal, 0)
            repository.next(owner, id, ordinal)
        }
        val completedAt = repository.load(owner).visible!!.session.completedAt
        repeat(10) {
            repository.next(owner, id, 4)
            repository.answer(owner, id, 4, 2)
        }
        assertEquals(5, repository.load(owner).answerCount)
        assertEquals(1, repository.load(owner).history.size)
        assertEquals(completedAt, repository.load(owner).visible!!.session.completedAt)
    }

    @Test fun invalidAnswerAndPrematureNextDoNotMutateProgress() = runBlocking {
        val id = repository.start(owner, QuizCategory.BASIC, 5)
        repository.next(owner, id, 0)
        try {
            repository.answer(owner, id, 0, 99)
            fail("Invalid choice was accepted")
        } catch (_: IllegalArgumentException) { }
        val state = repository.load(owner)
        assertEquals(0, state.answerCount)
        assertEquals(SessionEntity.QUESTION, state.visible!!.session.phase)
        assertEquals(0, state.visible!!.session.currentOrdinal)
    }

    @Test fun failedProgressWriteRollsBackTheAnswerAndCanBeRetried() = runBlocking {
        val id = repository.start(owner, QuizCategory.BASIC, 5)
        database.openHelper.writableDatabase.execSQL(
            "CREATE TRIGGER reject_progress BEFORE UPDATE ON sessions BEGIN SELECT RAISE(ABORT, 'simulated write failure'); END"
        )
        var failed = false
        try { repository.answer(owner, id, 0, 0) } catch (_: android.database.sqlite.SQLiteException) { failed = true }
        assertTrue(failed)
        assertEquals(0, repository.load(owner).answerCount)
        assertEquals(SessionEntity.QUESTION, repository.load(owner).visible!!.session.phase)
        database.openHelper.writableDatabase.execSQL("DROP TRIGGER reject_progress")
        repository.answer(owner, id, 0, 0)
        assertEquals(1, repository.load(owner).answerCount)
        assertEquals(SessionEntity.EXPLANATION, repository.load(owner).visible!!.session.phase)
    }

    @Test fun ownersAreIsolatedAndConcurrentStartsKeepOneActiveSession() = runBlocking {
        val ids = coroutineScope {
            List(10) { async(Dispatchers.IO) { repository.start(owner, QuizCategory.BASIC, 5) } }.awaitAll()
        }
        assertEquals(1, ids.distinct().size)
        val another = "guest:test-two"
        assertTrue(repository.load(another).sessions.isEmpty())
        try {
            repository.open(another, ids.first())
            fail("Cross-owner record was opened")
        } catch (_: IllegalArgumentException) { }
        assertNull(repository.load(another).visible)
        val secondId = repository.start(another, QuizCategory.TECHNOLOGY, 5)
        assertNotEquals(ids.first(), secondId)
        assertEquals(1, repository.load(owner).sessions.size)
    }

    @Test fun catalogUpdateKeepsInFlightSnapshotAndSavedExplanation() = runBlocking {
        val id = repository.start(owner, QuizCategory.BASIC, 5)
        val original = repository.load(owner).visible!!.orderedQuestions
        repository.answer(owner, id, 0, original.first().correctIndex)
        repository.installCatalog(QuestionCatalog("new-version", catalog.questions.map {
            it.copy(prompt = "Updated prompt", explanation = "Updated explanation", contentVersion = "new-version")
        }))
        database.close(); open()
        assertEquals(original, repository.load(owner).visible!!.orderedQuestions)
        assertEquals(SessionEntity.EXPLANATION, repository.load(owner).visible!!.session.phase)
        assertEquals(844, database.quizDao().questionCount("new-version"))
    }

    @Test fun interruptionKeepsAnswerAndReopensSameQuestion() = runBlocking {
        val id = repository.start(owner, QuizCategory.MANAGEMENT, 5)
        repository.answer(owner, id, 0, 2)
        repository.home(owner)
        database.close(); open()
        assertNull(repository.load(owner).visible)
        assertEquals(id, repository.load(owner).active!!.session.id)
        // Starting another category must resume the pending session, not discard it.
        assertEquals(id, repository.start(owner, QuizCategory.STRATEGY, 10))
        assertEquals(2, repository.load(owner).visible!!.answers.single().selectedIndex)
    }
}
