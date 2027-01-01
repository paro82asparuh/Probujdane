package bg.uzunov.probujdane.ui.import

import android.content.Context
import android.net.Uri
import androidx.documentfile.provider.DocumentFile
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import bg.uzunov.probujdane.data.DataFiles
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import javax.inject.Inject

data class ImportUiState(
    val files: List<Pair<String, Boolean>> = emptyList(),
    val dir: String = "",
    val busy: Boolean = false,
    val message: String? = null,
)

@HiltViewModel
class ImportViewModel @Inject constructor(
    @ApplicationContext private val context: Context,
) : ViewModel() {

    private val _state = MutableStateFlow(ImportUiState())
    val state: StateFlow<ImportUiState> = _state.asStateFlow()

    init {
        refresh()
    }

    fun refresh() {
        _state.update {
            it.copy(
                files = DataFiles.legacyDatabases.map { name -> name to DataFiles.exists(context, name) },
                dir = DataFiles.dataDir(context).absolutePath,
            )
        }
    }

    /** Копира избраните .db файлове от папката (SAF) в папката на приложението. */
    fun importFromTree(treeUri: Uri) {
        viewModelScope.launch {
            _state.update { it.copy(busy = true, message = null) }
            val message = withContext(Dispatchers.IO) {
                try {
                    val tree = DocumentFile.fromTreeUri(context, treeUri)
                        ?: return@withContext "Не мога да отворя избраната папка."
                    val target = DataFiles.dataDir(context).apply { mkdirs() }
                    var copied = 0
                    val missing = ArrayList<String>()
                    for (name in DataFiles.legacyDatabases) {
                        val doc = findFile(tree, name, depth = 0)
                        if (doc == null) {
                            missing.add(name)
                            continue
                        }
                        context.contentResolver.openInputStream(doc.uri)?.use { input ->
                            File(target, name).outputStream().use { output -> input.copyTo(output) }
                        }
                        copied++
                    }
                    buildString {
                        append("Копирани: $copied файла.")
                        if (missing.isNotEmpty()) {
                            append("\nЛипсват: ")
                            append(missing.joinToString(", "))
                        }
                    }
                } catch (e: Exception) {
                    "Грешка при импорт: ${e.message}"
                }
            }
            refresh()
            _state.update { it.copy(busy = false, message = message) }
        }
    }

    /** Търси файл по име в папката и (до 2 нива) в подпапките ѝ. */
    private fun findFile(dir: DocumentFile, name: String, depth: Int): DocumentFile? {
        dir.findFile(name)?.let { if (it.isFile) return it }
        if (depth >= 2) return null
        dir.listFiles().filter { it.isDirectory }.forEach { sub ->
            findFile(sub, name, depth + 1)?.let { return it }
        }
        return null
    }
}
