import Foundation

/// Заявки към `music_sqlite.db` (песни и паневритмия).
final class MusicStore {

    private let db: SQLiteDB

    init(db: SQLiteDB) {
        self.db = db
    }

    private static let selectColumns = """
    SELECT ID, Title, Text, Type_, Vocal_File_Name, Instrumental_File_Name, Vocal_File_Link, Instrumental_File_Link FROM table1
    """

    func allSongs() -> [Song] {
        db.query(Self.selectColumns + " ORDER BY CAST(ID AS int)").map(Self.song(from:))
    }

    func songs(type: String) -> [Song] {
        db.query(Self.selectColumns + " WHERE Type_=? ORDER BY CAST(ID AS int)", [type]).map(Self.song(from:))
    }

    func songs() -> [Song] { songs(type: "Songs") }

    func panevritmia() -> [Song] { songs(type: "Panevrtimia") }

    func song(id: Int) -> Song? {
        db.query(Self.selectColumns + " WHERE ID=? LIMIT 1", [String(id)]).first.map(Self.song(from:))
    }

    private static func song(from row: SQLiteRow) -> Song {
        let vocal = row.string("Vocal_File_Name")
        let instrumental = row.string("Instrumental_File_Name")
        let vocalLink = row.string("Vocal_File_Link")
        let instrumentalLink = row.string("Instrumental_File_Link")
        // Ако няма вокал, но има инструментал — по подразбиране пускаме инструментала.
        var initial: PlayType = vocal.isEmpty ? .instrumental : .vocal
        if vocal.isEmpty && instrumental.isEmpty { initial = .vocal }
        return Song(
            id: row.int("ID"),
            title: row.string("Title"),
            text: row.string("Text"),
            type: row.string("Type_"),
            vocalFile: vocal,
            instrumentalFile: instrumental,
            vocalLink: vocalLink,
            instrumentalLink: instrumentalLink,
            playType: initial
        )
    }

    /// Търсене в текстовете на песните (FTS4).
    func search(query: String, mode: BesediStore.SearchMode, limit: Int = 50) -> [SearchHit] {
        let expr = BesediStore.ftsExpression(query: query, mode: mode)
        guard !expr.isEmpty else { return [] }
        let sql = """
        SELECT offsets(table1) AS offs, ID, Title, Text, Type_, Vocal_File_Name, Instrumental_File_Name
        FROM table1 WHERE table1 MATCH ?
        ORDER BY CAST(length(offs) AS int) DESC
        LIMIT \(limit)
        """
        return db.query(sql, [expr]).compactMap { row in
            let offs = row.string("offs")
            guard !offs.isEmpty else { return nil }
            var columns = row.stringColumns()
            columns.removeValue(forKey: "offs")
            return SearchHit(id: row.string("ID"), columns: columns, offsetsRaw: offs,
                             matches: BesediStore.parseOffsets(offs))
        }
    }
}
