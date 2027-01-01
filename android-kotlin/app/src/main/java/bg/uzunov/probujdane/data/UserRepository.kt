package bg.uzunov.probujdane.data

import bg.uzunov.probujdane.data.db.FavoriteEntity
import bg.uzunov.probujdane.data.db.HighlightEntity
import bg.uzunov.probujdane.data.db.NoteEntity
import bg.uzunov.probujdane.data.db.UserDao
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class UserRepository @Inject constructor(private val dao: UserDao) {

    object Kinds {
        const val BESEDA = "beseda"
        const val SONG = "song"
        const val SIMPLE = "simple"
        const val EXTRA = "extra"
    }

    val favorites: Flow<List<FavoriteEntity>> = dao.favorites()

    fun isFavorite(kind: String, ref: String): Flow<Boolean> =
        dao.favorites().map { list -> list.any { it.kind == kind && it.ref == ref } }

    suspend fun toggleFavorite(kind: String, ref: String, title: String, subtitle: String): Boolean {
        val existing = dao.favorite(kind, ref)
        if (existing != null) {
            dao.deleteFavorite(kind, ref)
            return false
        }
        dao.upsertFavorite(
            FavoriteEntity(
                kind = kind,
                ref = ref,
                title = title,
                subtitle = subtitle,
                createdAt = System.currentTimeMillis() / 1000.0,
            )
        )
        return true
    }

    suspend fun removeFavorite(kind: String, ref: String) = dao.deleteFavorite(kind, ref)

    // --- Бележки ---

    val notes: Flow<List<NoteEntity>> = dao.notes()

    fun notesFor(kind: String, ref: String): Flow<List<NoteEntity>> =
        dao.notes().map { list -> list.filter { it.kind == kind && it.ref == ref } }

    suspend fun addNote(kind: String, ref: String, title: String, body: String): Long {
        val now = System.currentTimeMillis() / 1000.0
        return dao.insertNote(
            NoteEntity(
                kind = kind,
                ref = ref,
                title = title,
                body = body,
                createdAt = now,
                updatedAt = now,
            )
        )
    }

    suspend fun updateNote(id: Long, body: String) =
        dao.updateNote(id, body, System.currentTimeMillis() / 1000.0)

    suspend fun deleteNote(id: Long) = dao.deleteNote(id)

    // --- Маркери (отметки върху текст) ---

    fun highlightsFor(kind: String, ref: String): Flow<List<HighlightEntity>> =
        dao.highlightsFor(kind, ref)

    val allHighlights: Flow<List<HighlightEntity>> = dao.allHighlights()

    suspend fun addHighlight(
        kind: String,
        ref: String,
        title: String,
        block: Int,
        text: String,
        color: String,
        note: String,
    ): Long {
        val now = System.currentTimeMillis() / 1000.0
        return dao.insertHighlight(
            HighlightEntity(
                kind = kind,
                ref = ref,
                title = title,
                block = block,
                start = 0,
                length = text.length,
                text = text,
                color = color,
                note = note,
                createdAt = now,
                updatedAt = now,
            )
        )
    }

    suspend fun deleteHighlight(id: Long) = dao.deleteHighlight(id)
}
