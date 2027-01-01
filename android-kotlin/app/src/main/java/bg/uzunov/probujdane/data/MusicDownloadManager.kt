package bg.uzunov.probujdane.data

import android.content.Context
import bg.uzunov.probujdane.data.model.Song
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import javax.inject.Inject
import javax.inject.Singleton

data class DownloadState(
    val running: Boolean = false,
    val total: Int = 0,
    val completed: Int = 0,
    val failed: Int = 0,
    val currentTitle: String = "",
    val finished: Boolean = false,
    val cancelled: Boolean = false,
    val lastError: String? = null,
) {
    val fraction: Float get() = if (total > 0) completed.toFloat() / total else 0f
}

/** Масово сваляне на липсващите mp3 файлове от линковете в `music_sqlite.db` (като iOS). */
@Singleton
class MusicDownloadManager @Inject constructor(
    @ApplicationContext private val context: Context,
    private val music: MusicRepository,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var job: Job? = null

    private val _state = MutableStateFlow(DownloadState())
    val state: StateFlow<DownloadState> = _state.asStateFlow()

    data class Pending(val title: String, val dest: File, val link: String)

    /** Всички файлове, които имат линк, но още не са на диска. */
    fun pending(): List<Pending> {
        val dir = DataFiles.dataDir(context)
        val seen = HashSet<String>()
        val result = ArrayList<Pending>()
        for (song in music.allSongs()) {
            add(dir, seen, result, song, song.vocalFile, song.vocalLink)
            add(dir, seen, result, song, song.instrumentalFile, song.instrumentalLink)
        }
        return result
    }

    private fun add(
        dir: File,
        seen: MutableSet<String>,
        result: MutableList<Pending>,
        song: Song,
        file: String,
        link: String,
    ) {
        if (file.isBlank() || link.isBlank()) return
        val dest = File(dir, "${song.folder}/$file")
        if (!seen.add(dest.absolutePath)) return
        if (dest.exists()) return
        result.add(Pending(song.title, dest, link))
    }

    fun pendingCount(): Int = pending().size

    fun start() {
        if (_state.value.running) return
        val items = pending()
        if (items.isEmpty()) {
            _state.update {
                it.copy(total = 0, completed = 0, failed = 0, finished = true, cancelled = false)
            }
            return
        }
        _state.update {
            it.copy(
                running = true,
                total = items.size,
                completed = 0,
                failed = 0,
                currentTitle = "",
                finished = false,
                cancelled = false,
                lastError = null,
            )
        }
        job = scope.launch {
            var lastError: String? = null
            for (item in items) {
                if (!isActive) break
                _state.update { it.copy(currentTitle = item.title) }
                val ok = runCatching { download(item.link, item.dest) }.isSuccess
                _state.update {
                    it.copy(
                        completed = it.completed + 1,
                        failed = it.failed + if (ok) 0 else 1,
                        lastError = if (ok) it.lastError else lastError,
                    )
                }
                if (!ok) lastError = "някои файлове не се свалиха"
            }
            val cancelled = !isActive || job?.isCancelled == true
            _state.update {
                it.copy(
                    running = false,
                    finished = true,
                    cancelled = cancelled,
                    currentTitle = "",
                    lastError = lastError,
                )
            }
        }
    }

    fun cancel() {
        job?.cancel()
        job = null
        _state.update { it.copy(running = false, cancelled = true, currentTitle = "") }
    }

    private fun download(link: String, dest: File): Boolean {
        dest.parentFile?.mkdirs()
        val temp = File(dest.parentFile, dest.name + ".part")
        val url = URL(link)
        var connection: HttpURLConnection? = null
        try {
            connection = (url.openConnection() as HttpURLConnection).apply {
                connectTimeout = 20_000
                readTimeout = 30_000
                instanceFollowRedirects = true
            }
            val code = connection.responseCode
            if (code !in 200..299) return false
            connection.inputStream.use { input ->
                temp.outputStream().use { output -> input.copyTo(output) }
            }
            if (temp.length() <= 0L) {
                temp.delete()
                return false
            }
            if (dest.exists()) dest.delete()
            return temp.renameTo(dest)
        } catch (e: Exception) {
            temp.delete()
            return false
        } finally {
            connection?.disconnect()
        }
    }
}
