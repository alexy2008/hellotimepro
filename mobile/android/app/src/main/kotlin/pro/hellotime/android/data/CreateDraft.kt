package pro.hellotime.android.data

import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.MutablePreferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import kotlinx.coroutines.flow.first
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Instant

@Serializable
data class CreateDraft(
    val title: String = "",
    val content: String = "",
    val openAt: String = Instant.now().atZone(java.time.ZoneOffset.UTC).plusYears(1).toInstant().toString(),
    val inPlaza: Boolean = true,
)

class DraftStore(private val prefs: DataStore<Preferences>) {
    private val key = stringPreferencesKey("create.draft")
    private val ownerKey = stringPreferencesKey("create.owner")

    suspend fun load(owner: String): CreateDraft {
        val saved = prefs.data.first()
        if (saved[ownerKey] != owner) return CreateDraft()
        return saved[key]?.let { runCatching { Json.decodeFromString<CreateDraft>(it) }.getOrNull() } ?: CreateDraft()
    }

    suspend fun save(owner: String, draft: CreateDraft) {
        prefs.edit {
            it[ownerKey] = owner
            it[key] = Json.encodeToString(draft)
        }
    }

    fun clear(saved: MutablePreferences) {
        saved.remove(ownerKey)
        saved.remove(key)
    }
}
