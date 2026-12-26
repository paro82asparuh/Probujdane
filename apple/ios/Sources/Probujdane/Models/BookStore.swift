import Foundation

/// Книги: „Науката и възпитанието“, „Завета на цветните лъчи на светлината“,
/// молитви и формули.
final class BookStore {

    private let naukaDB: SQLiteDB
    private let zavetDB: SQLiteDB
    private let molitviDB: SQLiteDB
    private let formuliDB: SQLiteDB

    init(naukaDB: SQLiteDB, zavetDB: SQLiteDB, molitviDB: SQLiteDB, formuliDB: SQLiteDB) {
        self.naukaDB = naukaDB
        self.zavetDB = zavetDB
        self.molitviDB = molitviDB
        self.formuliDB = formuliDB
    }

    // MARK: - Наука

    func naukaChapters() -> [NaukaChapter] {
        let sql = """
        SELECT ID, Chapter_Level, Chapter_Title, Chapter_Content, Chapter_Indentation
        FROM table1 ORDER BY CAST(ID AS int)
        """
        return naukaDB.query(sql).map { row in
            NaukaChapter(
                id: row.int("ID"),
                level: max(1, row.int("Chapter_Level")),
                title: row.string("Chapter_Title"),
                content: row.string("Chapter_Content"),
                indentation: row.string("Chapter_Indentation")
            )
        }
    }

    // MARK: - Завет

    func zavetLines() -> [ZavetLine] {
        let sql = """
        SELECT ID, Chapter, Level, Color, Left_Text, Center_Text, Right_Text, Center_Bold
        FROM table1 ORDER BY CAST(ID AS int)
        """
        return zavetDB.query(sql).map(Self.zavetLine(from:))
    }

    func zavetLines(chapter: String) -> [ZavetLine] {
        let sql = """
        SELECT ID, Chapter, Level, Color, Left_Text, Center_Text, Right_Text, Center_Bold
        FROM table1 WHERE Chapter=? ORDER BY CAST(ID AS int)
        """
        return zavetDB.query(sql, [chapter]).map(Self.zavetLine(from:))
    }

    private static func zavetLine(from row: SQLiteRow) -> ZavetLine {
        ZavetLine(
            id: row.int("ID"),
            chapter: row.string("Chapter"),
            level: row.int("Level"),
            colorName: row.string("Color"),
            left: row.string("Left_Text"),
            center: row.string("Center_Text"),
            right: row.string("Right_Text"),
            centerBold: row.string("Center_Bold") == "1"
        )
    }

    // MARK: - Молитви

    func molitvi() -> [SimpleTextItem] {
        simpleItems(molitviDB)
    }

    func molitva(id: Int) -> SimpleTextItem? {
        simpleItem(molitviDB, id: id)
    }

    // MARK: - Формули

    func formuli() -> [SimpleTextItem] {
        simpleItems(formuliDB)
    }

    func formula(id: Int) -> SimpleTextItem? {
        simpleItem(formuliDB, id: id)
    }

    private func simpleItems(_ db: SQLiteDB) -> [SimpleTextItem] {
        db.query("SELECT ID, Title, Text FROM table1 ORDER BY CAST(ID AS int)").map(Self.simple(from:))
    }

    private func simpleItem(_ db: SQLiteDB, id: Int) -> SimpleTextItem? {
        db.query("SELECT ID, Title, Text FROM table1 WHERE ID=? LIMIT 1", [String(id)])
            .first.map(Self.simple(from:))
    }

    private static func simple(from row: SQLiteRow) -> SimpleTextItem {
        SimpleTextItem(id: row.int("ID"), title: row.string("Title"), text: row.string("Text"))
    }

    // MARK: - Търсене в книги

    func search(_ db: SQLiteDB, query: String, mode: BesediStore.SearchMode, limit: Int = 50) -> [SearchHit] {
        let expr = BesediStore.ftsExpression(query: query, mode: mode)
        guard !expr.isEmpty else { return [] }
        let sql = """
        SELECT offsets(table1) AS offs, * FROM table1
        WHERE table1 MATCH ?
        ORDER BY CAST(length(offs) AS int) DESC
        LIMIT \(limit)
        """
        return db.query(sql, [expr]).compactMap { row in
            let offs = row.string("offs")
            guard !offs.isEmpty else { return nil }
            // Колоните са 0=ID, 1=Title, 2=Text — показваме само попадения в заглавие/текст.
            let matches = BesediStore.parseOffsets(offs).filter { $0.column == 1 || $0.column == 2 }
            guard !matches.isEmpty else { return nil }
            var columns = row.stringColumns()
            columns.removeValue(forKey: "offs")
            return SearchHit(id: row.string("ID"), columns: columns, offsetsRaw: offs,
                             matches: matches)
        }
    }

    func searchNauka(query: String, mode: BesediStore.SearchMode) -> [SearchHit] {
        search(naukaDB, query: query, mode: mode)
    }

    func searchZavet(query: String, mode: BesediStore.SearchMode) -> [SearchHit] {
        search(zavetDB, query: query, mode: mode)
    }

    func searchMolitvi(query: String, mode: BesediStore.SearchMode) -> [SearchHit] {
        search(molitviDB, query: query, mode: mode)
    }

    func searchFormuli(query: String, mode: BesediStore.SearchMode) -> [SearchHit] {
        search(formuliDB, query: query, mode: mode)
    }
}
