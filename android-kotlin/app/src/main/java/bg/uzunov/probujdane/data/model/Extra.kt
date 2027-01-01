package bg.uzunov.probujdane.data.model

/** Колекция от `beinsabg_extra.db` (Свещени думи, ноти, Библията на Учителя, стар правопис). */
data class ExtraCollection(val id: String, val title: String, val itemsCount: Int)

data class ExtraItem(
    val id: Int,
    val collection: String,
    val sourceId: String,
    val title: String,
    val subtitle: String,
    val ord: Int,
)

data class ExtraText(val variantNo: Int, val heading: String, val body: String)

data class ExtraMedia(val path: String, val bytes: Int)

/** Книга от съдържанието на „Библията на Учителя“. */
data class BibleBook(val id: String, val section: String, val title: String, val page: Int, val itemId: Int)
