package bg.uzunov.probujdane.ui.common

import androidx.compose.ui.graphics.Color

/** Цветове на маркерите (същите като Apple/Linux версиите). */
object Markers {
    val colors: List<Pair<String, String>> = listOf(
        "Жълт" to "#FFF59D",
        "Зелен" to "#A5D6A7",
        "Син" to "#90CAF9",
        "Розов" to "#F8BBD0",
        "Оранжев" to "#FFCC80",
        "Лилав" to "#CE93D8",
    )

    fun colorOf(hex: String): Color = runCatching { Color(android.graphics.Color.parseColor(hex)) }
        .getOrElse { Color(0xFFFFF59D) }
}
