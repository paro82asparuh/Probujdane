import Foundation
import Combine

/// Масово сваляне на всички липсващи аудио файлове (песни и паневритмия) от Dropbox
/// линковете в `music_sqlite.db`. Ползва се от Настройки → „Свали всички песни“.
@MainActor
final class MusicDownloadManager: ObservableObject {

    enum Phase: Equatable {
        case idle
        case running
        case finished
        case cancelled
    }

    struct Item: Identifiable {
        let id: String          // пълен път на файла
        let url: URL            // дестинация
        let link: URL           // Dropbox линк
        let title: String
        let isInstrumental: Bool
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var total = 0
    @Published private(set) var completed = 0
    @Published private(set) var skipped = 0
    @Published private(set) var failed = 0
    @Published private(set) var currentTitle = ""
    @Published private(set) var currentProgress: Double = 0
    @Published private(set) var lastError: String?

    private var task: Task<Void, Never>?
    private var downloader: FileDownloader?

    var isRunning: Bool { phase == .running }
    var fraction: Double { total > 0 ? Double(completed) / Double(total) : 0 }

    // MARK: - Изчисляване на липсващите файлове

    /// Всички аудио файлове, които имат линк в базата, но още не са на диска.
    nonisolated static func pendingItems(store: MusicStore, dataDirectory: URL) -> [Item] {
        let fm = FileManager.default
        var seen = Set<String>()
        var result: [Item] = []

        func add(folder: String, file: String, link: String, title: String, instrumental: Bool) {
            guard !file.isEmpty, !link.isEmpty, let url = URL(string: link) else { return }
            let dest = dataDirectory
                .appendingPathComponent(folder, isDirectory: true)
                .appendingPathComponent(file)
            guard !seen.contains(dest.path) else { return }
            seen.insert(dest.path)
            if fm.fileExists(atPath: dest.path) { return }
            result.append(Item(id: dest.path, url: dest, link: url, title: title,
                               isInstrumental: instrumental))
        }

        for song in store.allSongs() {
            add(folder: song.folder, file: song.vocalFile, link: song.vocalLink,
                title: song.title, instrumental: false)
            add(folder: song.folder, file: song.instrumentalFile, link: song.instrumentalLink,
                title: song.title, instrumental: true)
        }
        return result
    }

    nonisolated static func pendingCount(store: MusicStore, dataDirectory: URL) -> Int {
        pendingItems(store: store, dataDirectory: dataDirectory).count
    }

    // MARK: - Старт / отказ

    func start(store: MusicStore, dataDirectory: URL) {
        guard phase != .running else { return }
        let items = Self.pendingItems(store: store, dataDirectory: dataDirectory)
        total = items.count
        completed = 0
        skipped = 0
        failed = 0
        currentProgress = 0
        currentTitle = ""
        lastError = nil
        phase = .running

        if items.isEmpty {
            phase = .finished
            return
        }

        let fm = FileManager.default
        task = Task { @MainActor [weak self] in
            var cancelled = false
            for item in items {
                if Task.isCancelled { cancelled = true; break }
                guard let self else { return }
                self.currentTitle = item.isInstrumental ? "\(item.title) (инстр.)" : item.title
                self.currentProgress = 0

                try? fm.createDirectory(at: item.url.deletingLastPathComponent(),
                                        withIntermediateDirectories: true)

                let dl = FileDownloader { [weak self] written, expected in
                    Task { @MainActor in
                        guard let self, self.isRunning else { return }
                        self.currentProgress = expected > 0
                            ? min(max(Double(written) / Double(expected), 0), 1) : 0
                    }
                }
                self.downloader = dl

                do {
                    _ = try await dl.download(from: item.link, to: item.url)
                    self.downloader = nil
                    self.completed += 1
                } catch {
                    self.downloader = nil
                    if Task.isCancelled || (error as? URLError)?.code == .cancelled { cancelled = true; break }
                    self.failed += 1
                    self.completed += 1
                    self.lastError = "\(item.title): \(error.localizedDescription)"
                }
            }
            guard let self else { return }
            self.downloader = nil
            self.currentProgress = 0
            if cancelled {
                self.phase = .cancelled
            } else {
                self.phase = .finished
            }
            self.task = nil
        }
    }

    func cancel() {
        task?.cancel()
        downloader?.cancel()
        downloader = nil
    }

    /// Изчиства резултата от последния масов download (при ново пускане).
    func reset() {
        guard phase != .running else { return }
        phase = .idle
        total = 0
        completed = 0
        failed = 0
        lastError = nil
        currentTitle = ""
    }
}
