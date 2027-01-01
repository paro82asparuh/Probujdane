package bg.uzunov.probujdane.data

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.data.model.Playlist
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Потребителски плейлисти в `playlists_sqlite.db` (същата схема като Apple/Android)
 * + вградените два плейлиста за паневритмия.
 */
@Singleton
class PlaylistRepository @Inject constructor(
    @ApplicationContext private val context: Context,
) {

    private var db: SQLiteDatabase? = null

    @Synchronized
    private fun open(): SQLiteDatabase? {
        db?.let { if (it.isOpen) return it }
        return try {
            val file = File(DataFiles.dataDir(context), "playlists_sqlite.db")
            val database = SQLiteDatabase.openOrCreateDatabase(file, null)
            database.execSQL(
                """
                CREATE TABLE IF NOT EXISTS table1 (
                    ID VARCHAR(32000), Name VARCHAR(32000),
                    Songs VARCHAR(32000), PlayType VARCHAR(32000)
                )
                """.trimIndent()
            )
            db = database
            seedDefaults(database)
            database
        } catch (e: Exception) {
            null
        }
    }

    /** Първите два плейлиста са като на Android: Паневритмия (вокал/инструментал). */
    private fun seedDefaults(database: SQLiteDatabase) {
        val count = database.rawQuery("SELECT COUNT(*) FROM table1", null).use { c ->
            if (c.moveToFirst()) c.getInt(0) else 0
        }
        if (count > 0) return
        val songs = (150..170).toList()
        insert(database, 1, "Паневритмия", songs, songs.map { PlayType.Vocal })
        insert(database, 2, "Паневритмия Инструментал", songs, songs.map { PlayType.Instrumental })
    }

    private fun insert(database: SQLiteDatabase, id: Int, name: String, songs: List<Int>, types: List<PlayType>) {
        database.execSQL(
            "INSERT INTO table1 (ID, Name, Songs, PlayType) VALUES (?, ?, ?, ?)",
            arrayOf(id.toString(), name, encodeSongs(songs), encodeTypes(types)),
        )
    }

    fun playlists(): List<Playlist> {
        val database = open() ?: return emptyList()
        val list = ArrayList<Playlist>()
        database.rawQuery("SELECT ID, Name, Songs, PlayType FROM table1 ORDER BY CAST(ID AS int)", null).use { c ->
            while (c.moveToNext()) {
                val songs = decodeSongs(c.getString(2) ?: "")
                list.add(
                    Playlist(
                        id = (c.getString(0) ?: "0").toIntOrNull() ?: 0,
                        name = c.getString(1) ?: "",
                        songs = songs,
                        playTypes = decodeTypes(c.getString(3) ?: "", songs.size),
                    )
                )
            }
        }
        return list
    }

    fun playlist(id: Int): Playlist? = playlists().firstOrNull { it.id == id }

    fun createPlaylist(name: String): Playlist? {
        val database = open() ?: return null
        val clean = name.trim()
        if (clean.isEmpty()) return null
        val maxId = database.rawQuery("SELECT COALESCE(MAX(CAST(ID AS int)), 0) FROM table1", null).use { c ->
            if (c.moveToFirst()) c.getInt(0) else 0
        }
        val nextId = maxId + 1
        insert(database, nextId, clean, emptyList(), emptyList())
        return Playlist(nextId, clean, emptyList(), emptyList())
    }

    fun deletePlaylist(id: Int) {
        val database = open() ?: return
        database.execSQL("DELETE FROM table1 WHERE ID=?", arrayOf(id.toString()))
    }

    fun renamePlaylist(id: Int, name: String) {
        val database = open() ?: return
        val clean = name.trim()
        if (clean.isEmpty()) return
        database.execSQL("UPDATE table1 SET Name=? WHERE ID=?", arrayOf(clean, id.toString()))
    }

    fun addSong(playlistId: Int, songId: Int, playType: PlayType) {
        val playlist = playlist(playlistId) ?: return
        updateSongs(playlistId, playlist.songs + songId, playlist.playTypes + playType)
    }

    fun removeSongAt(playlistId: Int, index: Int) {
        val playlist = playlist(playlistId) ?: return
        if (index !in playlist.songs.indices) return
        val songs = playlist.songs.toMutableList()
        val types = playlist.playTypes.toMutableList()
        songs.removeAt(index)
        if (index < types.size) types.removeAt(index)
        updateSongs(playlistId, songs, types)
    }

    fun updateSongs(playlistId: Int, songs: List<Int>, types: List<PlayType>) {
        val database = open() ?: return
        val normalized = normalizeTypes(types, songs.size)
        database.execSQL(
            "UPDATE table1 SET Songs=?, PlayType=? WHERE ID=?",
            arrayOf(encodeSongs(songs), encodeTypes(normalized), playlistId.toString()),
        )
    }

    /** Замества всички плейлисти (при възстановяване от резервно копие). */
    @Synchronized
    fun replaceAll(playlists: List<Playlist>) {
        val database = open() ?: return
        database.beginTransaction()
        try {
            database.execSQL("DELETE FROM table1")
            playlists.forEach { p ->
                insert(database, p.id, p.name, p.songs, normalizeTypes(p.playTypes, p.songs.size))
            }
            database.setTransactionSuccessful()
        } finally {
            database.endTransaction()
        }
    }

    private fun encodeSongs(songs: List<Int>) = songs.joinToString(" ")

    private fun encodeTypes(types: List<PlayType>) = types.joinToString(" ") { it.id.toString() }

    private fun decodeSongs(raw: String): List<Int> =
        raw.split(Regex("\\s+")).filter { it.isNotBlank() }.mapNotNull { it.toIntOrNull() }

    private fun decodeTypes(raw: String, count: Int): List<PlayType> {
        val result = raw.split(Regex("\\s+")).filter { it.isNotBlank() }
            .mapNotNull { it.toIntOrNull() }
            .map { PlayType.of(it) }
            .toMutableList()
        while (result.size < count) result.add(PlayType.Vocal)
        return if (result.size > count) result.take(count) else result
    }

    private fun normalizeTypes(types: List<PlayType>, count: Int): List<PlayType> {
        val result = types.toMutableList()
        while (result.size < count) result.add(PlayType.Vocal)
        return if (result.size > count) result.take(count) else result
    }
}
