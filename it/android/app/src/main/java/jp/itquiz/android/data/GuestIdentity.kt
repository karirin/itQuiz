package jp.itquiz.android.data

import android.content.Context
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.first
import java.util.UUID

private val Context.installationStore by preferencesDataStore("installation")

class GuestIdentity(private val context: Context) {
    suspend fun ownerId(): String {
        val key = stringPreferencesKey("guest_installation_id")
        // A read failure must surface; minting another identity would hide existing progress.
        val existing = context.installationStore.data.first()[key]
        if (existing != null) return "guest:$existing"
        val saved = context.installationStore.edit { values ->
            if (values[key] == null) values[key] = UUID.randomUUID().toString()
        }
        return "guest:${checkNotNull(saved[key])}"
    }
}
