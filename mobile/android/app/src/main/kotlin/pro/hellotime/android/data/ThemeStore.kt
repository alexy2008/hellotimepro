package pro.hellotime.android.data

import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

private val KEY_THEME = stringPreferencesKey("theme.mode")
private val KEY_SKIN = stringPreferencesKey("theme.skin")

enum class Skin(val label: String) { Paper("时笺"), Amber("琥珀") }

class ThemeStore(private val prefs: DataStore<Preferences>, private val scope: CoroutineScope) {
    val dark = MutableStateFlow(false)
    val skin = MutableStateFlow(Skin.Paper)

    suspend fun hydrate() {
        val saved = prefs.data.first()
        dark.value = saved[KEY_THEME] == "dark"
        skin.value = if (saved[KEY_SKIN] == "amber") Skin.Amber else Skin.Paper
    }

    fun select(value: Skin) {
        skin.value = value
        scope.launch { prefs.edit { it[KEY_SKIN] = skin.value.name.lowercase() } }
    }

    fun toggle() {
        dark.value = !dark.value
        scope.launch { prefs.edit { it[KEY_THEME] = if (dark.value) "dark" else "light" } }
    }
}
