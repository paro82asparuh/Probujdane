package bg.uzunov.probujdane.data.model

/** Типовете беседи — същите стойности като в Java, Apple и Linux версиите. */
enum class BesediType(val id: Int, val title: String, val dbType: String) {
    Nedelni(1, "Неделни Беседи (Сила и Живот)", "Неделни беседи"),
    Ook(2, "Общ окултен клас", "Общ Окултен клас"),
    Mok(3, "Младежки окултен клас (Специален Окултен Клас)", "Младежки окултен клас"),
    Utrinni(4, "Утринни слова", "Утрини Слова"),
    Syborni(5, "Съборни беседи", "Съборни беседи"),
    MladejkiSyborni(6, "Младежки събори", "Младежки събори"),
    Rilski(7, "Рилски беседи", "Рилски беседи"),
    PoslednotoSlovo(8, "Последното слово", "Последното Слово"),
    PredSestrite(9, "Беседи пред сестрите", "Беседи пред сестрите"),
    PredPredRykovoditelite(10, "Беседи пред ръководителите", "Беседи пред ръководителите"),
    Izvynredni(11, "Извънредни беседи", "Извънредни беседи"),
    KlasNaDobrodetelite(12, "Клас на Добродетелите", "Клас на Добродетелите");

    val isMain: Boolean get() = id <= 5

    companion object {
        val main: List<BesediType> get() = entries.filter { it.isMain }
        val other: List<BesediType> get() = entries.filterNot { it.isMain }
        fun of(id: Int): BesediType = entries.firstOrNull { it.id == id } ?: Nedelni
    }
}

data class BesedaSummary(
    val link: String,
    val name: String,
    val day: Int,
    val month: Int,
    val year: Int,
) {
    val dateText: String get() = "$day ${monthName(month)} $year"

    /** Пълна дата с пълно име на месеца: „29 март 1914“ (за подписа в края на беседата). */
    val fullDateText: String get() = "$day ${monthNameFull(month)} $year"

    /** Ключ за любими — същият формат като в Apple/Linux: `link|година|месец|ден`. */
    val ref: String get() = "$link|$year|$month|$day"

    companion object {
        private val months = listOf(
            "ян.", "фев.", "март", "апр.", "май", "юни",
            "юли", "авг.", "септ.", "окт.", "ноем.", "дек.",
        )
        private val monthsFull = listOf(
            "януари", "февруари", "март", "април", "май", "юни",
            "юли", "август", "септември", "октомври", "ноември", "декември",
        )

        fun monthName(m: Int): String = months.getOrElse(m - 1) { m.toString() }
        fun monthNameFull(m: Int): String = monthsFull.getOrElse(m - 1) { m.toString() }
    }
}

data class BesedaBlock(val textNumber: Int, val text: String, val imageName: String) {
    val hasText: Boolean get() = text.isNotBlank()
    val hasImage: Boolean get() = imageName.isNotBlank()
}

data class BesedaDetail(
    val name: String,
    val location: String,
    val variant: Int,
    val blocks: List<BesedaBlock>,
    /** Поредица/цикъл (първата непразна от Type_1..Type_4), напр. „Неделни беседи“. */
    val series: String = "",
)

enum class SearchMode(val title: String) {
    EveryWord("Всяка дума"),
    ExactPhrase("Точна фраза"),
    Near("Думи в близост"),
    WholeWord("Цялото слово"),
    Fts("FTS заявка"),
}

data class SearchHit(
    val summary: BesedaSummary,
    val columnName: String,
    val snippet: String,
    val matches: Int,
)

data class AudioLink(val url: String, val label: String, val duration: Double?)
