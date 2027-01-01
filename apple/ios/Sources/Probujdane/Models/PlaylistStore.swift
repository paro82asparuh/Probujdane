import Foundation
import Combine

/// Потребителски плейлисти (SQLite) + вградените два плейлиста за паневритмия.
@MainActor
final class PlaylistStore: ObservableObject {

    @Published private(set) var playlists: [Playlist] = []

    private var db: SQLiteDB?
    private let directory: URL

    static let panevritmiaPlaylistID = 1
    static let panevritmiaInstrumentalPlaylistID = 2

    init(directory: URL) {
        self.directory = directory
        open()
    }

    private func open() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("playlists_sqlite.db")
        do {
            let database = try SQLiteDB(path: url.path, readOnly: false)
            db = database
            createSchemaIfNeeded()
            seedDefaultsIfNeeded()
            reload()
        } catch {
            db = nil
        }
    }

    /// Замества плейлистите с данни от резервно копие и я пре-отваря.
    func replaceDatabase(with data: Data) {
        db?.close()
        db = nil
        let url = directory.appendingPathComponent("playlists_sqlite.db")
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
        open()
    }

    /// Пре-отворява базата (напр. след изтриване на данните в Настройки).
    func reopen() {
        db?.close()
        db = nil
        playlists = []
        open()
    }

    private func createSchemaIfNeeded() {
        guard let db else { return }
        db.exec("""
        CREATE TABLE IF NOT EXISTS table1 (
            ID VARCHAR(32000),
            Name VARCHAR(32000),
            Songs VARCHAR(32000),
            PlayType VARCHAR(32000)
        )
        """)
    }

    /// Първите два плейлиста са като на Android: Паневритмия (вокал/инструментал).
    private func seedDefaultsIfNeeded() {
        guard let db else { return }
        let count = db.scalarInt("SELECT COUNT(*) FROM table1")
        guard count == 0 else { return }
        let songs = Array(150...170)
        insert(id: Self.panevritmiaPlaylistID, name: "Паневритмия", songs: songs, types: songs.map { _ in .vocal })
        insert(id: Self.panevritmiaInstrumentalPlaylistID, name: "Паневритмия Инструментал",
               songs: songs, types: songs.map { _ in .instrumental })
    }

    private func insert(id: Int, name: String, songs: [Int], types: [PlayType]) {
        guard let db else { return }
        db.exec("INSERT INTO table1 (ID, Name, Songs, PlayType) VALUES (?, ?, ?, ?)", [
            String(id), name, Self.encodeSongs(songs), Self.encodeTypes(types)
        ])
    }

    // MARK: - Четене

    func reload() {
        guard let db else { playlists = []; return }
        let rows = db.query("SELECT ID, Name, Songs, PlayType FROM table1 ORDER BY CAST(ID AS int)")
        playlists = rows.map { row in
            Playlist(
                id: row.int("ID"),
                name: row.string("Name"),
                songs: Self.decodeSongs(row.string("Songs")),
                playTypes: Self.decodeTypes(row.string("PlayType"), count: Self.decodeSongs(row.string("Songs")).count)
            )
        }
    }

    func playlist(id: Int) -> Playlist? {
        playlists.first { $0.id == id }
    }

    // MARK: - Промени

    @discardableResult
    func createPlaylist(name: String) -> Playlist? {
        guard let db else { return nil }
        let nextID = (db.scalarInt("SELECT COALESCE(MAX(CAST(ID AS int)), 0) FROM table1")) + 1
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return nil }
        insert(id: nextID, name: cleanName, songs: [], types: [])
        reload()
        return playlists.first { $0.id == nextID }
    }

    func deletePlaylist(id: Int) {
        guard let db else { return }
        db.exec("DELETE FROM table1 WHERE ID=?", [String(id)])
        reload()
    }

    func renamePlaylist(id: Int, name: String) {
        guard let db else { return }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        db.exec("UPDATE table1 SET Name=? WHERE ID=?", [cleanName, String(id)])
        reload()
    }

    func updateSongs(playlistID: Int, songs: [Int], types: [PlayType]) {
        guard let db else { return }
        let normalized = Self.normalizeTypes(types, count: songs.count)
        db.exec("UPDATE table1 SET Songs=?, PlayType=? WHERE ID=?",
                [Self.encodeSongs(songs), Self.encodeTypes(normalized), String(playlistID)])
        reload()
    }

    func addSong(songID: Int, playType: PlayType, to playlistID: Int) {
        guard let playlist = playlist(id: playlistID) else { return }
        var songs = playlist.songs
        var types = playlist.playTypes
        songs.append(songID)
        types.append(playType)
        updateSongs(playlistID: playlistID, songs: songs, types: types)
    }

    func removeSong(at index: Int, from playlistID: Int) {
        guard let playlist = playlist(id: playlistID), playlist.songs.indices.contains(index) else { return }
        var songs = playlist.songs
        var types = playlist.playTypes
        songs.remove(at: index)
        if types.indices.contains(index) { types.remove(at: index) }
        updateSongs(playlistID: playlistID, songs: songs, types: types)
    }

    func removeSong(songID: Int, from playlistID: Int) {
        guard let playlist = playlist(id: playlistID) else { return }
        var songs: [Int] = []
        var types: [PlayType] = []
        for (i, s) in playlist.songs.enumerated() where s != songID {
            songs.append(s)
            types.append(i < playlist.playTypes.count ? playlist.playTypes[i] : .vocal)
        }
        updateSongs(playlistID: playlistID, songs: songs, types: types)
    }

    // MARK: - Кодиране

    static func encodeSongs(_ songs: [Int]) -> String {
        songs.map(String.init).joined(separator: " ")
    }

    static func decodeSongs(_ raw: String) -> [Int] {
        raw.split(whereSeparator: { $0.isWhitespace }).compactMap { Int($0) }
    }

    static func encodeTypes(_ types: [PlayType]) -> String {
        types.map { String($0.rawValue) }.joined(separator: " ")
    }

    static func decodeTypes(_ raw: String, count: Int) -> [PlayType] {
        var result = raw.split(whereSeparator: { $0.isWhitespace }).compactMap { Int($0) }.map { PlayType(rawValue: $0) ?? .vocal }
        if result.count < count { result.append(contentsOf: Array(repeating: .vocal, count: count - result.count)) }
        if result.count > count { result = Array(result.prefix(count)) }
        return result
    }

    static func normalizeTypes(_ types: [PlayType], count: Int) -> [PlayType] {
        var t = types
        if t.count < count { t.append(contentsOf: Array(repeating: .vocal, count: count - t.count)) }
        if t.count > count { t = Array(t.prefix(count)) }
        return t
    }
}
