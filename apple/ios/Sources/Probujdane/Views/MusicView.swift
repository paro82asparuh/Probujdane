import SwiftUI

/// Музика: песни, паневритмия, плейлисти.
struct MusicView: View {
    @EnvironmentObject private var env: AppEnvironment
    /// Пряко наблюдаване на плейъра — `env.player` промени не обновяват изгледа.
    @EnvironmentObject private var player: AudioPlayer

    @State private var section = 0
    @State private var songs: [Song] = []
    @State private var panevritmia: [Song] = []
    @State private var loading = true
    @State private var searchText = ""
    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""
    @State private var playChooser: PlayChoice?
    @State private var showPlayer = false
    @State private var noteOnly: [ExtraStore.Item] = []

    /// Песен, за която да изберем вокал/инструментал, преди да пуснем.
    private struct PlayChoice: Identifiable {
        let id = UUID()
        let song: Song
        let list: [Song]
        let index: Int
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Раздел", selection: $section) {
                Text("Песни").tag(0)
                Text("Паневритмия").tag(1)
                Text("Плейлисти").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Group {
                if loading {
                    ProgressView("Зареждане…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if env.music == nil {
                    ContentUnavailableView("Няма данни", systemImage: "music.note",
                                           description: Text("Базата с музика не е отворена."))
                } else {
                    switch section {
                    case 0:
                        songList(filteredSongs, searchable: true, withNoteOnly: true)
                    case 1:
                        songList(filteredPanevritmia, searchable: false)
                    default:
                        playlistsList
                    }
                }
            }
        }
        .navigationTitle("Музика")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic),
                    prompt: "Търсене на песен")
        .task { await load() }
        .task(id: env.extra != nil) {
            noteOnly = env.extra?.notesOnlyItems() ?? []
        }
        .alert("Нов плейлист", isPresented: $showNewPlaylist) {
            TextField("Име", text: $newPlaylistName)
            Button("Отказ", role: .cancel) { newPlaylistName = "" }
            Button("Създай") {
                _ = env.playlists.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
        } message: {
            Text("Въведете име на плейлиста.")
        }
        .confirmationDialog(
            playChooser.map { "Пусни „\($0.song.title)“ като" } ?? "Пусни като",
            isPresented: Binding(
                get: { playChooser != nil },
                set: { if !$0 { playChooser = nil } }
            ),
            titleVisibility: .visible,
            presenting: playChooser
        ) { choice in
            if choice.song.hasVocal {
                Button("Вокал") { start(choice, as: .vocal) }
            }
            if choice.song.hasInstrumental {
                Button("Инструментал") { start(choice, as: .instrumental) }
            }
            Button("Отказ", role: .cancel) { playChooser = nil }
        }
        .songPlayerCover(isPresented: $showPlayer)
    }

    // MARK: - Списъци

    private var filteredSongs: [Song] {
        filter(songs)
    }

    private var filteredPanevritmia: [Song] {
        section == 1 ? filter(panevritmia) : panevritmia
    }

    private func filter(_ list: [Song]) -> [Song] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return list }
        return list.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private func songList(_ list: [Song], searchable: Bool, withNoteOnly: Bool = false) -> some View {
        List {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, song in
                SongRow(
                    song: song,
                    isCurrent: player.currentSong?.id == song.id,
                    isPlaying: player.isPlaying && player.currentSong?.id == song.id,
                    onPlay: { play(song, from: list, at: index) },
                    onPlayAs: { type in play(song, as: type) },
                    onAddToPlaylist: { playlistID in add(song, to: playlistID) }
                )
            }
            if withNoteOnly && !filteredNoteOnly.isEmpty {
                Section {
                    ForEach(filteredNoteOnly) { item in
                        NavigationLink(value: Route.extraItem(item.id)) {
                            HStack(spacing: 12) {
                                Image(systemName: "music.note")
                                    .foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                    Text("ноти · без аудио")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                } header: {
                    Text("Само ноти (без аудио)")
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if list.isEmpty && (!withNoteOnly || filteredNoteOnly.isEmpty) {
                Text("Няма песни")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var filteredNoteOnly: [ExtraStore.Item] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return noteOnly }
        return noteOnly.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private var playlistsList: some View {
        List {
            Section {
                Button {
                    showNewPlaylist = true
                } label: {
                    Label("Нов плейлист", systemImage: "plus.circle.fill")
                }
            }
            Section {
                ForEach(env.playlists.playlists) { playlist in
                    NavigationLink {
                        PlaylistDetailView(playlistID: playlist.id)
                    } label: {
                        HStack {
                            Image(systemName: playlist.id <= 2 ? "music.note.list" : "list.bullet")
                                .foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name)
                                Text("\(playlist.songs.count) песни")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Плейлисти")
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Действия

    private func play(_ song: Song, from list: [Song], at index: Int) {
        // Ако песента има и вокал, и инструментал — питаме като Android приложението.
        if song.hasVocal && song.hasInstrumental {
            playChooser = PlayChoice(song: song, list: list, index: index)
        } else {
            env.player.play(queue: list, startAt: index)
            showPlayer = true
        }
    }

    private func start(_ choice: PlayChoice, as type: PlayType) {
        var list = choice.list
        guard list.indices.contains(choice.index) else { return }
        list[choice.index].playType = type
        env.player.play(queue: list, startAt: choice.index)
        playChooser = nil
        showPlayer = true
    }

    private func play(_ song: Song, as type: PlayType) {
        var s = song
        s.playType = type
        env.player.play(song: s)
        showPlayer = true
    }

    private func add(_ song: Song, to playlistID: Int) {
        let type: PlayType = song.vocalFile.isEmpty ? .instrumental : .vocal
        env.playlists.addSong(songID: song.id, playType: type, to: playlistID)
    }

    // MARK: - Зареждане

    private func load() async {
        guard let store = env.music else {
            loading = false
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) { () -> ([Song], [Song]) in
            (store.songs(), store.panevritmia())
        }.value
        songs = loaded.0
        panevritmia = loaded.1
        loading = false
    }
}

// MARK: - Ред за песен

struct SongRow: View {
    let song: Song
    let isCurrent: Bool
    let isPlaying: Bool
    let onPlay: () -> Void
    let onPlayAs: (PlayType) -> Void
    let onAddToPlaylist: (Int) -> Void

    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var downloads: MusicDownloadManager
    @EnvironmentObject private var user: UserStore

    private var trailingIcon: String {
        if isPlaying { return "speaker.wave.2.fill" }
        return hasLocalFile ? "play.fill" : "arrow.down.circle"
    }

    /// Дали файлът за текущия режим вече е на устройството.
    private var hasLocalFile: Bool {
        _ = downloads.completed // обновява иконката след масово сваляне
        guard !song.currentFileName.isEmpty else { return false }
        let url = env.data.dataDirectory
            .appendingPathComponent(song.folder, isDirectory: true)
            .appendingPathComponent(song.currentFileName)
        return FileManager.default.fileExists(atPath: url.path)
    }

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.body)
                        .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        if song.hasVocal {
                            Label("вокал", systemImage: "music.mic")
                                .font(.caption2)
                        }
                        if song.hasInstrumental {
                            Label("инстр.", systemImage: "pianokeys")
                                .font(.caption2)
                        }
                    }
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: trailingIcon)
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
            }
            .padding(.vertical, 3)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                user.toggleFavorite(kind: UserStore.Kind.song, ref: "\(song.id)", title: song.title,
                                    subtitle: song.isPanevritmia ? "Паневритмия" : "Песен")
            } label: {
                Label(user.isFavorite(kind: UserStore.Kind.song, ref: "\(song.id)") ? "Премахни от любими" : "В любими",
                      systemImage: user.isFavorite(kind: UserStore.Kind.song, ref: "\(song.id)") ? "heart.slash" : "heart")
            }
            if song.hasVocal {
                Button {
                    onPlayAs(.vocal)
                } label: {
                    Label("Пусни вокал", systemImage: "music.mic")
                }
            }
            if song.hasInstrumental {
                Button {
                    onPlayAs(.instrumental)
                } label: {
                    Label("Пусни инструментал", systemImage: "pianokeys")
                }
            }
            if !env.playlists.playlists.isEmpty {
                Menu {
                    ForEach(env.playlists.playlists) { playlist in
                        Button(playlist.name) {
                            onAddToPlaylist(playlist.id)
                        }
                    }
                } label: {
                    Label("Добави в плейлист", systemImage: "text.badge.plus")
                }
            }
        }
    }
}

// MARK: - Плейлист

struct PlaylistDetailView: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    let playlistID: Int

    @State private var showAdd = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showDeleteConfirm = false
    @State private var showPlayer = false

    private var playlist: Playlist? {
        env.playlists.playlist(id: playlistID)
    }

    private var songs: [Song] {
        guard let playlist else { return [] }
        return playlist.songs.enumerated().compactMap { index, id in
            guard var song = env.music?.song(id: id) else { return nil }
            song.playType = index < playlist.playTypes.count ? playlist.playTypes[index] : .vocal
            return song
        }
    }

    var body: some View {
        List {
            if songs.isEmpty {
                Section {
                    Text("Плейлистът е празен. Добавете песни от менюто горе вдясно.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
                        Button {
                            env.player.play(queue: songs, startAt: index)
                            showPlayer = true
                        } label: {
                            HStack {
                                Text(song.title)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(song.playType == .instrumental ? "инстр." : "вокал")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        for index in offsets.sorted(by: >) {
                            env.playlists.removeSong(at: index, from: playlistID)
                        }
                    }
                } header: {
                    HStack {
                        Text("\(songs.count) песни")
                        Spacer()
                        if !songs.isEmpty {
                            Button {
                                env.player.play(queue: songs, startAt: 0)
                                showPlayer = true
                            } label: {
                                Label("Пусни всички", systemImage: "play.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(playlist?.name ?? "Плейлист")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showAdd = true
                    } label: {
                        Label("Добави песен", systemImage: "plus")
                    }
                    Button {
                        renameText = playlist?.name ?? ""
                        showRename = true
                    } label: {
                        Label("Преименувай", systemImage: "pencil")
                    }
                    if playlistID > 2 {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("Изтрий плейлиста", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddSongSheet(playlistID: playlistID)
        }
        .alert("Преименувай", isPresented: $showRename) {
            TextField("Име", text: $renameText)
            Button("Отказ", role: .cancel) {}
            Button("Запази") {
                env.playlists.renamePlaylist(id: playlistID, name: renameText)
            }
        }
        .alert("Изтриване", isPresented: $showDeleteConfirm) {
            Button("Отказ", role: .cancel) {}
            Button("Изтрий", role: .destructive) {
                env.playlists.deletePlaylist(id: playlistID)
                dismiss()
            }
        } message: {
            Text("Плейлистът и списъкът му ще бъдат изтрити.")
        }
        .songPlayerCover(isPresented: $showPlayer)
    }
}

// MARK: - Добавяне на песен

struct AddSongSheet: View {
    @EnvironmentObject private var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    let playlistID: Int

    @State private var songs: [Song] = []
    @State private var query = ""
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(filtered.enumerated()), id: \.element.id) { _, song in
                    Button {
                        let type: PlayType = song.vocalFile.isEmpty ? .instrumental : .vocal
                        env.playlists.addSong(songID: song.id, playType: type, to: playlistID)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title)
                                    .foregroundStyle(.primary)
                                Text(song.isPanevritmia ? "Паневритмия" : "Песен")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle")
                                .foregroundStyle(.tint)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, prompt: "Търсене на песен")
            .navigationTitle("Добави песен")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Готово") { dismiss() }
                }
            }
            .task {
                guard let store = env.music else {
                    loading = false
                    return
                }
                let loaded = await Task.detached(priority: .userInitiated) { store.allSongs() }.value
                songs = loaded
                loading = false
            }
        }
    }

    private var filtered: [Song] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return songs }
        return songs.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }
}
