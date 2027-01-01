package bg.uzunov.probujdane.data

import bg.uzunov.probujdane.data.model.SearchMode

/** FTS4 изрази, разчитане на `offsets()` и откъси около попадението (както в Apple/Android). */
object Fts {

    /** Загражда всеки термин в кавички — иначе FTS4 се чупи от `"`, `*`, `:`, `-`, `OR`. */
    private fun quotedTerms(q: String): String =
        q.split(Regex("\\s+"))
            .filter { it.isNotEmpty() }
            .joinToString(" ") { "\"" + it.replace("\"", "") + "\"" }

    fun expression(query: String, mode: SearchMode): String {
        val q = query.trim()
        if (q.isEmpty()) return ""
        return when (mode) {
            SearchMode.EveryWord, SearchMode.WholeWord -> quotedTerms(q)
            SearchMode.ExactPhrase -> "\"" + q.replace("\"", "") + "\""
            SearchMode.Near -> {
                val words = q.split(Regex("\\s+")).filter { it.isNotEmpty() }
                if (words.size < 2) q else words.joinToString(" NEAR/300 ")
            }
            SearchMode.Fts -> q
        }
    }

    data class Match(val column: Int, val byteOffset: Int, val byteLength: Int)

    /** offsets(table1) → групи от 4 числа: колона, номер на термин, байт, дължина. */
    fun parseOffsets(raw: String): List<Match> {
        val numbers = raw.split(' ').mapNotNull { it.trim().toIntOrNull() }
        if (numbers.size < 4) return emptyList()
        val result = ArrayList<Match>(numbers.size / 4)
        var i = 0
        while (i + 3 < numbers.size) {
            result.add(Match(numbers[i], numbers[i + 2], numbers[i + 3]))
            i += 4
        }
        return result
    }

    /** Само колоните, които показваме: `Name` (6) и четните `TextN` (≥ 14). */
    fun isBesediColumn(c: Int): Boolean = c == 6 || (c >= 14 && c % 2 == 0)

    fun besediColumnName(c: Int): String = when {
        c == 6 -> "Name"
        c >= 14 && c % 2 == 0 -> "Text${(c - 12) / 2}"
        else -> "col$c"
    }

    /** Байтова позиция в текста → индекс на знак (FTS брои байтове в UTF-8). */
    fun charIndexForByteOffset(text: String, byteOffset: Int): Int {
        if (byteOffset <= 0) return 0
        var bytes = 0
        var i = 0
        while (i < text.length && bytes < byteOffset) {
            val cp = text.codePointAt(i)
            bytes += utf8Length(cp)
            i += Character.charCount(cp)
        }
        return i
    }

    private fun utf8Length(cp: Int): Int = when {
        cp < 0x80 -> 1
        cp < 0x800 -> 2
        cp < 0x10000 -> 3
        else -> 4
    }

    /** Откъс около попадението с … отпред/отзад. */
    fun snippet(text: String, byteOffset: Int, before: Int = 90, after: Int = 150): String {
        val clean = text.replace(Regex("\\s+"), " ").trim()
        if (clean.isEmpty()) return ""
        val index = charIndexForByteOffset(text, byteOffset).coerceIn(0, text.length)
        // индексът е в оригиналния текст; за изчистения търсим по близост
        val plainPrefix = text.substring(0, index).replace(Regex("\\s+"), " ")
        val start = (plainPrefix.length - before).coerceAtLeast(0)
        val from = start.coerceAtMost(clean.length)
        val to = (from + before + after).coerceAtMost(clean.length)
        val part = clean.substring(from, to).trim()
        return buildString {
            if (from > 0) append("… ")
            append(part)
            if (to < clean.length) append(" …")
        }
    }
}
