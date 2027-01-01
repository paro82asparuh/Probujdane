package bg.uzunov.probujdane.ui

import kotlinx.serialization.Serializable

@Serializable
object HomeRoute

@Serializable
object BesediMenuRoute

@Serializable
data class BesediListRoute(val type: Int, val onlyIds: List<Int> = emptyList(), val title: String = "")

@Serializable
data class BesedaRoute(
    val link: String,
    val name: String,
    val day: Int,
    val month: Int,
    val year: Int,
)

@Serializable
object SearchRoute

@Serializable
object FavoritesRoute

@Serializable
object NotesRoute

@Serializable
object SettingsRoute

@Serializable
object ImportRoute

// Книги

@Serializable
object BooksRoute

@Serializable
object NaukaRoute

@Serializable
data class NaukaChapterRoute(val id: Int)

@Serializable
object ZavetRoute

@Serializable
data class ZavetChapterRoute(val startId: Int)

@Serializable
data class SimpleTextListRoute(val source: String, val title: String)

@Serializable
data class SimpleTextRoute(val source: String, val id: Int)

// Музика

@Serializable
object MusicRoute

@Serializable
data class PlayerRoute(val id: Int = 0)

@Serializable
data class PlaylistRoute(val id: Int)

// Библиотека

@Serializable
object LibraryRoute

@Serializable
data class ExtraListRoute(val collection: String, val title: String)

@Serializable
data class ExtraReaderRoute(val itemId: Int)

@Serializable
object BibleTocRoute

@Serializable
data class PdfRoute(val path: String, val title: String)
