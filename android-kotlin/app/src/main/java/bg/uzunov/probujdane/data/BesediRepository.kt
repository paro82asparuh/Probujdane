package bg.uzunov.probujdane.data

import bg.uzunov.probujdane.data.db.LegacyDb
import bg.uzunov.probujdane.data.db.int
import bg.uzunov.probujdane.data.db.string
import bg.uzunov.probujdane.data.model.BesedaBlock
import bg.uzunov.probujdane.data.model.BesedaDetail
import bg.uzunov.probujdane.data.model.BesedaSummary
import bg.uzunov.probujdane.data.model.BesediType
import bg.uzunov.probujdane.data.model.SearchHit
import bg.uzunov.probujdane.data.model.SearchMode
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class BesediRepository @Inject constructor(private val legacy: LegacyDb) {

    private fun args(type: BesediType) = arrayOf(type.dbType, type.dbType, type.dbType, type.dbType)

    fun count(type: BesediType): Int {
        val sql = """
            SELECT COUNT(*) FROM table1
            WHERE Variant='1' AND (Type_1=? OR Type_2=? OR Type_3=? OR Type_4=?)
        """.trimIndent()
        legacy.besedi().rawQuery(sql, args(type)).use { c ->
            return if (c.moveToFirst()) c.getInt(0) else 0
        }
    }

    /** Страница от списъка на беседите от даден тип, подредени по дата. */
    fun list(type: BesediType, limit: Int, offset: Int): List<BesedaSummary> {
        val sql = """
            SELECT Link, Name, Day_of_Month, Month_, Year_ FROM table1
            WHERE Variant='1' AND (Type_1=? OR Type_2=? OR Type_3=? OR Type_4=?)
            ORDER BY CAST(Year_ AS int), CAST(Month_ AS int), CAST(Day_of_Month AS int)
            LIMIT ? OFFSET ?
        """.trimIndent()
        val queryArgs = args(type) + arrayOf(limit.toString(), offset.toString())
        val result = ArrayList<BesedaSummary>()
        legacy.besedi().rawQuery(sql, queryArgs).use { c ->
            while (c.moveToNext()) {
                result.add(
                    BesedaSummary(
                        link = c.string("Link"),
                        name = c.string("Name"),
                        day = c.int("Day_of_Month"),
                        month = c.int("Month_"),
                        year = c.int("Year_"),
                    )
                )
            }
        }
        return result
    }

    /** Беседи от даден тип, филтрирани по id от линка (за „Великата майка“ и подобни цикли). */
    fun listByIds(type: BesediType, ids: List<Int>): List<BesedaSummary> {
        if (ids.isEmpty()) return emptyList()
        return list(type, 5000, 0).filter { summary ->
            val linkId = summary.link.substringAfter("id=", "").takeWhile { it.isDigit() }.toIntOrNull()
            linkId != null && ids.contains(linkId)
        }
    }

    /** Пълна беседа: блокове текст + имена на картинки (Text1, Image1/Text2, …). */
    fun detail(summary: BesedaSummary, variant: Int = 1): BesedaDetail? {
        val sql = """
            SELECT * FROM table1
            WHERE Link=? AND Year_=? AND Month_=? AND Day_of_Month=? AND Variant=?
            LIMIT 1
        """.trimIndent()
        val queryArgs = arrayOf(
            summary.link, summary.year.toString(), summary.month.toString(),
            summary.day.toString(), variant.toString(),
        )
        legacy.besedi().rawQuery(sql, queryArgs).use { c ->
            if (!c.moveToFirst()) return null
            val images = c.int("Number_of_Images").coerceIn(0, 68)
            val blocks = ArrayList<BesedaBlock>(images + 1)
            blocks.add(BesedaBlock(1, c.string("Text1"), ""))
            for (i in 1..images) {
                val image = c.string("Image$i")
                val text = c.string("Text${i + 1}")
                if (image.isNotBlank() || text.isNotBlank()) {
                    blocks.add(BesedaBlock(i + 1, text, image))
                }
            }
            // Поредица/цикъл: първата непразна от Type_1..Type_4 (беседата може да е в няколко типа).
            val series = listOf("Type_1", "Type_2", "Type_3", "Type_4")
                .map { c.string(it).trim() }
                .firstOrNull { it.isNotBlank() }
                .orEmpty()
            return BesedaDetail(
                name = c.string("Name").ifBlank { summary.name },
                location = c.string("Location"),
                variant = variant,
                blocks = blocks,
                series = series,
            )
        }
    }

    fun search(query: String, mode: SearchMode, limit: Int = 50): List<SearchHit> {
        val expr = Fts.expression(query, mode)
        if (expr.isBlank()) return emptyList()
        val sql = """
            SELECT offsets(table1) AS offs, * FROM table1
            WHERE table1 MATCH ?
            ORDER BY CAST(length(offs) AS int) DESC
            LIMIT $limit
        """.trimIndent()
        val hits = ArrayList<SearchHit>()
        legacy.besedi().rawQuery(sql, arrayOf(expr)).use { c ->
            while (c.moveToNext()) {
                val raw = c.string("offs")
                if (raw.isBlank()) continue
                val matches = Fts.parseOffsets(raw).filter { Fts.isBesediColumn(it.column) }
                if (matches.isEmpty()) continue
                val first = matches.first()
                val columnName = Fts.besediColumnName(first.column)
                val columnText = c.string(columnName)
                val snippet = if (columnName == "Name") {
                    columnText
                } else {
                    Fts.snippet(columnText, first.byteOffset)
                }
                hits.add(
                    SearchHit(
                        summary = BesedaSummary(
                            link = c.string("Link"),
                            name = c.string("Name"),
                            day = c.int("Day_of_Month"),
                            month = c.int("Month_"),
                            year = c.int("Year_"),
                        ),
                        columnName = columnName,
                        snippet = snippet,
                        matches = matches.size,
                    )
                )
            }
        }
        return if (mode == SearchMode.WholeWord) hits.sortedByDescending { it.matches } else hits
    }
}
