import Foundation
import SQLite3

/// SQLite C API wrapper. Read-only by default; one connection guarded by a lock.
final class SQLiteDB: @unchecked Sendable {

    struct Error: LocalizedError {
        let code: Int32
        let message: String
        var errorDescription: String? { "SQLite error \(code): \(message)" }
    }

    private var handle: OpaquePointer?
    private let lock = NSRecursiveLock()
    let path: String

    init(path: String, readOnly: Bool = true) throws {
        var h: OpaquePointer?
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        let rc = sqlite3_open_v2(path, &h, flags, nil)
        guard rc == SQLITE_OK, let db = h else {
            let msg = h.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open database"
            if let h { sqlite3_close(h) }
            throw Error(code: rc, message: msg)
        }
        handle = db
        self.path = path
        sqlite3_busy_timeout(db, 5000)
    }

    deinit {
        if let handle { sqlite3_close(handle) }
    }

    func close() {
        lock.lock(); defer { lock.unlock() }
        if let handle { sqlite3_close(handle); self.handle = nil }
    }

    // MARK: - Query

    func query(_ sql: String, _ params: [Any?] = []) -> [SQLiteRow] {
        lock.lock(); defer { lock.unlock() }
        guard let db = handle else { return [] }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let st = stmt else {
            return []
        }
        defer { sqlite3_finalize(st) }
        bind(params, to: st)

        let count = Int(sqlite3_column_count(st))
        var names: [String: Int] = [:]
        for i in 0..<count {
            if let c = sqlite3_column_name(st, Int32(i)) {
                names[String(cString: c)] = i
            }
        }

        var rows: [SQLiteRow] = []
        while true {
            let step = sqlite3_step(st)
            if step == SQLITE_ROW {
                var values: [Any?] = []
                values.reserveCapacity(count)
                for i in 0..<count {
                    let idx = Int32(i)
                    switch sqlite3_column_type(st, idx) {
                    case SQLITE_TEXT:
                        if let p = sqlite3_column_text(st, idx) {
                            values.append(String(cString: p))
                        } else {
                            values.append("")
                        }
                    case SQLITE_INTEGER:
                        values.append(Int(sqlite3_column_int64(st, idx)))
                    case SQLITE_FLOAT:
                        values.append(sqlite3_column_double(st, idx))
                    case SQLITE_BLOB:
                        let len = Int(sqlite3_column_bytes(st, idx))
                        if let p = sqlite3_column_blob(st, idx), len > 0 {
                            values.append(Data(bytes: p, count: len))
                        } else {
                            values.append(Data())
                        }
                    default:
                        values.append(nil)
                    }
                }
                rows.append(SQLiteRow(values: values, columns: names))
            } else if step == SQLITE_DONE {
                break
            } else {
                break
            }
        }
        return rows
    }

    /// First column of the first row, as Int.
    func scalarInt(_ sql: String, _ params: [Any?] = []) -> Int {
        guard let row = query(sql, params).first else { return 0 }
        if let i = row.values.first as? Int { return i }
        if let s = row.values.first as? String { return Int(s) ?? 0 }
        return 0
    }

    @discardableResult
    func exec(_ sql: String, _ params: [Any?] = []) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let db = handle else { return false }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let st = stmt else {
            return false
        }
        defer { sqlite3_finalize(st) }
        bind(params, to: st)
        return sqlite3_step(st) == SQLITE_DONE
    }

    func quickCheck() -> Bool {
        query("PRAGMA quick_check").first?.string(at: 0).lowercased() == "ok"
    }

    // MARK: - Binding

    private func bind(_ params: [Any?], to st: OpaquePointer) {
        for (i, value) in params.enumerated() {
            let idx = Int32(i + 1)
            switch value {
            case nil:
                sqlite3_bind_null(st, idx)
            case let s as String:
                sqlite3_bind_text(st, idx, s, -1, SQLITE_TRANSIENT)
            case let n as Int:
                sqlite3_bind_int64(st, idx, Int64(n))
            case let n as Int64:
                sqlite3_bind_int64(st, idx, n)
            case let d as Double:
                sqlite3_bind_double(st, idx, d)
            case let d as Data:
                _ = d.withUnsafeBytes { buf in
                    sqlite3_bind_blob(st, idx, buf.baseAddress, Int32(d.count), SQLITE_TRANSIENT)
                }
            default:
                sqlite3_bind_text(st, idx, String(describing: value!), -1, SQLITE_TRANSIENT)
            }
        }
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

struct SQLiteRow {
    let values: [Any?]
    let columns: [String: Int]

    func isNull(at index: Int) -> Bool {
        guard index >= 0, index < values.count else { return true }
        return values[index] == nil
    }

    func string(at index: Int) -> String {
        guard index >= 0, index < values.count else { return "" }
        switch values[index] {
        case let s as String: return s
        case let n as Int: return String(n)
        case let d as Double: return String(d)
        case nil: return ""
        default: return ""
        }
    }

    func int(at index: Int) -> Int {
        guard index >= 0, index < values.count else { return 0 }
        switch values[index] {
        case let n as Int: return n
        case let s as String: return Int(s.trimmingCharacters(in: .whitespaces)) ?? 0
        case let d as Double: return Int(d)
        default: return 0
        }
    }

    func string(_ column: String) -> String {
        guard let i = columns[column] else { return "" }
        return string(at: i)
    }

    func int(_ column: String) -> Int {
        guard let i = columns[column] else { return 0 }
        return int(at: i)
    }

    func optionalDouble(_ column: String) -> Double? {
        guard let i = columns[column], i >= 0, i < values.count else { return nil }
        if let d = values[i] as? Double { return d }
        if let n = values[i] as? Int { return Double(n) }
        return nil
    }
}
