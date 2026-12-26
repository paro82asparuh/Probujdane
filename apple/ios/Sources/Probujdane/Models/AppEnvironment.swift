import Foundation
import Combine

/// Държи отворените бази и stores; преотваря ги, когато данните станат готови.
@MainActor
final class AppEnvironment: ObservableObject {

    let data: DataStore
    let settings: AppSettings
    let playlists: PlaylistStore
    let player: AudioPlayer
    let musicDownloads = MusicDownloadManager()

    @Published private(set) var besedi: BesediStore?
    @Published private(set) var music: MusicStore?
    @Published private(set) var books: BookStore?
    @Published private(set) var loadError: String?

    private var openedDatabases: [SQLiteDB] = []

    init() {
        let data = DataStore()
        self.data = data
        self.settings = AppSettings()
        self.playlists = PlaylistStore(directory: data.dataDirectory)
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
        } catch {
            loadError = error.localizedDescription
            closeStores()
        }
    }

    private func closeStores() {
        besedi = nil
        music = nil
        books = nil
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
