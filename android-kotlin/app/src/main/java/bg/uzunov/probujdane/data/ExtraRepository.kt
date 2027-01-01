package bg.uzunov.probujdane.data

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import bg.uzunov.probujdane.data.db.LegacyDb
import bg.uzunov.probujdane.data.db.dbl
import bg.uzunov.probujdane.data.db.int
import bg.uzunov.probujdane.data.db.string
import bg.uzunov.probujdane.data.model.AudioLink
import bg.uzunov.probujdane.data.model.BibleBook
import bg.uzunov.probujdane.data.model.ExtraCollection
import bg.uzunov.probujdane.data.model.ExtraItem
import bg.uzunov.probujdane.data.model.ExtraMedia
import bg.uzunov.probujdane.data.model.ExtraText
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import javax.inject.Inject
import javax.inject.Singleton

/** Допълнителната база `beinsabg_extra.db`: колекции, текстове, медия, стар правопис, записи. */
@Singleton
class ExtraRepository @Inject constructor(
    private val legacy: LegacyDb,
    @ApplicationContext private val context: Context,
) {

    // MARK: - Колекции

    fun collections(): List<ExtraCollection> {
        val db = legacy.extra() ?: return emptyList()
        val list = ArrayList<ExtraCollection>()
        db.rawQuery("SELECT id, title, items_count FROM collections ORDER BY rowid", null).use { c ->
            while (c.moveToNext()) {
                list.add(ExtraCollection(c.string("id"), c.string("title"), c.int("items_count")))
            }
        }
        return list
    }

    // MARK: - Елементи

    fun items(collection: String): List<ExtraItem> {
        val db = legacy.extra() ?: return emptyList()
        val sql = """
            SELECT id, collection, source_id, title, subtitle, ord
            FROM items WHERE collection=? ORDER BY ord, source_id
        """.trimIndent()
        return queryItems(db, sql, arrayOf(collection))
    }

    fun item(id: Int): ExtraItem? {
        val db = legacy.extra() ?: return null
        val sql = "SELECT id, collection, source_id, title, subtitle, ord FROM items WHERE id=? LIMIT 1"
        return queryItems(db, sql, arrayOf(id.toString())).firstOrNull()
    }

    private fun queryItems(db: SQLiteDatabase, sql: String, args: Array<String>?): List<ExtraItem> {
        val list = ArrayList<ExtraItem>()
        db.rawQuery(sql, args).use { c ->
            while (c.moveToNext()) {
                list.add(
                    ExtraItem(
                        id = c.int("id"),
                        collection = c.string("collection"),
                        sourceId = c.string("source_id"),
                        title = c.string("title"),
                        subtitle = c.string("subtitle"),
                        ord = c.int("ord"),
                    )
                )
            }
        }
        return list
    }

    // MARK: - Текстове и медия

    fun texts(itemId: Int): List<ExtraText> {
        val db = legacy.extra() ?: return emptyList()
        val list = ArrayList<ExtraText>()
        db.rawQuery(
            "SELECT variant_no, heading, body FROM texts WHERE item_id=? ORDER BY variant_no",
            arrayOf(itemId.toString()),
        ).use { c ->
            while (c.moveToNext()) {
                list.add(ExtraText(c.int("variant_no"), c.string("heading"), c.string("body")))
            }
        }
        return list
    }

    fun media(itemId: Int): List<ExtraMedia> {
        val db = legacy.extra() ?: return emptyList()
        val list = ArrayList<ExtraMedia>()
        db.rawQuery("SELECT path, bytes FROM media WHERE item_id=? ORDER BY id", arrayOf(itemId.toString())).use { c ->
            while (c.moveToNext()) {
                list.add(ExtraMedia(c.string("path"), c.int("bytes")))
            }
        }
        return list
    }

    /** Файл от медията на колекциите (`beinsabg_extra_media/<path>`), ако съществува. */
    fun mediaFile(path: String): File? {
        if (path.isBlank()) return null
        val dir = File(DataFiles.dataDir(context), "beinsabg_extra_media")
        val file = File(dir, path)
        return if (file.exists()) file else null
    }

    /** Ноти (PDF) към песен по ID от `music_sqlite.db`. */
    fun notesMediaPath(songId: Int): String? {
        val db = legacy.extra() ?: return null
        val sql = """
            SELECT m.path FROM song_notes sn
            JOIN items i ON i.collection='noti' AND i.source_id = sn.noti_source_id
            JOIN media m ON m.item_id = i.id
            WHERE sn.song_id=? AND lower(m.path) LIKE '%.pdf'
            LIMIT 1
        """.trimIndent()
        db.rawQuery(sql, arrayOf(songId.toString())).use { c ->
            return if (c.moveToFirst()) c.getString(0) else null
        }
    }

    /** Песни, за които има ноти, но няма аудио (няма запис в `song_notes`). */
    fun notesOnlyItems(): List<ExtraItem> {
        val db = legacy.extra() ?: return emptyList()
        val sql = """
            SELECT id, collection, source_id, title, subtitle, ord
            FROM items
            WHERE collection='noti'
              AND source_id NOT IN (SELECT noti_source_id FROM song_notes)
            ORDER BY ord, source_id
        """.trimIndent()
        return queryItems(db, sql, null)
    }

    // MARK: - Библията на Учителя: съдържание

    fun bibleToc(): List<BibleBook> {
        val db = legacy.extra() ?: return emptyList()
        val list = ArrayList<BibleBook>()
        db.rawQuery("SELECT id, section, title, page, item_id FROM bible_toc ORDER BY ordinal", null).use { c ->
            while (c.moveToNext()) {
                list.add(
                    BibleBook(
                        id = c.string("id"),
                        section = c.string("section"),
                        title = c.string("title"),
                        page = c.int("page"),
                        itemId = c.int("item_id"),
                    )
                )
            }
        }
        return list
    }

    // MARK: - Търсене (FTS5)

    data class ExtraHit(val item: ExtraItem, val body: String)

    fun search(query: String, limit: Int = 50): List<ExtraHit> {
        val db = legacy.extra() ?: return emptyList()
        val q = query.trim()
        if (q.isEmpty()) return emptyList()
        val escaped = q.replace("\"", "")
        val sql = """
            SELECT i.id, i.collection, i.source_id, i.title, i.subtitle, i.ord, t.body
            FROM search_fts f
            JOIN texts t ON t.id = f.rowid
            JOIN items i ON i.id = t.item_id
            WHERE search_fts MATCH ?
            ORDER BY i.collection, i.ord
            LIMIT $limit
        """.trimIndent()
        val hits = ArrayList<ExtraHit>()
        db.rawQuery(sql, arrayOf("\"$escaped\"")).use { c ->
            while (c.moveToNext()) {
                hits.add(
                    ExtraHit(
                        item = ExtraItem(
                            id = c.int("id"),
                            collection = c.string("collection"),
                            sourceId = c.string("source_id"),
                            title = c.string("title"),
                            subtitle = c.string("subtitle"),
                            ord = c.int("ord"),
                        ),
                        body = c.getString(6) ?: "",
                    )
                )
            }
        }
        return hits
    }

    // MARK: - Стар правопис като версия на беседа

    /**
     * Текстът на беседа в стар правопис (или null).
     *
     * В експорта колоните на `beseda_alt` са разменени, а датите са по стар стил
     * (13 дни разлика) — затова първо търсим точно, после по линка без датата.
     */
    fun starTextForBeseda(besedaRef: String): String? {
        val db = legacy.extra() ?: return null
        val sourceId = starSourceId(besedaRef) ?: return null
        val sql = """
            SELECT COALESCE(t.body, '') AS body FROM texts t
            JOIN items i ON i.id = t.item_id
            WHERE i.collection = 'star_pravopis' AND i.source_id = ?
            ORDER BY t.variant_no LIMIT 1
        """.trimIndent()
        db.rawQuery(sql, arrayOf(sourceId)).use { c ->
            return if (c.moveToFirst() && c.getString(0).isNotBlank()) c.getString(0) else null
        }
    }

    private fun starSourceId(besedaRef: String): String? {
        val db = legacy.extra() ?: return null
        val link = besedaRef.substringBefore('|')
        var found: String? = null

        db.rawQuery("SELECT star_source_id FROM beseda_alt WHERE beseda_ref=? LIMIT 1", arrayOf(besedaRef)).use { c ->
            if (c.moveToFirst()) found = c.getString(0)
        }
        if (found == null) {
            db.rawQuery("SELECT beseda_ref FROM beseda_alt WHERE star_source_id=? LIMIT 1", arrayOf(besedaRef)).use { c ->
                if (c.moveToFirst()) found = c.getString(0)
            }
        }
        if (found == null && link.isNotEmpty()) {
            db.rawQuery(
                "SELECT beseda_ref FROM beseda_alt WHERE star_source_id LIKE ? LIMIT 1",
                arrayOf("$link|%"),
            ).use { c ->
                if (c.moveToFirst()) found = c.getString(0)
            }
        }
        val value = found ?: return null
        if (!value.contains('|')) return value

        db.rawQuery("SELECT beseda_ref FROM beseda_alt WHERE star_source_id=? LIMIT 1", arrayOf(value)).use { c ->
            return if (c.moveToFirst()) c.getString(0) else null
        }
    }

    /** Записите в SoundCloud за беседа по нейния линк (`…beseda.php?id=123`). */
    fun besedaAudio(link: String): List<AudioLink> {
        val db = legacy.extra() ?: return emptyList()
        val id = besedaIdFromLink(link) ?: return emptyList()
        val sql = "SELECT url, COALESCE(label,'') AS label, duration FROM beseda_audio WHERE beseda_id=? ORDER BY id"
        val list = ArrayList<AudioLink>()
        db.rawQuery(sql, arrayOf(id.toString())).use { c ->
            while (c.moveToNext()) {
                list.add(AudioLink(c.getString(0), c.getString(1), c.dbl("duration")))
            }
        }
        return list
    }

    companion object {
        fun besedaIdFromLink(link: String): Int? {
            val i = link.indexOf("id=", ignoreCase = true)
            if (i < 0) return null
            val digits = link.substring(i + 3).takeWhile { it.isDigit() }
            return digits.toIntOrNull()
        }
    }
}
