package bg.uzunov.probujdane.ui.settings

import android.content.Context
import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import bg.uzunov.probujdane.data.BackupData
import bg.uzunov.probujdane.data.BackupInspection
import bg.uzunov.probujdane.data.BackupManager
import bg.uzunov.probujdane.data.BackupOutcome
import bg.uzunov.probujdane.data.DataFiles
import bg.uzunov.probujdane.data.SettingsRepository
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import javax.inject.Inject

/** Състояние на секцията „Резервно копие“. */
data class BackupUiState(
    val busy: Boolean = false,
    /** Последно съобщение (показва се и като toast, и на екрана). */
    val message: String? = null,
    /** Избрано копие, чакащо потвърждение за възстановяване. */
    val pending: BackupData? = null,
    /** Описание на съдържанието на чакащото копие. */
    val pendingSummary: String = "",
)

@HiltViewModel
class SettingsViewModel @Inject constructor(
    @ApplicationContext private val context: Context,
    private val repository: SettingsRepository,
    private val backups: BackupManager,
) : ViewModel() {

    val textSize: StateFlow<Int> = repository.textSize
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 18)

    val viewMode: StateFlow<String> = repository.viewMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), "scroll")

    val twoPage: StateFlow<Boolean> = repository.twoPage
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    val bookVolumeKeys: StateFlow<Boolean> = repository.bookVolumeKeys
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), true)

    /** „Версия“ за екрана „За приложението“: versionName (versionCode). */
    val appVersion: String = runCatching {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val code = if (android.os.Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        "${info.versionName} ($code)"
    }.getOrDefault("")

    private val _dataSize = MutableStateFlow("…")
    val dataSize: StateFlow<String> = _dataSize.asStateFlow()

    private val _backup = MutableStateFlow(BackupUiState())
    val backup: StateFlow<BackupUiState> = _backup.asStateFlow()

    init {
        refresh()
    }

    fun refresh() {
        viewModelScope.launch {
            val size = withContext(Dispatchers.IO) {
                runCatching { directorySize(DataFiles.dataDir(context)) }.getOrDefault(0L)
            }
            _dataSize.value = formatBytes(size)
        }
    }

    fun setTextSize(size: Int) {
        viewModelScope.launch { repository.setTextSize(size) }
    }

    fun setViewMode(mode: String) {
        viewModelScope.launch { repository.setViewMode(mode) }
    }

    fun setTwoPage(enabled: Boolean) {
        viewModelScope.launch { repository.setTwoPage(enabled) }
    }

    fun setBookVolumeKeys(enabled: Boolean) {
        viewModelScope.launch { repository.setBookVolumeKeys(enabled) }
    }

    // --- Резервно копие ---

    /** Записва резервно копие в избрания от системния избор файл (устройството или Google Drive). */
    fun createBackup(uri: Uri) {
        viewModelScope.launch {
            _backup.update { it.copy(busy = true, message = null) }
            val message = when (val outcome = backups.createBackup(uri)) {
                is BackupOutcome.Saved -> "Готово. Размер на копието: ${formatMegabytes(outcome.bytes)}"
                is BackupOutcome.Error -> "Грешка при резервното копие: ${outcome.message}"
            }
            _backup.update { it.copy(busy = false, message = message) }
        }
    }

    /** Прочита и провери избрания файл; ако е валиден — иска потвърждение. */
    fun prepareRestore(uri: Uri) {
        viewModelScope.launch {
            _backup.update { it.copy(busy = true, message = null) }
            when (val result = backups.inspect(uri)) {
                is BackupInspection.Invalid -> _backup.update {
                    it.copy(busy = false, message = result.message)
                }
                is BackupInspection.Valid -> {
                    val d = result.data
                    val summary = buildString {
                        append(
                            "В копието: ${d.favorites.size} любими, ${d.notes.size} бележки, " +
                                "${d.highlights.size} маркера, ${d.playlists.size} плейлиста."
                        )
                        val date = result.manifest.createdAt
                        if (date.isNotBlank()) {
                            append("\nНаправено на: ${date.take(16).replace('T', ' ')}")
                        }
                        val version = result.manifest.appVersion
                        if (version.isNotBlank()) append("\nВерсия: $version")
                    }
                    _backup.update {
                        it.copy(busy = false, pending = d, pendingSummary = summary)
                    }
                }
            }
        }
    }

    /** Потвърдено възстановяване: замества текущите данни и настройки. */
    fun confirmRestore() {
        val data = _backup.value.pending ?: return
        viewModelScope.launch {
            _backup.update { it.copy(busy = true, pending = null) }
            val message = runCatching {
                backups.restore(data)
                "Готово. Данните са възстановени."
            }.getOrElse { e ->
                "Грешка при възстановяване: ${e.message ?: "неизвестна"}"
            }
            _backup.update { it.copy(busy = false, message = message) }
            refresh()
        }
    }

    fun cancelRestore() {
        _backup.update { it.copy(pending = null) }
    }

    fun clearMessage() {
        _backup.update { it.copy(message = null) }
    }

    private fun directorySize(dir: File): Long {
        if (!dir.exists()) return 0L
        var total = 0L
        dir.walkTopDown().forEach { if (it.isFile) total += it.length() }
        return total
    }

    private fun formatBytes(bytes: Long): String {
        val gb = bytes / (1024.0 * 1024.0 * 1024.0)
        if (gb >= 1) return "%.1f GB".format(gb)
        val mb = bytes / (1024.0 * 1024.0)
        return "%.0f MB".format(mb)
    }

    private fun formatMegabytes(bytes: Long): String = "%.2f МБ".format(bytes / (1024.0 * 1024.0))
}
