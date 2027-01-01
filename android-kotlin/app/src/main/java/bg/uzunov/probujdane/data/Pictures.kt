package bg.uzunov.probujdane.data

import android.content.Context
import java.io.File

/** Картинки към беседите: `<данни>/besedi_pictures/img_probuj_*.jpg`. */
object Pictures {

    /** Кандидати за име на файл от стойността в колона `ImageN` (както в Apple/Android). */
    fun fileNames(original: String): List<String> {
        val trimmed = original.trim()
        if (trimmed.length <= 4) return if (trimmed.isEmpty()) emptyList() else listOf(trimmed)
        var main = trimmed.dropLast(4).lowercase()
        val ext = trimmed.takeLast(3)
        main = main
            .replace("%20", "_s0p_")
            .replace("%2c", "_comma_")
            .replace("-", "_dash_")
            .replace(".", "_dot_")
            .replace(" ", "_s0p_")
            .replace("(", "_obrack_")
            .replace(")", "_cbrack_")
            .replace("+", "_plus_")
            .replace(",", "_comma_")
        val base = "img_probuj_$main"
        val names = mutableListOf("$base.$ext")
        if (ext.lowercase() != ext) names.add("$base.${ext.lowercase()}")
        return names
    }

    private fun dir(context: Context): File = File(DataFiles.dataDir(context), "besedi_pictures")

    fun file(context: Context, original: String): File? {
        val directory = dir(context)
        for (name in fileNames(original)) {
            val f = File(directory, name)
            if (f.exists()) return f
        }
        return null
    }
}
