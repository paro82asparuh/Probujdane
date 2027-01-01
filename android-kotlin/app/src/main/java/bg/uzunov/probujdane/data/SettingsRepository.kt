package bg.uzunov.probujdane.data

import android.content.Context
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import javax.inject.Inject
import javax.inject.Singleton

private val Context.dataStore by preferencesDataStore(name = "settings")

/** Начин на четене на текстовете. */
object ViewModes {
    const val SCROLL = "scroll"
    const val BOOK = "book"
}

/** Стойностите на настройките в момента (за резервно копие). */
data class SettingsSnapshot(
    val textSize: Int = 18,
    val viewMode: String = ViewModes.SCROLL,
    val twoPage: Boolean = false,
    val bookVolumeKeys: Boolean = true,
)

@Singleton
class SettingsRepository @Inject constructor(@ApplicationContext private val context: Context) {

    private val textSizeKey = intPreferencesKey("text_size")
    private val viewModeKey = stringPreferencesKey("view_mode")
    private val twoPageKey = booleanPreferencesKey("two_page")
    private val bookVolumeKeysKey = booleanPreferencesKey("book_volume_keys")

    val textSize: Flow<Int> = context.dataStore.data.map { it[textSizeKey] ?: 18 }

    /** "scroll" (Превъртане) или "book" (Книга — страница по страница). */
    val viewMode: Flow<String> = context.dataStore.data.map {
        when (it[viewModeKey]) {
            ViewModes.BOOK -> ViewModes.BOOK
            else -> ViewModes.SCROLL
        }
    }

    /** Две страници една до друга (само за широк екран и режим „Книга“). */
    val twoPage: Flow<Boolean> = context.dataStore.data.map { it[twoPageKey] ?: false }

    /**
     * В режим „Книга“ бутоните за звука (Volume Up/Down) прелистват страници,
     * освен когато в момента се възпроизвежда музика/запис. Включено по подразбиране.
     */
    val bookVolumeKeys: Flow<Boolean> = context.dataStore.data.map { it[bookVolumeKeysKey] ?: true }

    suspend fun setTextSize(size: Int) {
        context.dataStore.edit { it[textSizeKey] = size.coerceIn(14, 34) }
    }

    suspend fun setViewMode(mode: String) {
        context.dataStore.edit {
            it[viewModeKey] = if (mode == ViewModes.BOOK) ViewModes.BOOK else ViewModes.SCROLL
        }
    }

    suspend fun setTwoPage(enabled: Boolean) {
        context.dataStore.edit { it[twoPageKey] = enabled }
    }

    suspend fun setBookVolumeKeys(enabled: Boolean) {
        context.dataStore.edit { it[bookVolumeKeysKey] = enabled }
    }

    /** Текущите стойности на всички настройки (за резервно копие). */
    suspend fun snapshot(): SettingsSnapshot {
        val p = context.dataStore.data.first()
        return SettingsSnapshot(
            textSize = p[textSizeKey] ?: 18,
            viewMode = if (p[viewModeKey] == ViewModes.BOOK) ViewModes.BOOK else ViewModes.SCROLL,
            twoPage = p[twoPageKey] ?: false,
            bookVolumeKeys = p[bookVolumeKeysKey] ?: true,
        )
    }

    /** Записва всички настройки от резервно копие. */
    suspend fun restoreSnapshot(snapshot: SettingsSnapshot) {
        context.dataStore.edit {
            it[textSizeKey] = snapshot.textSize.coerceIn(14, 34)
            it[viewModeKey] = if (snapshot.viewMode == ViewModes.BOOK) ViewModes.BOOK else ViewModes.SCROLL
            it[twoPageKey] = snapshot.twoPage
            it[bookVolumeKeysKey] = snapshot.bookVolumeKeys
        }
    }
}
