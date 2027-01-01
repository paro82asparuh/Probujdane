package bg.uzunov.probujdane.data.model

enum class PlayType(val id: Int, val title: String) {
    Vocal(1, "Вокал"),
    Instrumental(2, "Инструментал"),
    VocalOnly(3, "Само вокал");

    companion object {
        fun of(id: Int): PlayType = entries.firstOrNull { it.id == id } ?: Vocal
    }
}

/** Песен или паневритмия от `music_sqlite.db`. */
data class Song(
    val id: Int,
    val title: String,
    val text: String,
    val type: String,
    val vocalFile: String,
    val instrumentalFile: String,
    val vocalLink: String,
    val instrumentalLink: String,
    val playType: PlayType = PlayType.Vocal,
) {
    val isPanevritmia: Boolean get() = type.equals("Panevrtimia", ignoreCase = true)
    val hasVocal: Boolean get() = vocalFile.isNotEmpty()
    val hasInstrumental: Boolean get() = instrumentalFile.isNotEmpty()

    /** Папката в данните: `Pesni` или `Panevritmia`. */
    val folder: String get() = if (isPanevritmia) "Panevritmia" else "Pesni"

    fun fileName(type: PlayType): String =
        if (type == PlayType.Instrumental) instrumentalFile else vocalFile

    fun link(type: PlayType): String =
        if (type == PlayType.Instrumental) instrumentalLink else vocalLink

    fun withType(type: PlayType): Song = copy(playType = type)

    /** Първоначален режим: ако няма вокал, но има инструментал — инструменталът. */
    val initialPlayType: PlayType
        get() = when {
            hasVocal -> PlayType.Vocal
            hasInstrumental -> PlayType.Instrumental
            else -> PlayType.Vocal
        }
}

data class Playlist(
    val id: Int,
    val name: String,
    val songs: List<Int>,
    val playTypes: List<PlayType>,
) {
    val isEmpty: Boolean get() = songs.isEmpty()
}
