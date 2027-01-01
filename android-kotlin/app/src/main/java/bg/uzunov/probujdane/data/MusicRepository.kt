package bg.uzunov.probujdane.data

import bg.uzunov.probujdane.data.db.LegacyDb
import bg.uzunov.probujdane.data.db.int
import bg.uzunov.probujdane.data.db.string
import bg.uzunov.probujdane.data.model.Song
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class MusicRepository @Inject constructor(private val legacy: LegacyDb) {

    private val columns = """
        SELECT ID, Title, Text, Type_, Vocal_File_Name, Instrumental_File_Name,
               Vocal_File_Link, Instrumental_File_Link FROM table1
    """.trimIndent()

    fun allSongs(): List<Song> {
        val db = legacy.music() ?: return emptyList()
        return query(db, columns + " ORDER BY CAST(ID AS int)")
    }

    fun songs(): List<Song> {
        val db = legacy.music() ?: return emptyList()
        return query(db, columns + " WHERE Type_='Songs' ORDER BY CAST(ID AS int)")
    }

    fun panevritmia(): List<Song> {
        val db = legacy.music() ?: return emptyList()
        return query(db, columns + " WHERE Type_='Panevrtimia' ORDER BY CAST(ID AS int)")
    }

    fun song(id: Int): Song? {
        val db = legacy.music() ?: return null
        return query(db, columns + " WHERE ID=? LIMIT 1", arrayOf(id.toString())).firstOrNull()
    }

    private fun query(db: android.database.sqlite.SQLiteDatabase, sql: String, args: Array<String>? = null): List<Song> {
        val list = ArrayList<Song>()
        db.rawQuery(sql, args).use { c ->
            while (c.moveToNext()) {
                list.add(
                    Song(
                        id = c.int("ID"),
                        title = c.string("Title"),
                        text = c.string("Text"),
                        type = c.string("Type_"),
                        vocalFile = c.string("Vocal_File_Name"),
                        instrumentalFile = c.string("Instrumental_File_Name"),
                        vocalLink = c.string("Vocal_File_Link"),
                        instrumentalLink = c.string("Instrumental_File_Link"),
                    )
                )
            }
        }
        return list
    }
}
