package bg.uzunov.probujdane.data

import android.content.Context
import android.net.Uri
import androidx.core.content.pm.PackageInfoCompat
import androidx.room.withTransaction
import bg.uzunov.probujdane.data.db.FavoriteEntity
import bg.uzunov.probujdane.data.db.HighlightEntity
import bg.uzunov.probujdane.data.db.NoteEntity
import bg.uzunov.probujdane.data.db.UserDatabase
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.data.model.Playlist
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.BufferedOutputStream
import java.io.File
import java.io.FilterOutputStream
import java.io.OutputStream
import java.time.OffsetDateTime
import java.time.format.DateTimeFormatter
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import javax.inject.Inject
import javax.inject.Singleton

/** Формат на резервното копие (zip архив). */
object BackupFormat {
    const val FORMAT = "probujdane-backup"
    const val VERSION = 1
    const val MANIFEST_ENTRY = "manifest.json"
    const val DATA_ENTRY = "data.json"
    /** Защита от прекомерно големи записи (zip бомба). */
    const val MAX_ENTRY_BYTES = 32L * 1024 * 1024

    // Сурови копия на потребителските файлове (за ръчно възстановяване).
    const val RAW_ROOM_DB = "files/userdata_sqlite.db"
    const val RAW_PLAYLISTS_DB = "files/playlists_sqlite.db"
    const val RAW_SETTINGS = "files/datastore/settings.preferences_pb"
}

@Serializable
data class BackupManifest(
    val format: String = BackupFormat.FORMAT,
    val formatVersion: Int = BackupFormat.VERSION,
    val appVersion: String = "",
    val versionCode: Int = 0,
    val createdAt: String = "",
    val counts: BackupCounts = BackupCounts(),
    val contents: List<String> = emptyList(),
)

@Serializable
data class BackupCounts(
    val favorites: Int = 0,
    val notes: Int = 0,
    val highlights: Int = 0,
    val playlists: Int = 0,
)

@Serializable
data class BackupFavorite(
    val kind: String,
    val ref: String,
    val title: String = "",
    val subtitle: String = "",
    val createdAt: Double = 0.0,
)

@Serializable
data class BackupNote(
    val id: Long = 0,
    val kind: String,
    val ref: String,
    val title: String = "",
    val body: String = "",
    val createdAt: Double = 0.0,
    val updatedAt: Double = 0.0,
)

@Serializable
data class BackupHighlight(
    val id: Long = 0,
    val kind: String,
    val ref: String,
    val title: String = "",
    val block: Int = 0,
    val start: Int = 0,
    val length: Int = 0,
    val text: String = "",
    val color: String = "",
    val note: String = "",
    val createdAt: Double = 0.0,
    val updatedAt: Double = 0.0,
)

@Serializable
data class BackupPlaylist(
    val id: Int,
    val name: String = "",
    val songs: List<Int> = emptyList(),
    val playTypes: List<Int> = emptyList(),
)

@Serializable
data class BackupSettings(
    val textSize: Int = 18,
    val viewMode: String = ViewModes.SCROLL,
    val twoPage: Boolean = false,
    val bookVolumeKeys: Boolean = true,
)

@Serializable
data class BackupData(
    val favorites: List<BackupFavorite> = emptyList(),
    val notes: List<BackupNote> = emptyList(),
    val highlights: List<BackupHighlight> = emptyList(),
    val playlists: List<BackupPlaylist> = emptyList(),
    val settings: BackupSettings = BackupSettings(),
)

sealed class BackupOutcome {
    data class Saved(val bytes: Long) : BackupOutcome()
    data class Error(val message: String) : BackupOutcome()
}

sealed class BackupInspection {
    data class Valid(
        val manifest: BackupManifest,
        val data: BackupData,
        val bytes: Long,
    ) : BackupInspection()

    data class Invalid(val message: String) : BackupInspection()
}

/**
 * Резервно копие и възстановяване на потребителските данни и настройки във файл (zip):
 * любими, бележки, маркери (Room `userdata_sqlite.db`), плейлисти (`playlists_sqlite.db`)
 * и настройки (DataStore `settings`). Без вградените бази, музиката и картинките.
 *
 * В архива:
 *  - `manifest.json` — формат, версия, дата, бройки
 *  - `data.json`     — данните в четив вид (от него се възстановява в приложението)
 *  - `files/…`       — сурови копия на файловете с потребителските данни (за всеки случай)
 */
@Singleton
class BackupManager @Inject constructor(
    @ApplicationContext private val context: Context,
    private val db: UserDatabase,
    private val playlists: PlaylistRepository,
    private val settings: SettingsRepository,
) {

    private val json = Json {
        prettyPrint = true
        encodeDefaults = true
        ignoreUnknownKeys = true
    }

    // --- Създаване ---

    suspend fun createBackup(uri: Uri): BackupOutcome = withContext(Dispatchers.IO) {
        try {
            checkpointRoom()
            val data = snapshot()
            val manifest = manifestFor(data)
            val out = context.contentResolver.openOutputStream(uri, "w")
                ?: return@withContext BackupOutcome.Error("Не мога да отворя файла за запис.")
            val counting = CountingOutputStream(BufferedOutputStream(out, 64 * 1024))
            ZipOutputStream(counting).use { zip ->
                zip.writeText(BackupFormat.MANIFEST_ENTRY, json.encodeToString(manifest))
                zip.writeText(BackupFormat.DATA_ENTRY, json.encodeToString(data))
                // Сурови копия: полезни, ако някога се наложи ръчно възстановяване.
                zip.copyFile(BackupFormat.RAW_ROOM_DB, context.getDatabasePath("userdata_sqlite.db"))
                zip.copyFile(BackupFormat.RAW_PLAYLISTS_DB, File(DataFiles.dataDir(context), "playlists_sqlite.db"))
                zip.copyFile(BackupFormat.RAW_SETTINGS, File(context.filesDir, "datastore/settings.preferences_pb"))
            }
            BackupOutcome.Saved(counting.count)
        } catch (e: Exception) {
            BackupOutcome.Error(e.message ?: "неизвестна грешка")
        }
    }

    /** Записва WAL съдържанието в основния файл, за да е цялостно копието на базата. */
    private fun checkpointRoom() {
        runCatching {
            db.openHelper.writableDatabase.query("PRAGMA wal_checkpoint(TRUNCATE)").use { it.moveToFirst() }
        }
    }

    private suspend fun snapshot(): BackupData {
        val dao = db.userDao()
        return BackupData(
            favorites = dao.allFavorites().map {
                BackupFavorite(it.kind, it.ref, it.title, it.subtitle, it.createdAt)
            },
            notes = dao.allNotes().map {
                BackupNote(it.id, it.kind, it.ref, it.title, it.body, it.createdAt, it.updatedAt)
            },
            highlights = dao.allHighlightsNow().map {
                BackupHighlight(
                    it.id, it.kind, it.ref, it.title, it.block, it.start, it.length,
                    it.text, it.color, it.note, it.createdAt, it.updatedAt,
                )
            },
            playlists = playlists.playlists().map { p ->
                BackupPlaylist(p.id, p.name, p.songs, p.playTypes.map { it.id })
            },
            settings = settings.snapshot().let {
                BackupSettings(it.textSize, it.viewMode, it.twoPage, it.bookVolumeKeys)
            },
        )
    }

    private fun manifestFor(data: BackupData): BackupManifest {
        val info = runCatching {
            context.packageManager.getPackageInfo(context.packageName, 0)
        }.getOrNull()
        return BackupManifest(
            format = BackupFormat.FORMAT,
            formatVersion = BackupFormat.VERSION,
            appVersion = info?.versionName ?: "",
            versionCode = info?.let { PackageInfoCompat.getLongVersionCode(it).toInt() } ?: 0,
            createdAt = OffsetDateTime.now().format(DateTimeFormatter.ISO_OFFSET_DATE_TIME),
            counts = BackupCounts(
                favorites = data.favorites.size,
                notes = data.notes.size,
                highlights = data.highlights.size,
                playlists = data.playlists.size,
            ),
            contents = listOf(
                BackupFormat.MANIFEST_ENTRY,
                BackupFormat.DATA_ENTRY,
                BackupFormat.RAW_ROOM_DB,
                BackupFormat.RAW_PLAYLISTS_DB,
                BackupFormat.RAW_SETTINGS,
            ),
        )
    }

    // --- Четене и проверка (преди потвърждение) ---

    suspend fun inspect(uri: Uri): BackupInspection = withContext(Dispatchers.IO) {
        try {
            val entries = readEntries(uri)
            val manifestBytes = entries.bytes[BackupFormat.MANIFEST_ENTRY]
                ?: return@withContext BackupInspection.Invalid("Това не е резервно копие на „Пробуждане“.")
            val manifest = runCatching {
                json.decodeFromString<BackupManifest>(manifestBytes.decodeToString())
            }.getOrNull()
                ?: return@withContext BackupInspection.Invalid("Файлът е повреден (описание на копието).")
            if (manifest.format != BackupFormat.FORMAT) {
                return@withContext BackupInspection.Invalid("Това не е резервно копие на „Пробуждане“.")
            }
            if (manifest.formatVersion > BackupFormat.VERSION) {
                return@withContext BackupInspection.Invalid(
                    "Копието е направено с по-нова версия на приложението. Обновете приложението и опитайте пак."
                )
            }
            val dataBytes = entries.bytes[BackupFormat.DATA_ENTRY]
                ?: return@withContext BackupInspection.Invalid("Копието не съдържа данни.")
            val data = runCatching {
                json.decodeFromString<BackupData>(dataBytes.decodeToString())
            }.getOrNull()
                ?: return@withContext BackupInspection.Invalid("Файлът е повреден (данните не могат да се прочетат).")
            BackupInspection.Valid(manifest, data, entries.totalBytes)
        } catch (e: Exception) {
            BackupInspection.Invalid("Не мога да прочета файла: ${e.message ?: "грешка"}")
        }
    }

    private class EntryBytes(val bytes: Map<String, ByteArray>, val totalBytes: Long)

    private fun readEntries(uri: Uri): EntryBytes {
        val bytes = HashMap<String, ByteArray>()
        var total = 0L
        context.contentResolver.openInputStream(uri)?.use { input ->
            ZipInputStream(input).use { zip ->
                var entry = zip.nextEntry
                while (entry != null) {
                    val name = entry.name
                    if (!entry.isDirectory && (name == BackupFormat.MANIFEST_ENTRY || name == BackupFormat.DATA_ENTRY)) {
                        bytes[name] = zip.readBounded(BackupFormat.MAX_ENTRY_BYTES)
                        total += bytes[name]!!.size
                    }
                    zip.closeEntry()
                    entry = zip.nextEntry
                }
            }
        } ?: throw java.io.IOException("файлът не може да се отвори")
        return EntryBytes(bytes, total)
    }

    private fun ZipInputStream.readBounded(max: Long): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val buf = ByteArray(1 shl 16)
        while (true) {
            val n = read(buf)
            if (n < 0) break
            out.write(buf, 0, n)
            if (out.size() > max) throw java.io.IOException("записът в архива е твърде голям")
        }
        return out.toByteArray()
    }

    // --- Възстановяване ---

    suspend fun restore(data: BackupData) = withContext(Dispatchers.IO) {
        val dao = db.userDao()
        db.withTransaction {
            dao.clearHighlights()
            dao.clearNotes()
            dao.clearFavorites()
            dao.insertFavorites(
                data.favorites.map { FavoriteEntity(it.kind, it.ref, it.title, it.subtitle, it.createdAt) }
            )
            dao.insertNotes(
                data.notes.map {
                    NoteEntity(it.id, it.kind, it.ref, it.title, it.body, it.createdAt, it.updatedAt)
                }
            )
            dao.insertHighlights(
                data.highlights.map {
                    HighlightEntity(
                        it.id, it.kind, it.ref, it.title, it.block, it.start, it.length,
                        it.text, it.color, it.note, it.createdAt, it.updatedAt,
                    )
                }
            )
        }
        playlists.replaceAll(
            data.playlists.map { p ->
                Playlist(
                    id = p.id,
                    name = p.name,
                    songs = p.songs,
                    playTypes = p.songs.indices.map { i -> PlayType.of(p.playTypes.getOrElse(i) { 1 }) },
                )
            }
        )
        settings.restoreSnapshot(
            SettingsSnapshot(
                textSize = data.settings.textSize,
                viewMode = data.settings.viewMode,
                twoPage = data.settings.twoPage,
                bookVolumeKeys = data.settings.bookVolumeKeys,
            )
        )
    }
}

private class CountingOutputStream(out: OutputStream) : FilterOutputStream(out) {
    var count: Long = 0L
        private set

    override fun write(b: Int) {
        out.write(b)
        count++
    }

    override fun write(b: ByteArray, off: Int, len: Int) {
        out.write(b, off, len)
        count += len
    }
}

private fun ZipOutputStream.writeText(name: String, text: String) {
    putNextEntry(ZipEntry(name))
    write(text.toByteArray(Charsets.UTF_8))
    closeEntry()
}

private fun ZipOutputStream.copyFile(entryName: String, file: File) {
    if (!file.isFile || !file.canRead()) return
    putNextEntry(ZipEntry(entryName))
    file.inputStream().buffered(1 shl 16).use { input -> input.copyTo(this) }
    closeEntry()
}
