package jp.itquiz.android

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class QuizFlowTest {
    @get:Rule val compose = createEmptyComposeRule()

    private fun awaitTag(tag: String) {
        compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }
    }

    @Test fun launchAnswerInterruptResumeFinishAndReopenResult() {
        val app = ApplicationProvider.getApplicationContext<QuizApplication>()
        // Tests run on the dedicated emulator installation of this new application ID.
        runBlocking(Dispatchers.IO) { app.database.clearAllTables() }
        ActivityScenario.launch(MainActivity::class.java).use { scenario ->
            awaitTag("home")
            compose.onNodeWithTag("start_basic").performScrollTo().performClick()
            awaitTag("quiz")
            val owner = runBlocking { app.identity.ownerId() }
            val record = runBlocking { app.repository.load(owner).visible!! }
            val firstChoice = record.orderedQuestions[0].correctIndex
            compose.onNodeWithTag("choice_$firstChoice").performScrollTo().performClick()
            awaitTag("explanation")
            compose.onNodeWithText("中断する").performClick()
            compose.onNodeWithText("中断してホームへ").performClick()
            awaitTag("resume")
            scenario.recreate()
            awaitTag("resume")
            compose.onNodeWithTag("resume").performScrollTo().performClick()
            awaitTag("explanation")
            compose.onNodeWithTag("choice_$firstChoice").assertIsNotEnabled()
            compose.onNodeWithTag("next").performScrollTo().performClick()
            for (ordinal in 1..4) {
                compose.waitUntil(10_000) {
                    compose.onAllNodesWithText("${ordinal + 1} / 5 問").fetchSemanticsNodes().isNotEmpty()
                }
                val correct = record.orderedQuestions[ordinal].correctIndex
                compose.onNodeWithTag("choice_$correct").performScrollTo().performClick()
                awaitTag("explanation")
                compose.onNodeWithTag("next").performScrollTo().performClick()
            }
            awaitTag("result")
            compose.onNodeWithTag("score").assertTextEquals("5 / 5")
            scenario.recreate()
            awaitTag("result")
            compose.onNodeWithTag("score").assertTextEquals("5 / 5")
            compose.onNodeWithTag("result_home").performScrollTo().performClick()
            awaitTag("home")
            compose.onNodeWithText("5 / 5 正解").performScrollTo().performClick()
            awaitTag("result")
            compose.onNodeWithTag("score").assertTextEquals("5 / 5")
            val saved = runBlocking { app.repository.load(owner) }
            assertEquals(5, saved.answerCount)
            assertEquals(1, saved.history.size)
        }
    }
}
