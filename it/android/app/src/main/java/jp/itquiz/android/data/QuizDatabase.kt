package jp.itquiz.android.data

import androidx.room.*

@Entity(tableName = "questions")
data class QuestionEntity(
    @PrimaryKey val catalogKey: String,
    val questionId: String,
    val category: String,
    val sourceOrdinal: Int,
    val prompt: String,
    val choicesJson: String,
    val correctIndex: Int,
    val explanation: String,
    val contentVersion: String,
)

@Entity(tableName = "sessions", indices = [Index("ownerId")])
data class SessionEntity(
    @PrimaryKey val id: String,
    val ownerId: String,
    val category: String,
    val questionCount: Int,
    val currentOrdinal: Int = 0,
    val phase: String = QUESTION,
    val startedAt: Long,
    val completedAt: Long? = null,
) {
    companion object {
        const val QUESTION = "question"
        const val EXPLANATION = "explanation"
        const val COMPLETED = "completed"
    }
}

@Entity(
    tableName = "session_questions", primaryKeys = ["sessionId", "ordinal"],
    foreignKeys = [ForeignKey(entity = SessionEntity::class, parentColumns = ["id"], childColumns = ["sessionId"], onDelete = ForeignKey.CASCADE)],
)
data class SessionQuestionEntity(
    val sessionId: String,
    val ordinal: Int,
    val questionId: String,
    val prompt: String,
    val choicesJson: String,
    val correctIndex: Int,
    val explanation: String,
    val contentVersion: String,
)

@Entity(
    tableName = "answers", primaryKeys = ["sessionId", "ordinal"],
    foreignKeys = [ForeignKey(entity = SessionQuestionEntity::class, parentColumns = ["sessionId", "ordinal"], childColumns = ["sessionId", "ordinal"], onDelete = ForeignKey.CASCADE)],
)
data class AnswerEntity(
    val sessionId: String,
    val ordinal: Int,
    val selectedIndex: Int,
    val isCorrect: Boolean,
    val answeredAt: Long,
)

// The visible route is committed with progression, so process death cannot split them.
@Entity(tableName = "launch_state")
data class LaunchStateEntity(@PrimaryKey val ownerId: String, val visibleSessionId: String?)

data class SessionRecord(
    @Embedded val session: SessionEntity,
    @Relation(parentColumn = "id", entityColumn = "sessionId") val questions: List<SessionQuestionEntity>,
    @Relation(parentColumn = "id", entityColumn = "sessionId") val answers: List<AnswerEntity>,
) {
    val orderedQuestions get() = questions.sortedBy { it.ordinal }
    val correctCount get() = answers.count { it.isCorrect }
    val accuracy get() = if (answers.isEmpty()) 0 else correctCount * 100 / answers.size
    val completed get() = session.phase == SessionEntity.COMPLETED
}

@Dao
interface QuizDao {
    @Query("SELECT * FROM questions WHERE category = :category ORDER BY sourceOrdinal")
    suspend fun questions(category: String): List<QuestionEntity>

    @Query("SELECT COUNT(*) FROM questions WHERE contentVersion = :version")
    suspend fun questionCount(version: String): Int

    @Query("DELETE FROM questions") suspend fun clearCatalog()
    @Insert suspend fun insertQuestions(questions: List<QuestionEntity>)
    @Insert suspend fun insertSession(session: SessionEntity)
    @Insert suspend fun insertSnapshots(questions: List<SessionQuestionEntity>)
    @Insert suspend fun insertAnswer(answer: AnswerEntity)
    @Update suspend fun updateSession(session: SessionEntity)
    @Upsert suspend fun setLaunchState(state: LaunchStateEntity)

    @Query("SELECT * FROM launch_state WHERE ownerId = :ownerId")
    suspend fun launchState(ownerId: String): LaunchStateEntity?

    @Transaction
    @Query("SELECT * FROM sessions WHERE ownerId = :ownerId ORDER BY startedAt DESC, id DESC")
    suspend fun sessions(ownerId: String): List<SessionRecord>

    @Transaction
    @Query("SELECT * FROM sessions WHERE id = :id AND ownerId = :ownerId")
    suspend fun session(ownerId: String, id: String): SessionRecord?
}

@Database(
    entities = [QuestionEntity::class, SessionEntity::class, SessionQuestionEntity::class, AnswerEntity::class, LaunchStateEntity::class],
    version = 1, exportSchema = true,
)
abstract class QuizDatabase : RoomDatabase() {
    abstract fun quizDao(): QuizDao
}
