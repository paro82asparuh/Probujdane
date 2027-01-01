package bg.uzunov.probujdane.data.db

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import bg.uzunov.probujdane.data.DataFiles
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import javax.inject.Inject
import javax.inject.Singleton

/** Отваря старите SQLite бази (само за четене) и ги държи отворени. */
@Singleton
class LegacyDb @Inject constructor(@ApplicationContext private val context: Context) {

    private val opened = mutableMapOf<String, SQLiteDatabase>()

    fun file(name: String): File = DataFiles.database(context, name)

    fun exists(name: String): Boolean = file(name).exists()

    @Synchronized
    fun open(name: String): SQLiteDatabase {
        opened[name]?.let { if (it.isOpen) return it }
        val db = SQLiteDatabase.openDatabase(
            file(name).absolutePath,
            null,
            SQLiteDatabase.OPEN_READONLY,
        )
        opened[name] = db
        return db
    }

    fun besedi(): SQLiteDatabase = open("besedi_sqlite.db")

    fun extra(): SQLiteDatabase? = if (exists("beinsabg_extra.db")) open("beinsabg_extra.db") else null

    fun music(): SQLiteDatabase? = if (exists("music_sqlite.db")) open("music_sqlite.db") else null

    fun book(name: String): SQLiteDatabase? = if (exists(name)) open(name) else null

    @Synchronized
    fun closeAll() {
        opened.values.forEach { runCatching { it.close() } }
        opened.clear()
    }
}

internal fun Cursor.string(column: String): String {
    val i = getColumnIndex(column)
    if (i < 0 || isNull(i)) return ""
    return getString(i) ?: ""
}

internal fun Cursor.int(column: String): Int {
    val i = getColumnIndex(column)
    if (i < 0 || isNull(i)) return 0
    return runCatching { getInt(i) }.getOrElse { runCatching { getString(i)?.toInt() }.getOrNull() ?: 0 }
}

internal fun Cursor.dbl(column: String): Double? {
    val i = getColumnIndex(column)
    if (i < 0 || isNull(i)) return null
    return runCatching { getDouble(i) }.getOrNull()
}
