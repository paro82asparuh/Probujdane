package bg.uzunov.probujdane.data

import android.database.Cursor
import bg.uzunov.probujdane.data.db.LegacyDb
import bg.uzunov.probujdane.data.db.int
import bg.uzunov.probujdane.data.db.string
import bg.uzunov.probujdane.data.model.SearchMode
import javax.inject.Inject
import javax.inject.Singleton

enum class SearchSource(val title: String) {
    All("Навсякъде"),
    Besedi("Беседи"),
    Molitvi("Молитви"),
    Formuli("Формули"),
    Nauka("Науката"),
    Zavet("Завета"),
    Music("Песни"),
    Extra("Библиотека"),
}

/** Един резултат от търсенето, независимо от източника. */
data class SearchResultItem(
    val title: String,
    val subtitle: String,
    val snippet: String,
    val source: SearchSource,
    val ref: String,
    val matches: Int = 0,
)

@Singleton
class SearchRepository @Inject constructor(
    private val legacy: LegacyDb,
    private val besediRepository: BesediRepository,
    private val extraRepository: ExtraRepository,
) {

    fun search(query: String, mode: SearchMode, source: SearchSource, limit: Int = 50): List<SearchResultItem> {
        val q = query.trim()
        if (q.isEmpty()) return emptyList()
        return when (source) {
            // „Навсякъде“: търси във всички източници, до ALL_GROUP_LIMIT попадения за всеки.
            SearchSource.All -> ALL_GROUP_SOURCES.flatMap { s ->
                search(q, mode, s, limit.coerceAtMost(ALL_GROUP_LIMIT))
            }

            SearchSource.Besedi -> besediRepository.search(q, mode, limit).map { hit ->
                SearchResultItem(
                    title = hit.summary.name,
                    subtitle = hit.summary.dateText,
                    snippet = hit.snippet,
                    source = source,
                    ref = "${hit.summary.link}|${hit.summary.name}|${hit.summary.day}|${hit.summary.month}|${hit.summary.year}",
                    matches = hit.matches,
                )
            }

            SearchSource.Molitvi -> searchSimple(
                dbName = "molitvi_sqlite.db", query = q, mode = mode, limit = limit,
                source = source, textColumn = 2,
            )

            SearchSource.Formuli -> searchSimple(
                dbName = "formuli_sqlite.db", query = q, mode = mode, limit = limit,
                source = source, textColumn = 2,
            )

            SearchSource.Music -> searchSimple(
                dbName = "music_sqlite.db", query = q, mode = mode, limit = limit,
                source = source, textColumn = 2,
            )

            SearchSource.Nauka -> searchSimple(
                dbName = "nauka_vyzpitanie_sqlite.db",
                query = q, mode = mode, limit = limit, source = source, textColumn = 3,
            )

            SearchSource.Zavet -> searchSimple(
                dbName = "zavet_sqlite.db", query = q, mode = mode, limit = limit,
                source = source, textColumn = 5,
            )

            SearchSource.Extra -> searchExtra(q, limit)
        }
    }

    private fun searchSimple(
        dbName: String,
        query: String,
        mode: SearchMode,
        limit: Int,
        source: SearchSource,
        textColumn: Int,
    ): List<SearchResultItem> {
        val db = legacy.book(dbName) ?: return emptyList()
        val expr = Fts.expression(query, mode)
        if (expr.isBlank()) return emptyList()
        val sql = """
            SELECT offsets(table1) AS offs, * FROM table1
            WHERE table1 MATCH ?
            ORDER BY CAST(length(offs) AS int) DESC
            LIMIT $limit
        """.trimIndent()
        val result = ArrayList<SearchResultItem>()
        db.rawQuery(sql, arrayOf(expr)).use { c ->
            while (c.moveToNext()) {
                val offsets = parseOffsets(c.string("offs"))
                val textIndex = textColumn + 1
                val text = c.getString(textIndex) ?: ""
                val title = when (source) {
                    SearchSource.Molitvi, SearchSource.Formuli, SearchSource.Music -> c.string("Title")
                    SearchSource.Nauka -> c.string("Chapter_Title")
                    SearchSource.Zavet -> c.string("Center_Text").replace("\n", " ").ifBlank { text }
                    else -> ""
                }
                val id = when (source) {
                    SearchSource.Nauka, SearchSource.Zavet -> c.int("ID").toString()
                    else -> c.string("ID")
                }
                val inText = offsets.filter { it.column == textColumn }
                val snippet = if (inText.isNotEmpty()) {
                    Fts.snippet(text, inText.first().byteOffset)
                } else {
                    text.replace(Regex("\\s+"), " ").trim().take(180)
                }
                result.add(
                    SearchResultItem(
                        title = title.ifBlank { text.take(60) },
                        subtitle = subtitleFor(source, c),
                        snippet = snippet,
                        source = source,
                        ref = id,
                        matches = offsets.size,
                    )
                )
            }
        }
        return result
    }

    private fun subtitleFor(source: SearchSource, c: Cursor): String = when (source) {
        SearchSource.Molitvi -> "Молитва"
        SearchSource.Formuli -> "Формула"
        SearchSource.Music -> if (c.string("Type_").orEmpty().equals("Panevrtimia", true)) "Паневритмия" else "Песен"
        SearchSource.Nauka -> "Науката и възпитанието"
        SearchSource.Zavet -> "Завета на цветните лъчи"
        else -> ""
    }

    private fun searchExtra(query: String, limit: Int): List<SearchResultItem> {
        val terms = query.split(Regex("\\s+")).filter { it.isNotBlank() }
        return extraRepository.search(query, limit).map { hit ->
            SearchResultItem(
                title = hit.item.title.ifBlank { hit.item.sourceId },
                subtitle = hit.item.subtitle,
                snippet = snippetAround(hit.body, terms),
                source = SearchSource.Extra,
                ref = hit.item.id.toString(),
            )
        }
    }

    private fun snippetAround(body: String, terms: List<String>): String {
        val clean = body.replace(Regex("\\s+"), " ").trim()
        if (clean.isEmpty()) return ""
        val lower = clean.lowercase()
        val index = terms.mapNotNull { term ->
            val i = lower.indexOf(term.lowercase())
            if (i >= 0) i else null
        }.minOrNull()
        if (index == null || index < 80) return clean.take(200).let { if (clean.length > 200) "$it…" else it }
        val from = (index - 80).coerceAtLeast(0)
        val to = (index + 140).coerceAtMost(clean.length)
        return "… " + clean.substring(from, to) + if (to < clean.length) " …" else ""
    }

    private fun parseOffsets(raw: String): List<Fts.Match> = Fts.parseOffsets(raw)

    companion object {
        /** Максимум попадения за един източник при търсене „Навсякъде“. */
        const val ALL_GROUP_LIMIT = 25

        /** Източниците за „Навсякъде“, в реда на групите в екрана. */
        val ALL_GROUP_SOURCES = listOf(
            SearchSource.Besedi,
            SearchSource.Molitvi,
            SearchSource.Formuli,
            SearchSource.Music,
            SearchSource.Nauka,
            SearchSource.Zavet,
            SearchSource.Extra,
        )
    }
}
