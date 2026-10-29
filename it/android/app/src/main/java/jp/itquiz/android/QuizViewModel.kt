package jp.itquiz.android

import android.app.Application
import android.util.Log
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import jp.itquiz.android.data.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class QuizUiState(
    val learning: LearningState? = null,
    val busy: Boolean = true,
    val error: String? = null,
)

class QuizViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as QuizApplication
    private val repository = app.repository
    private var ownerId: String? = null
    private val mutableState = MutableStateFlow(QuizUiState())
    val state = mutableState.asStateFlow()

    init { initialize() }

    fun initialize() {
        if (ownerId != null) { refresh(); return }
        mutableState.value = mutableState.value.copy(busy = true, error = null)
        viewModelScope.launch {
            try {
                val loaded = withContext(Dispatchers.IO) {
                    val id = app.identity.ownerId()
                    repository.installCatalog(QuestionCatalog.read(app))
                    id to repository.load(id)
                }
                ownerId = loaded.first
                mutableState.value = QuizUiState(loaded.second, busy = false)
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { fail(e) }
        }
    }

    private fun act(operation: suspend (String) -> Unit) {
        if (mutableState.value.busy) return
        val id = ownerId ?: return
        mutableState.value = mutableState.value.copy(busy = true, error = null)
        viewModelScope.launch {
            try {
                val loaded = withContext(Dispatchers.IO) {
                    operation(id)
                    repository.load(id)
                }
                mutableState.value = QuizUiState(loaded, busy = false)
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { fail(e) }
        }
    }

    private fun fail(error: Exception) {
        Log.e("ITQuiz", "Local learning state could not be loaded or saved", error)
        mutableState.value = mutableState.value.copy(busy = false,
            error = "記録を読み込めないか、保存できませんでした。空き容量を確認して再読み込みしてください。")
    }

    fun refresh() = act { }
    fun start(category: QuizCategory, count: Int) = act { repository.start(it, category, count) }
    fun answer(sessionId: String, ordinal: Int, choice: Int) = act { repository.answer(it, sessionId, ordinal, choice) }
    fun next(sessionId: String, ordinal: Int) = act { repository.next(it, sessionId, ordinal) }
    fun open(id: String) = act { repository.open(it, id) }
    fun home() = act { repository.home(it) }
}
