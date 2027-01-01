import Foundation

/// Допълнителни колекции от архива на BeinsaBG (`beinsabg_extra.db`):
/// например „Свещени думи на Учителя“, стар правопис, Библия и т.н.
final class ExtraStore {

    struct Collection: Identifiable, Hashable {
        let id: String
        let title: String
        let itemsCount: Int
    }

    struct Item: Identifiable, Hashable {
        let id: Int
        let collection: String
        let sourceID: String
        let title: String
        let subtitle: String
        let ord: Int
    }

    struct TextBlock: Hashable {
        let variantNo: Int
        let heading: String
        let body: String
    }

    struct MediaItem: Hashable {
        let path: String
        let bytes: Int
    }

    private let db: SQLiteDB

    init(db: SQLiteDB) {
        self.db = db
    }

    // MARK: - Колекции

    func collections() -> [Collection] {
        let sql = "SELECT id, title, items_count FROM collections ORDER BY rowid"
        return db.query(sql).map { row in
            Collection(id: row.string("id"),
                       title: row.string("title"),
                       itemsCount: row.int("items_count"))
        }
    }

    func hasCollection(_ id: String) -> Bool {
        db.query("SELECT 1 AS x FROM collections WHERE id=? LIMIT 1", [id]).isEmpty == false
    }

    // MARK: - Елементи

    func items(collection: String) -> [Item] {
        let sql = """
        SELECT id, collection, source_id, title, subtitle, ord
        FROM items WHERE collection=? ORDER BY ord, source_id
        """
        return db.query(sql, [collection]).map { row in
            Item(id: row.int("id"),
                 collection: row.string("collection"),
                 sourceID: row.string("source_id"),
                 title: row.string("title"),
                 subtitle: row.string("subtitle"),
                 ord: row.int("ord"))
        }
    }

    func item(id: Int) -> Item? {
        let sql = "SELECT id, collection, source_id, title, subtitle, ord FROM items WHERE id=? LIMIT 1"
        return db.query(sql, [id]).first.map { row in
            Item(id: row.int("id"),
                 collection: row.string("collection"),
                 sourceID: row.string("source_id"),
                 title: row.string("title"),
                 subtitle: row.string("subtitle"),
                 ord: row.int("ord"))
        }
    }

    // MARK: - Текстове и медия

    func texts(itemID: Int) -> [TextBlock] {
        let sql = """
        SELECT variant_no, heading, body FROM texts
        WHERE item_id=? ORDER BY variant_no
        """
        return db.query(sql, [itemID]).map { row in
            TextBlock(variantNo: row.int("variant_no"),
                      heading: row.string("heading"),
                      body: row.string("body"))
        }
    }

    func media(itemID: Int) -> [MediaItem] {
        let sql = "SELECT path, bytes FROM media WHERE item_id=? ORDER BY id"
        return db.query(sql, [itemID]).map { row in
            MediaItem(path: row.string("path"), bytes: row.int("bytes"))
        }
    }

    // MARK: - Ноти към песните

    /// Относителен път до PDF нотите за песен (по ID в `music_sqlite.db`).
    func notesMediaPath(forSongID songID: Int) -> String? {
        let sql = """
        SELECT m.path FROM song_notes sn
        JOIN items i ON i.collection='noti' AND i.source_id = sn.noti_source_id
        JOIN media m ON m.item_id = i.id
        WHERE sn.song_id=? AND lower(m.path) LIKE '%.pdf'
        LIMIT 1
        """
        return db.query(sql, [songID]).first?.string("path")
    }

    /// Песни, за които има ноти, но няма аудио (няма запис в `song_notes`).
    func notesOnlyItems() -> [Item] {
        let sql = """
        SELECT id, collection, source_id, title, subtitle, ord
        FROM items
        WHERE collection='noti'
          AND source_id NOT IN (SELECT noti_source_id FROM song_notes)
        ORDER BY ord, source_id
        """
        return db.query(sql).map { row in
            Item(id: row.int("id"),
                 collection: row.string("collection"),
                 sourceID: row.string("source_id"),
                 title: row.string("title"),
                 subtitle: row.string("subtitle"),
                 ord: row.int("ord"))
        }
    }

    /// Търсене в допълнителните текстове (FTS5).
    func search(query: String, limit: Int = 50) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let escaped = q.replacingOccurrences(of: "\"", with: "")
        let sql = """
        SELECT i.id, i.collection, i.source_id, i.title, i.subtitle, i.ord
        FROM search_fts f
        JOIN texts t ON t.id = f.rowid
        JOIN items i ON i.id = t.item_id
        WHERE search_fts MATCH ?
        ORDER BY i.collection, i.ord
        LIMIT \(limit)
        """
        return db.query(sql, ["\"\(escaped)\""]).map { row in
            Item(id: row.int("id"),
                 collection: row.string("collection"),
                 sourceID: row.string("source_id"),
                 title: row.string("title"),
                 subtitle: row.string("subtitle"),
                 ord: row.int("ord"))
        }
    }

    // MARK: - Търсене за екрана „Търсене“ (SearchHit с маркиране)

    /// Търсене в допълнителните текстове (FTS5) → `SearchHit` с ръчно изчислени попадения
    /// (FTS5 `offsets()` няма; ползваме `range(of:)` за маркирането).
    func searchHits(query: String, mode: BesediStore.SearchMode, limit: Int = 50) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let expr = BesediStore.ftsExpression(query: q, mode: mode)
        guard !expr.isEmpty else { return [] }
        let sql = """
        SELECT i.id, i.title, t.body
        FROM search_fts f
        JOIN texts t ON t.id = f.rowid
        JOIN items i ON i.id = t.item_id
        WHERE search_fts MATCH ?
        ORDER BY bm25(search_fts)
        LIMIT \(limit)
        """
        let terms = Self.searchTerms(from: q, mode: mode)
        return db.query(sql, [expr]).map { row in
            let id = row.int("id")
            let title = row.string("title")
            let body = row.string("body")
            var matches: [TextMatch] = []
            if !terms.isEmpty {
                matches.append(contentsOf: Self.matchOffsets(in: title, terms: terms, column: 1))
                matches.append(contentsOf: Self.matchOffsets(in: body, terms: terms, column: 2))
            }
            return SearchHit(id: "extra-\(id)",
                             columns: ["ID": String(id), "Title": title, "Text": body],
                             offsetsRaw: "",
                             matches: matches)
        }
    }

    private static func searchTerms(from q: String, mode: BesediStore.SearchMode) -> [String] {
        switch mode {
        case .fts:
            // Суровият FTS израз може да е сложен — не гадаем какво да маркираме.
            return []
        case .exactPhrase:
            let s = q.replacingOccurrences(of: "\"", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? [] : [s]
        default:
            return q.replacingOccurrences(of: "\"", with: " ")
                .split(whereSeparator: { $0.isWhitespace })
                .map(String.init)
                .filter { !$0.isEmpty }
        }
    }

    /// Байтови отмествания (UTF-8) на всички срещания на термините в текста.
    private static func matchOffsets(in text: String, terms: [String], column: Int) -> [TextMatch] {
        guard !text.isEmpty else { return [] }
        var out: [TextMatch] = []
        for term in terms {
            var range = text.startIndex..<text.endIndex
            var found = 0
            while let r = text.range(of: term, options: [.caseInsensitive], range: range) {
                let off = text.utf8.distance(from: text.startIndex, to: r.lowerBound)
                let len = text.utf8.distance(from: r.lowerBound, to: r.upperBound)
                if len > 0 {
                    out.append(TextMatch(column: column, byteOffset: off, byteLength: len))
                }
                range = r.upperBound..<text.endIndex
                found += 1
                if found >= 60 { break }
            }
        }
        return out.sorted()
    }

    // MARK: - Стар правопис като версия на беседа

    /// `star_pravopis` source_id за беседа (или nil, ако няма стар правопис).
    func starSourceID(forBesedaRef ref: String) -> String? {
        db.query("SELECT star_source_id FROM beseda_alt WHERE beseda_ref=? LIMIT 1", [ref])
            .first?.string("star_source_id")
    }

    /// Текстът в стар правопис за този star source_id.
    func starText(sourceID: String) -> String {
        let sql = """
        SELECT t.body FROM texts t
        JOIN items i ON i.id = t.item_id
        WHERE i.collection='star_pravopis' AND i.source_id=?
        ORDER BY t.variant_no
        LIMIT 1
        """
        return db.query(sql, [sourceID]).first?.string("body") ?? ""
    }

    // MARK: - Библията на Учителя: съдържание

    struct BibleBook: Identifiable, Hashable {
        let id: String
        let section: String
        let title: String
        let page: Int
        let itemID: Int
    }

    func bibleTOC() -> [BibleBook] {
        let sql = """
        SELECT b.section AS section, b.book AS book, b.page AS page, i.id AS item_id
        FROM bible_toc b
        LEFT JOIN items i ON i.collection='bible_uchitelya' AND i.source_id = printf('%04d', b.page)
        ORDER BY b.page
        """
        return db.query(sql).map { row in
            BibleBook(id: row.string("section") + "|" + row.string("book"),
                      section: row.string("section"),
                      title: row.string("book"),
                      page: row.int("page"),
                      itemID: row.int("item_id"))
        }
    }

    /// SoundCloud записи за беседа (beseda_id = id от beinsa.bg/beseda.php?id=N).
    func besedaAudio(besedaID: Int) -> [BesedaAudio] {
        let sql = """
        SELECT url, COALESCE(label,'') AS label, duration FROM beseda_audio
        WHERE beseda_id=? ORDER BY id
        """
        return db.query(sql, [besedaID]).map { row in
            BesedaAudio(url: row.string("url"),
                        label: row.string("label"),
                        duration: row.optionalDouble("duration"))
        }
    }

    func biblePageItemID(page: Int) -> Int? {
        db.query("SELECT id FROM items WHERE collection='bible_uchitelya' AND source_id=? LIMIT 1",
                 [String(format: "%04d", page)]).first?.int("id")
    }
}
