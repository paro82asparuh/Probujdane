package bg.uzunov.probujdane.data

import android.content.Context
import java.io.File
import java.util.zip.ZipInputStream

/**
 * Къде живеят базите: във външната папка на приложението (`Android/data/bg.uzunov.probujdane/files`),
 * както в Java версията — така се копират лесно през USB/файлов мениджър.
 *
 * От 31.12.2026 двата архива (`besedi_sqlite.zip`, `beinsabg_extra.zip`) са вградени в APK-то
 * (`assets/`) и при първо стартиране се разопаковат автоматично (като в iOS `DataStore`).
 */
object DataFiles {

    /** Базите, които приложението чете (без потребителската — тя е на Room). */
    val legacyDatabases = listOf(
        "besedi_sqlite.db",
        "music_sqlite.db",
        "molitvi_sqlite.db",
        "formuli_sqlite.db",
        "nauka_vyzpitanie_sqlite.db",
        "zavet_sqlite.db",
        "beinsabg_extra.db",
    )

    /** Вградени архиви в assets. */
    const val BUNDLED_ARCHIVE = "besedi_sqlite.zip"
    const val EXTRA_ARCHIVE = "beinsabg_extra.zip"

    /** Версия на вградения основен архив (при промяна се разопакова наново). */
    const val BUNDLED_VERSION = "2026-12-31.1"
    /** Версия на допълнителния архив (както в iOS: `extraArchiveVersion`). */
    const val EXTRA_VERSION = "2026-12-31.2"

    fun dataDir(context: Context): File = context.getExternalFilesDir(null) ?: context.filesDir

    fun database(context: Context, name: String): File = File(dataDir(context), name)

    fun exists(context: Context, name: String): Boolean = database(context, name).exists()

    fun hasCore(context: Context): Boolean = exists(context, "besedi_sqlite.db")

    /**
     * Подготвя данните при старт: ако няма бази (или са от по-стар вграден архив) —
     * разопакова `assets/besedi_sqlite.zip`; същото за `assets/beinsabg_extra.zip`.
     * Извиква се от фонов thread (I/O).
     */
    fun ensureBundledData(context: Context) {
        val dir = dataDir(context).apply { mkdirs() }
        val coreMarker = File(dir, "besedi_sqlite.version")
        val coreVersion = if (coreMarker.exists()) coreMarker.readText().trim() else ""
        if (!hasCore(context) || coreVersion != BUNDLED_VERSION) {
            unzipAsset(context, BUNDLED_ARCHIVE, dir)
            coreMarker.writeText(BUNDLED_VERSION)
        }
        val extraMarker = File(dir, "beinsabg_extra.version")
        val extraVersion = if (extraMarker.exists()) extraMarker.readText().trim() else ""
        if (!exists(context, "beinsabg_extra.db") || extraVersion != EXTRA_VERSION) {
            unzipAsset(context, EXTRA_ARCHIVE, dir)
            extraMarker.writeText(EXTRA_VERSION)
        }
    }

    private fun unzipAsset(context: Context, assetName: String, target: File) {
        context.assets.open(assetName).buffered(1 shl 20).use { input ->
            ZipInputStream(input).use { zip ->
                val buf = ByteArray(1 shl 16)
                var entry = zip.nextEntry
                while (entry != null) {
                    val out = File(target, entry.name)
                    // защита срещу излизане от target (zip slip)
                    if (out.canonicalPath.startsWith(target.canonicalPath)) {
                        if (entry.isDirectory) {
                            out.mkdirs()
                        } else {
                            out.parentFile?.mkdirs()
                            out.outputStream().buffered(1 shl 16).use { o ->
                                while (true) {
                                    val n = zip.read(buf)
                                    if (n < 0) break
                                    o.write(buf, 0, n)
                                }
                            }
                        }
                    }
                    zip.closeEntry()
                    entry = zip.nextEntry
                }
            }
        }
    }
}
