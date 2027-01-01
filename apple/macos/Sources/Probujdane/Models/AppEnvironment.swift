import Foundation
import Combine

/// Държи отворените бази и stores; преотваря ги, когато данните станат готови.
@MainActor
final class AppEnvironment: ObservableObject {

    let data: DataStore
    let settings: AppSettings
    let playlists: PlaylistStore
    let user: UserStore
    let player: AudioPlayer
    let musicDownloads = MusicDownloadManager()
    let soundcloud = SoundCloudPlayer()

    @Published private(set) var besedi: BesediStore?
    @Published private(set) var music: MusicStore?
    @Published private(set) var books: BookStore?
    @Published private(set) var extra: ExtraStore?
    @Published private(set) var loadError: String?

    private var openedDatabases: [SQLiteDB] = []

    init() {
        let data = DataStore()
        self.data = data
        self.settings = AppSettings()
        // Плейлистите вече са в backed-up `ProbujdaneUser`; при ъпгрейд местим стария файл.
        let userDir = data.userDirectory
        let oldPlaylists = data.dataDirectory.appendingPathComponent("playlists_sqlite.db")
        let newPlaylists = userDir.appendingPathComponent("playlists_sqlite.db")
        if !FileManager.default.fileExists(atPath: newPlaylists.path),
           FileManager.default.fileExists(atPath: oldPlaylists.path) {
            try? FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)
            try? FileManager.default.moveItem(at: oldPlaylists, to: newPlaylists)
        }
        self.playlists = PlaylistStore(directory: userDir)
        self.user = UserStore(directory: userDir)
        self.player = AudioPlayer(dataDirectory: data.dataDirectory)
        openStoresIfReady()
    }

    /// Вика се при промяна на `data.state` (напр. `.onChange` в ContentView).
    func openStoresIfReady() {
        guard data.state.isReady else {
            closeStores()
            return
        }
        if besedi != nil && music != nil && books != nil { return }

        do {
            let besediDB = try SQLiteDB(path: data.databaseURL("besedi_sqlite.db").path)
            let musicDB = try SQLiteDB(path: data.databaseURL("music_sqlite.db").path)
            let naukaDB = try SQLiteDB(path: data.databaseURL("nauka_vyzpitanie_sqlite.db").path)
            let zavetDB = try SQLiteDB(path: data.databaseURL("zavet_sqlite.db").path)
            let molitviDB = try SQLiteDB(path: data.databaseURL("molitvi_sqlite.db").path)
            let formuliDB = try SQLiteDB(path: data.databaseURL("formuli_sqlite.db").path)

            openedDatabases = [besediDB, musicDB, naukaDB, zavetDB, molitviDB, formuliDB]
            besedi = BesediStore(db: besediDB)
            music = MusicStore(db: musicDB)
            books = BookStore(naukaDB: naukaDB, zavetDB: zavetDB, molitviDB: molitviDB, formuliDB: formuliDB)
            loadError = nil
            openExtraIfReady()
        } catch {
            loadError = error.localizedDescription
            closeStores()
        }
    }

    /// Отваря допълнителния архив (beinsabg_extra.db), ако е наличен.
    func openExtraIfReady() {
        guard data.state.isReady, extra == nil else { return }
        let url = data.databaseURL("beinsabg_extra.db")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        if let db = try? SQLiteDB(path: url.path) {
            openedDatabases.append(db)
            extra = ExtraStore(db: db)
        }
    }

    private func closeStores() {
        besedi = nil
        music = nil
        books = nil
        extra = nil
        openedDatabases.forEach { $0.close() }
        openedDatabases = []
    }

    func refreshAfterDataChange() {
        if data.state.isReady {
            openStoresIfReady()
        } else {
            closeStores()
            player.stop()
        }
    }
}
