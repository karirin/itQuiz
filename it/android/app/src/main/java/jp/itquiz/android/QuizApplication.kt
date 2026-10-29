package jp.itquiz.android

import android.app.Application
import androidx.room.Room
import jp.itquiz.android.data.GuestIdentity
import jp.itquiz.android.data.QuizDatabase
import jp.itquiz.android.data.QuizRepository

class QuizApplication : Application() {
    val database by lazy {
        Room.databaseBuilder(this, QuizDatabase::class.java, "itquiz.db").build()
    }
    val repository by lazy { QuizRepository(database) }
    val identity by lazy { GuestIdentity(this) }
}
