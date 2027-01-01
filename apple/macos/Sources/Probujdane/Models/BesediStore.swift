import Foundation

/// Търсене в беседите (FTS4) + списъци и четене на беседи.
final class BesediStore {

    enum SearchMode: String, CaseIterable, Identifiable, Hashable {
        case everyWord
        case exactPhrase
        case near
        case fts
        case wholeWord

        var id: String { rawValue }

        var title: String {
            switch self {
            case .everyWord: return "Всяка дума"
            case .exactPhrase: return "Точна фраза"
            case .near: return "Думи в близост"
            case .fts: return "FTS заявка"
            case .wholeWord: return "Цялото слово"
            }
        }
    }

    enum SearchSource: String, CaseIterable, Identifiable, Hashable {
        case everywhere
        case allBesedi
        case beseda
        case molitvi
        case formuli
        case music
        case extra

        var id: String { rawValue }
        var title: String {
            switch self {
            case .everywhere: return "Навсякъде"
            case .allBesedi: return "Всички беседи"
            case .beseda: return "Една беседа"
            case .molitvi: return "Молитви"
            case .formuli: return "Формули"
            case .music: return "Музика"
            case .extra: return "Книги и архиви"
            }
        }
    }

    private let db: SQLiteDB

    init(db: SQLiteDB) {
        self.db = db
    }

    // MARK: - Списъци

    /// Списък с беседи от даден тип, подредени по дата.
    func list(type: BesediType) -> [BesedaSummary] {
        let sql = """
        SELECT Link, Name, Day_of_Month, Month_, Year_
        FROM table1
        WHERE Variant='1' AND (Type_1=? OR Type_2=? OR Type_3=? OR Type_4=?)
        ORDER BY CAST(Year_ AS int), CAST(Month_ AS int), CAST(Day_of_Month AS int)
        """
        let t = type.dbType
        return db.query(sql, [t, t, t, t]).map(Self.summary(from:))
    }

    /// Наличните години за даден тип.
    func years(type: BesediType) -> [Int] {
        let sql = """
        SELECT DISTINCT CAST(Year_ AS int) AS y
        FROM table1
        WHERE Variant='1' AND (Type_1=? OR Type_2=? OR Type_3=? OR Type_4=?)
        ORDER BY y
        """
        let t = type.dbType
        return db.query(sql, [t, t, t, t]).map { $0.int("y") }.filter { $0 > 0 }
    }

    private static func summary(from row: SQLiteRow) -> BesedaSummary {
        BesedaSummary(
            link: row.string("Link"),
            name: row.string("Name"),
            day: row.int("Day_of_Month"),
            month: row.int("Month_"),
            year: row.int("Year_")
        )
    }

    // MARK: - Една беседа

    /// Вариантите (1/2), налични за тази беседа.
    func variants(link: String, year: Int, month: Int, day: Int) -> [Int] {
        let sql = """
        SELECT Variant FROM table1
        WHERE Link=? AND Year_=? AND Month_=? AND Day_of_Month=?
        ORDER BY CAST(Variant AS int)
        """
        return db.query(sql, [link, String(year), String(month), String(day)])
            .map { $0.int("Variant") }
            .filter { $0 > 0 }
    }

    /// Пълна беседа с текстове и картинки.
    func detail(link: String, year: Int, month: Int, day: Int, variant: Int) -> BesedaDetail? {
        let sql = """
        SELECT * FROM table1
        WHERE Link=? AND Year_=? AND Month_=? AND Day_of_Month=? AND Variant=?
        LIMIT 1
        """
        guard let row = db.query(sql, [link, String(year), String(month), String(day), String(variant)]).first else {
            return nil
        }
        let numberImages = max(0, min(68, row.int("Number_of_Images")))
        var blocks: [BesedaBlock] = []
        var blockID = 0

        // Text1
        blocks.append(BesedaBlock(id: blockID, textNumber: 1, text: row.string("Text1"), imageName: ""))
        blockID += 1

        // За всяка картинка: ImageN + следващия текст Text(N+1)
        if numberImages > 0 {
            for i in 1...numberImages {
                let imageName = row.string("Image\(i)")
                let text = row.string("Text\(i + 1)")
                if !imageName.isEmpty || !text.isEmpty {
                    blocks.append(BesedaBlock(id: blockID, textNumber: i + 1, text: text, imageName: imageName))
                    blockID += 1
                }
            }
        }

        return BesedaDetail(
            link: link,
            variant: variant,
            name: row.string("Name"),
            location: row.string("Location"),
            day: day, month: month, year: year,
            series: Self.series(row),
            blocks: blocks
        )
    }

    /// Поредицата на беседата: първата непразна от `Type_1..Type_4`.
    private static func series(_ row: SQLiteRow) -> String {
        for col in ["Type_1", "Type_2", "Type_3", "Type_4"] {
            let v = row.string(col).trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { return v }
        }
        return ""
    }

    /// Кандидати за файлово име на картинка от колона `ImageN`.
    ///
    /// В базата имената са с оригиналния си вид (главни букви, URL escaping като
    /// `%20`/`%2C`), а архивът `besedi_pictures/` ги съдържа с малки букви, а
    /// разширението понякога е `.JPG`, понякога `.jpg`. iOS файловата система е
    /// case-sensitive (затова на iOS картинките липсваха), затова връщаме всички
    /// варианти и избираме първия съществуващ файл.
    static func pictureFileNames(from original: String) -> [String] {
        let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 4 else { return trimmed.isEmpty ? [] : [trimmed] }
        let main = String(trimmed.dropLast(4)).lowercased()
        let ext = String(trimmed.suffix(3))
        var m = main
        m = m.replacingOccurrences(of: "%20", with: "_s0p_")
        m = m.replacingOccurrences(of: "%2c", with: "_comma_")
        m = m.replacingOccurrences(of: "-", with: "_dash_")
        m = m.replacingOccurrences(of: ".", with: "_dot_")
        m = m.replacingOccurrences(of: " ", with: "_s0p_")
        m = m.replacingOccurrences(of: "(", with: "_obrack_")
        m = m.replacingOccurrences(of: ")", with: "_cbrack_")
        m = m.replacingOccurrences(of: "+", with: "_plus_")
        m = m.replacingOccurrences(of: ",", with: "_comma_")
        let base = "img_probuj_" + m
        let lowerExt = ext.lowercased()
        var names = [base + "." + ext]
        if lowerExt != ext { names.append(base + "." + lowerExt) }
        return names
    }

    /// Първият кандидат (за съвместимост).
    static func pictureFileName(from original: String) -> String {
        pictureFileNames(from: original).first ?? original
    }

    // MARK: - Търсене

    /// Загражда всеки термин в кавички — иначе FTS4 се чупи от `"`, `*`, `:`, `-`, `OR`.
    private static func quotedTerms(_ q: String) -> String {
        q.split(whereSeparator: { $0.isWhitespace })
            .map { term -> String in
                let cleaned = String(term).replacingOccurrences(of: "\"", with: "")
                return "\"\(cleaned)\""
            }
            .joined(separator: " ")
    }

    /// Превръща заявката според режима в FTS израз (както Android `SearchMenuActivity`).
    static func ftsExpression(query: String, mode: SearchMode) -> String {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return "" }
        switch mode {
        case .everyWord, .wholeWord:
            return Self.quotedTerms(q)
        case .exactPhrase:
            let escaped = q.replacingOccurrences(of: "\"", with: "")
            return "\"\(escaped)\""
        case .near:
            let words = q.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard words.count >= 2 else { return q }
            return words.joined(separator: " NEAR/300 ")
        case .fts:
            return q
        }
    }

    func search(query: String, mode: SearchMode, limit: Int = 50) -> [SearchHit] {
        let expr = Self.ftsExpression(query: query, mode: mode)
        guard !expr.isEmpty else { return [] }

        let sql = """
        SELECT offsets(table1) AS offs, * FROM table1
        WHERE table1 MATCH ?
        ORDER BY CAST(length(offs) AS int) DESC
        LIMIT \(limit)
        """
        var hits = db.query(sql, [expr]).compactMap(Self.hit(from:))

        if mode == .wholeWord {
            // „Цялото слово“: първо повече попадения.
            hits.sort { $0.matches.count > $1.matches.count }
        }
        return hits
    }

    /// Търсене в конкретна беседа.
    func search(inBeseda link: String, year: Int, month: Int, day: Int, variant: Int,
                query: String, mode: SearchMode, limit: Int = 200) -> [TextMatch] {
        let expr = Self.ftsExpression(query: query, mode: mode)
        guard !expr.isEmpty else { return [] }

        let sql = """
        SELECT offsets(table1) AS offs, * FROM table1
        WHERE Link=? AND Year_=? AND Month_=? AND Day_of_Month=? AND Variant=?
          AND table1 MATCH ?
        ORDER BY CAST(length(offs) AS int) DESC
        LIMIT \(limit)
        """
        let rows = db.query(sql, [link, String(year), String(month), String(day), String(variant), expr])
        var result: [TextMatch] = []
        for row in rows {
            result.append(contentsOf: Self.parseOffsets(row.string("offs")).filter { Self.isBesediColumn($0.column) })
        }
        return result.sorted()
    }

    /// Търсене в произволна FTS таблица с колони ID, Title, Text (молитви/формули/музика).
    func searchSimple(db simpleDB: SQLiteDB, query: String, mode: SearchMode, limit: Int = 50) -> [SearchHit] {
        let expr = Self.ftsExpression(query: query, mode: mode)
        guard !expr.isEmpty else { return [] }
        let sql = """
        SELECT offsets(table1) AS offs, * FROM table1
        WHERE table1 MATCH ?
        ORDER BY CAST(length(offs) AS int) DESC
        LIMIT \(limit)
        """
        return simpleDB.query(sql, [expr]).compactMap(Self.hit(from:))
    }

    static func hit(from row: SQLiteRow) -> SearchHit? {
        let offs = row.string("offs")
        guard !offs.isEmpty else { return nil }
        let matches = parseOffsets(offs).filter { isBesediColumn($0.column) }
        guard !matches.isEmpty else { return nil }
        let id = "\(row.string("Link"))|\(row.int("Year_"))-\(row.int("Month_"))-\(row.int("Day_of_Month"))|\(row.int("Variant"))|\(row.string("ID"))"
        return SearchHit(id: id, columns: row.stringColumns(), offsetsRaw: offs, matches: matches)
    }

    /// Само колони, които се показват в резултатите: `Name` (6) и четните `TextN` ≥ 14
    /// (същата филтрация като Android `SearchMenuActivity.getOffsets`).
    static func isBesediColumn(_ c: Int) -> Bool {
        c == 6 || (c >= 14 && c % 2 == 0)
    }

    /// Разчита `offsets(table1)` → групи от 4 числа: колона, номер на термин, байт, дължина.
    /// Всяка група е едно попадение (виж Android `getOffsets`).
    static func parseOffsets(_ raw: String) -> [TextMatch] {
        let numbers = raw.split(separator: " ").compactMap { Int($0) }
        guard numbers.count >= 4 else { return [] }
        var matches: [TextMatch] = []
        var i = 0
        while i + 3 < numbers.count {
            let column = numbers[i]
            let byteOffset = numbers[i + 2]
            let byteLength = numbers[i + 3]
            matches.append(TextMatch(column: column, byteOffset: byteOffset, byteLength: byteLength))
            i += 4
        }
        return matches
    }

    /// Колоната, в която е попадението, във формат на FTS offsets.
    static func columnName(forOffsetColumn c: Int) -> String {
        if c == 6 { return "Name" }
        if c >= 14 && c % 2 == 0 {
            let n = (c - 12) / 2
            return "Text\(n)"
        }
        return "col\(c)"
    }
}

extension SQLiteRow {
    /// Всички колони като речник (за SearchHit).
    func stringColumns() -> [String: String] {
        var dict: [String: String] = [:]
        for (name, idx) in columns {
            dict[name] = string(at: idx)
        }
        return dict
    }
}
