import Foundation
import Combine

/// Цел на бележка/любим (универсален ключ).
struct NoteTarget: Identifiable, Hashable {
    let kind: String
    let ref: String
    let title: String

    var id: String { "\(kind)|\(ref)" }
}

/// Потребителски данни: любими и бележки. Живее в backed-up папка
/// (`ProbujdaneUser`), затова влиза в iCloud/iTunes backup.
final class UserStore: ObservableObject {

    struct Favorite: Identifiable, Hashable {
        let kind: String
        let ref: String
        let title: String
        let subtitle: String
        let createdAt: Double
        var id: String { "\(kind)|\(ref)" }
    }

    struct Note: Identifiable, Hashable {
        let id: Int
        let kind: String
        let ref: String
        let title: String
        let body: String
        let createdAt: Double
        let updatedAt: Double
    }

    /// Маркер (отметка) върху част от текст: цвят + по избор бележка.
    struct Highlight: Identifiable, Hashable {
        let id: Int
        let kind: String
        let ref: String
        let title: String      // заглавие на беседата/книгата
        let block: Int         // номер на текстовия блок (textNumber)
        let start: Int         // отстъп в знаци (Character) в текста на блока
        let length: Int
        let text: String       // самият маркиран текст
        let color: String      // yellow | green | blue | pink | purple
        let note: String
        let createdAt: Double
        let updatedAt: Double
    }

    enum Kind {
        static let beseda = "beseda"
        static let song = "song"
        static let extra = "extra"
        static let simple = "simple"

        static let titles: [(id: String, title: String)] = [
            (beseda, "Беседи"),
            (song, "Песни"),
            (extra, "Книги и архиви"),
            (simple, "Молитви и формули"),
        ]

        static func title(for kind: String) -> String {
            titles.first { $0.id == kind }?.title ?? kind
        }
    }

    @Published private(set) var favorites: [Favorite] = []
    @Published private(set) var notes: [Note] = []
    @Published private(set) var highlights: [Highlight] = []

    private var db: SQLiteDB?
    private let directory: URL

    init(directory: URL) {
        self.directory = directory
        open()
    }

    private func open() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("userdata_sqlite.db")
        do {
            let database = try SQLiteDB(path: url.path, readOnly: false)
            db = database
            db?.exec("""
            CREATE TABLE IF NOT EXISTS favorites (
                kind TEXT NOT NULL,
                ref TEXT NOT NULL,
                title TEXT,
                subtitle TEXT,
                created_at REAL NOT NULL,
                PRIMARY KEY (kind, ref)
            )
            """)
            db?.exec("""
            CREATE TABLE IF NOT EXISTS notes (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                kind TEXT NOT NULL,
                ref TEXT NOT NULL,
                title TEXT,
                body TEXT NOT NULL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            )
            """)
            db?.exec("""
            CREATE TABLE IF NOT EXISTS highlights (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                kind TEXT NOT NULL,
                ref TEXT NOT NULL,
                title TEXT,
                block INTEGER NOT NULL,
                start INTEGER NOT NULL,
                length INTEGER NOT NULL,
                text TEXT NOT NULL,
                color TEXT NOT NULL,
                note TEXT NOT NULL DEFAULT '',
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            )
            """)
            reload()
        } catch {
            db = nil
        }
    }

    /// Замества базата с данни от резервно копие и я пре-отваря.
    func replaceDatabase(with data: Data) {
        db?.close()
        db = nil
        let url = directory.appendingPathComponent("userdata_sqlite.db")
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        open()
    }

    /// Пре-отворява базата (напр. след изтриване/възстановяване на данни).
    func reopen() {
        db?.close()
        db = nil
        favorites = []
        notes = []
        highlights = []
        open()
    }

    private func reload() {
        guard let db else { favorites = []; notes = []; highlights = []; return }
        favorites = db.query("SELECT kind, ref, title, subtitle, created_at FROM favorites ORDER BY created_at DESC")
            .map { row in
                Favorite(kind: row.string("kind"), ref: row.string("ref"),
                         title: row.string("title"), subtitle: row.string("subtitle"),
                         createdAt: Self.double(row, "created_at"))
            }
        notes = db.query("SELECT id, kind, ref, title, body, created_at, updated_at FROM notes ORDER BY updated_at DESC")
            .map { row in
                Note(id: row.int("id"), kind: row.string("kind"), ref: row.string("ref"),
                     title: row.string("title"), body: row.string("body"),
                     createdAt: Self.double(row, "created_at"), updatedAt: Self.double(row, "updated_at"))
            }
        highlights = db.query("""
            SELECT id, kind, ref, title, block, start, length, text, color, note, created_at, updated_at
            FROM highlights ORDER BY created_at DESC
            """).map { row in
            Highlight(id: row.int("id"), kind: row.string("kind"), ref: row.string("ref"),
                      title: row.string("title"), block: row.int("block"),
                      start: row.int("start"), length: row.int("length"),
                      text: row.string("text"), color: row.string("color"),
                      note: row.string("note"),
                      createdAt: Self.double(row, "created_at"),
                      updatedAt: Self.double(row, "updated_at"))
        }
    }

    // MARK: - Маркери (отметки)

    func highlightsFor(kind: String, ref: String, block: Int? = nil) -> [Highlight] {
        highlights.filter { $0.kind == kind && $0.ref == ref && (block == nil || $0.block == block) }
    }

    @discardableResult
    func addHighlight(kind: String, ref: String, title: String, block: Int,
                      start: Int, length: Int, text: String, color: String, note: String = "") -> Int? {
        guard let db else { return nil }
        let now = Date().timeIntervalSince1970
        db.exec("""
            INSERT INTO highlights (kind, ref, title, block, start, length, text, color, note, created_at, updated_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?)
            """, [kind, ref, title, block, start, length, text, color, note, now, now])
        reload()
        return highlights.first { $0.kind == kind && $0.ref == ref && $0.block == block && $0.start == start }?.id
    }

    func updateHighlight(id: Int, color: String? = nil, note: String? = nil) {
        guard let db, let h = highlights.first(where: { $0.id == id }) else { return }
        db.exec("UPDATE highlights SET color=?, note=?, updated_at=? WHERE id=?",
                [color ?? h.color, note ?? h.note, Date().timeIntervalSince1970, id])
        reload()
    }

    func deleteHighlight(id: Int) {
        db?.exec("DELETE FROM highlights WHERE id=?", [id])
        reload()
    }

    private static func double(_ row: SQLiteRow, _ column: String) -> Double {
        guard let idx = row.columns[column], idx < row.values.count else { return 0 }
        switch row.values[idx] {
        case let d as Double: return d
        case let i as Int: return Double(i)
        case let s as String: return Double(s) ?? 0
        default: return 0
        }
    }

    // MARK: - Любими

    func isFavorite(kind: String, ref: String) -> Bool {
        favorites.contains { $0.kind == kind && $0.ref == ref }
    }

    func toggleFavorite(kind: String, ref: String, title: String, subtitle: String = "") {
        guard let db else { return }
        if isFavorite(kind: kind, ref: ref) {
            db.exec("DELETE FROM favorites WHERE kind=? AND ref=?", [kind, ref])
        } else {
            db.exec("INSERT OR REPLACE INTO favorites (kind, ref, title, subtitle, created_at) VALUES (?,?,?,?,?)",
                    [kind, ref, title, subtitle, Date().timeIntervalSince1970])
        }
        reload()
    }

    func removeFavorite(kind: String, ref: String) {
        db?.exec("DELETE FROM favorites WHERE kind=? AND ref=?", [kind, ref])
        reload()
    }

    // MARK: - Бележки

    func notes(kind: String, ref: String) -> [Note] {
        notes.filter { $0.kind == kind && $0.ref == ref }
    }

    @discardableResult
    func saveNote(kind: String, ref: String, title: String, body: String) -> Int? {
        guard let db else { return nil }
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date().timeIntervalSince1970
        if let existing = notes(kind: kind, ref: ref).first {
            if text.isEmpty {
                db.exec("DELETE FROM notes WHERE id=?", [existing.id])
                reload()
                return nil
            }
            db.exec("UPDATE notes SET body=?, title=?, updated_at=? WHERE id=?",
                    [text, title, now, existing.id])
            reload()
            return existing.id
        }
        guard !text.isEmpty else { return nil }
        db.exec("INSERT INTO notes (kind, ref, title, body, created_at, updated_at) VALUES (?,?,?,?,?,?)",
                [kind, ref, title, text, now, now])
        reload()
        return notes.first { $0.kind == kind && $0.ref == ref }?.id
    }

    func deleteNote(id: Int) {
        db?.exec("DELETE FROM notes WHERE id=?", [id])
        reload()
    }

    func note(id: Int) -> Note? {
        notes.first { $0.id == id }
    }

    // MARK: - Помощни ключове

    static func besedaRef(_ summary: BesedaSummary) -> String {
        "\(summary.link)|\(summary.year)|\(summary.month)|\(summary.day)"
    }

    static func besedaSummary(from ref: String, title: String) -> BesedaSummary? {
        let parts = ref.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 4,
              let y = Int(parts[1]), let m = Int(parts[2]), let d = Int(parts[3]) else { return nil }
        return BesedaSummary(link: String(parts[0]), name: title, day: d, month: m, year: y)
    }

    static func simpleRef(_ source: SimpleSource, id: Int) -> String {
        "\(source.rawValue)|\(id)"
    }

    static func noteTarget(for note: Note) -> NoteTarget {
        NoteTarget(kind: note.kind, ref: note.ref, title: note.title)
    }
}
