package bg.uzunov.probujdane.data

import android.database.sqlite.SQLiteDatabase
import bg.uzunov.probujdane.data.db.LegacyDb
import bg.uzunov.probujdane.data.db.int
import bg.uzunov.probujdane.data.db.string
import bg.uzunov.probujdane.data.model.NaukaChapter
import bg.uzunov.probujdane.data.model.SimpleTextItem
import bg.uzunov.probujdane.data.model.ZavetLine
import javax.inject.Inject
import javax.inject.Singleton

/** „Науката и възпитанието“, „Завета на цветните лъчи“, молитви и формули. */
@Singleton
class BookRepository @Inject constructor(private val legacy: LegacyDb) {

    // MARK: - Наука

    fun naukaChapters(): List<NaukaChapter> {
        val db = legacy.book("nauka_vyzpitanie_sqlite.db") ?: return emptyList()
        val sql = """
            SELECT ID, Chapter_Level, Chapter_Title, Chapter_Content, Chapter_Indentation
            FROM table1 ORDER BY CAST(ID AS int)
        """.trimIndent()
        val list = ArrayList<NaukaChapter>()
        db.rawQuery(sql, null).use { c ->
            while (c.moveToNext()) {
                list.add(
                    NaukaChapter(
                        id = c.int("ID"),
                        level = maxOf(1, c.int("Chapter_Level")),
                        title = c.string("Chapter_Title"),
                        content = c.string("Chapter_Content"),
                        indentation = c.string("Chapter_Indentation"),
                    )
                )
            }
        }
        return list
    }

    // MARK: - Завет

    fun zavetLines(): List<ZavetLine> {
        val db = legacy.book("zavet_sqlite.db") ?: return emptyList()
        val sql = """
            SELECT ID, Chapter, Level, Color, Left_Text, Center_Text, Right_Text, Center_Bold
            FROM table1 ORDER BY CAST(ID AS int)
        """.trimIndent()
        return zavetQuery(db, sql)
    }

    /** Главите на Завета: редовете от Level ≤ 1 (след заглавните) — както в Apple. */
    fun zavetChapters(): List<ZavetLine> = zavetLines().filter { it.id >= 7 && it.level <= 1 }

    /** Една глава: от началния ред до следващата глава. */
    fun zavetSection(startId: Int): List<ZavetLine> {
        val all = zavetLines()
        val index = all.indexOfFirst { it.id == startId }
        if (index < 0) return all
        val result = ArrayList<ZavetLine>()
        for (line in all.drop(index)) {
            if (line.id != startId && line.id >= 7 && line.level <= 1) break
            result.add(line)
        }
        return result
    }

    private fun zavetQuery(db: SQLiteDatabase, sql: String): List<ZavetLine> {
        val list = ArrayList<ZavetLine>()
        db.rawQuery(sql, null).use { c ->
            while (c.moveToNext()) {
                list.add(
                    ZavetLine(
                        id = c.int("ID"),
                        chapter = c.string("Chapter"),
                        level = c.int("Level"),
                        colorName = c.string("Color"),
                        left = c.string("Left_Text"),
                        center = c.string("Center_Text"),
                        right = c.string("Right_Text"),
                        centerBold = c.string("Center_Bold") == "1",
                    )
                )
            }
        }
        return list
    }

    // MARK: - Молитви и формули

    fun molitvi(): List<SimpleTextItem> = simpleTexts("molitvi_sqlite.db")

    fun formuli(): List<SimpleTextItem> = simpleTexts("formuli_sqlite.db")

    fun simpleItem(source: String, id: Int): SimpleTextItem? {
        val db = legacy.book(if (source == "molitvi") "molitvi_sqlite.db" else "formuli_sqlite.db") ?: return null
        db.rawQuery("SELECT ID, Title, Text FROM table1 WHERE ID=? LIMIT 1", arrayOf(id.toString())).use { c ->
            if (!c.moveToFirst()) return null
            return SimpleTextItem(c.int("ID"), c.string("Title"), c.string("Text"))
        }
    }

    private fun simpleTexts(dbName: String): List<SimpleTextItem> {
        val db = legacy.book(dbName) ?: return emptyList()
        val list = ArrayList<SimpleTextItem>()
        db.rawQuery("SELECT ID, Title, Text FROM table1 ORDER BY CAST(ID AS int)", null).use { c ->
            while (c.moveToNext()) {
                list.add(SimpleTextItem(c.int("ID"), c.string("Title"), c.string("Text")))
            }
        }
        return list
    }
}
