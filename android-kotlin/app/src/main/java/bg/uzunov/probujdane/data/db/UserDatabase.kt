package bg.uzunov.probujdane.data.db

import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.RoomDatabase
import kotlinx.coroutines.flow.Flow

/** Любима беседа/песен/молитва. Същите колони като `favorites` в Apple/Linux версиите. */
@Entity(tableName = "favorites", primaryKeys = ["kind", "ref"])
data class FavoriteEntity(
    val kind: String,
    val ref: String,
    val title: String,
    val subtitle: String,
    @ColumnInfo(name = "created_at") val createdAt: Double,
)

@Entity(tableName = "notes")
data class NoteEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val kind: String,
    val ref: String,
    val title: String,
    val body: String,
    @ColumnInfo(name = "created_at") val createdAt: Double,
    @ColumnInfo(name = "updated_at") val updatedAt: Double,
)

@Entity(tableName = "highlights")
data class HighlightEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val kind: String,
    val ref: String,
    val title: String,
    val block: Int,
    val start: Int,
    val length: Int,
    val text: String,
    val color: String,
    val note: String,
    @ColumnInfo(name = "created_at") val createdAt: Double,
    @ColumnInfo(name = "updated_at") val updatedAt: Double,
)

@Dao
interface UserDao {

    @Query("SELECT * FROM favorites ORDER BY created_at DESC")
    fun favorites(): Flow<List<FavoriteEntity>>

    @Query("SELECT * FROM favorites WHERE kind = :kind AND ref = :ref LIMIT 1")
    suspend fun favorite(kind: String, ref: String): FavoriteEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertFavorite(favorite: FavoriteEntity)

    @Query("DELETE FROM favorites WHERE kind = :kind AND ref = :ref")
    suspend fun deleteFavorite(kind: String, ref: String)

    @Query("SELECT * FROM notes ORDER BY updated_at DESC")
    fun notes(): Flow<List<NoteEntity>>

    @Insert
    suspend fun insertNote(note: NoteEntity): Long

    @Query("UPDATE notes SET body = :body, updated_at = :now WHERE id = :id")
    suspend fun updateNote(id: Long, body: String, now: Double)

    @Query("DELETE FROM notes WHERE id = :id")
    suspend fun deleteNote(id: Long)

    @Query("SELECT * FROM highlights WHERE kind = :kind AND ref = :ref ORDER BY block, start")
    fun highlightsFor(kind: String, ref: String): Flow<List<HighlightEntity>>

    @Query("SELECT * FROM highlights ORDER BY updated_at DESC")
    fun allHighlights(): Flow<List<HighlightEntity>>

    @Insert
    suspend fun insertHighlight(highlight: HighlightEntity): Long

    @Query("DELETE FROM highlights WHERE id = :id")
    suspend fun deleteHighlight(id: Long)

    // --- За резервно копие (BackupManager) ---

    @Query("SELECT * FROM favorites")
    suspend fun allFavorites(): List<FavoriteEntity>

    @Query("SELECT * FROM notes")
    suspend fun allNotes(): List<NoteEntity>

    @Query("SELECT * FROM highlights")
    suspend fun allHighlightsNow(): List<HighlightEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertFavorites(list: List<FavoriteEntity>)

    @Insert
    suspend fun insertNotes(list: List<NoteEntity>)

    @Insert
    suspend fun insertHighlights(list: List<HighlightEntity>)

    @Query("DELETE FROM favorites")
    suspend fun clearFavorites()

    @Query("DELETE FROM notes")
    suspend fun clearNotes()

    @Query("DELETE FROM highlights")
    suspend fun clearHighlights()
}

@Database(
    entities = [FavoriteEntity::class, NoteEntity::class, HighlightEntity::class],
    version = 1,
    exportSchema = false,
)
abstract class UserDatabase : RoomDatabase() {
    abstract fun userDao(): UserDao
}
