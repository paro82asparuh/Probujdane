package bg.uzunov.probujdane.data.model

/** Молитва или формула (една таблица с ID, Title, Text). */
data class SimpleTextItem(val id: Int, val title: String, val text: String)

data class NaukaChapter(
    val id: Int,
    val level: Int,
    val title: String,
    val content: String,
    val indentation: String,
)

data class ZavetLine(
    val id: Int,
    val chapter: String,
    val level: Int,
    val colorName: String,
    val left: String,
    val center: String,
    val right: String,
    val centerBold: Boolean,
)

/** Цветове на Завета — както в Apple (`ZavetColor.resolve`). */
object ZavetColor {
    fun background(name: String): String = when (name.lowercase()) {
        "red" -> "#FE5050"
        "pink" -> "#FFAED7"
        "orange" -> "#FF7F00"
        "yellow" -> "#FFFF82"
        "green" -> "#6CED6C"
        "blue" -> "#63B1FF"
        "purple" -> "#785CB4"
        "amethyst" -> "#D1B3FF"
        else -> "#FFFFFF"
    }

    fun foreground(name: String): String =
        if (name.lowercase() == "purple") "#FFFFCC" else "#0000C0"
}
