import Foundation
import Combine

/// Сваля файл към временна директория с прогрес (URLSessionDownloadTask).
final class FileDownloader: NSObject, URLSessionDownloadDelegate {

    private let progressHandler: (Int64, Int64) -> Void
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var continuation: CheckedContinuation<URL, Error>?
    private var completedLocation: URL?
    private var saveURL: URL?
    private var httpError: Error?

    init(progress: @escaping (Int64, Int64) -> Void) {
        self.progressHandler = progress
    }

    /// Сваля към `destination` (може да съществува — презаписва се).
    func download(from url: URL, to destination: URL) async throws -> URL {
        self.saveURL = destination
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URL, Error>) in
            self.continuation = cont
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 120
            config.timeoutIntervalForResource = 7200
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            let queue = OperationQueue()
            queue.maxConcurrentOperationCount = 1
            let s = URLSession(configuration: config, delegate: self, delegateQueue: queue)
            self.session = s
            let t = s.downloadTask(with: URLRequest(url: url))
            self.task = t
            t.resume()
        }
    }

    func cancel() {
        task?.cancel()
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        progressHandler(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            httpError = NSError(domain: "Probujdane", code: http.statusCode,
                                userInfo: [NSLocalizedDescriptionKey: "Сървърът върна грешка \(http.statusCode)."])
            return
        }
        guard let destination = saveURL else { return }
        // location се трие след връщане — копираме веднага.
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            completedLocation = destination
        } catch {
            httpError = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer {
            session.finishTasksAndInvalidate()
            self.session = nil
        }
        guard let cont = continuation else { return }
        continuation = nil
        if let error {
            cont.resume(throwing: error)
        } else if let e = httpError {
            cont.resume(throwing: e)
        } else if let url = completedLocation {
            cont.resume(returning: url)
        } else {
            cont.resume(throwing: NSError(domain: "Probujdane", code: -1,
                                          userInfo: [NSLocalizedDescriptionKey: "Свалянето не завърши."]))
        }
    }
}

/// Управлява локалните данни: проверка, сваляне на `besedi_sqlite.zip`, разопаковане.
@MainActor
final class DataStore: ObservableObject {

    enum State: Equatable {
        case missing
        case downloading(Double)
        case extracting(Double)
        case ready
        case failed(String)

        var isReady: Bool { if case .ready = self { return true } else { return false } }
        var isBusy: Bool {
            switch self {
            case .downloading, .extracting: return true
            default: return false
            }
        }
    }

    static let archiveURL = URL(string: "https://dl.dropboxusercontent.com/s/qfaxecicfvf1y34/besedi_sqlite.zip?dl=0")!
    /// Име на архива, вграден в приложението (от v1.11 нататък — цялата база е в бънда).
    static let bundledArchiveName = "besedi_sqlite"
    /// Допълнителен архив от BeinsaBG (Свещени думи на Учителя, ноти, Библията…).
    static let extraArchiveName = "beinsabg_extra"
    /// Версия на допълнителния архив — при промяна се разопакова наново.
    static let extraArchiveVersion = "2026-12-26.1"
    static let requiredDatabases = [
        "besedi_sqlite.db", "formuli_sqlite.db", "molitvi_sqlite.db",
        "music_sqlite.db", "nauka_vyzpitanie_sqlite.db", "zavet_sqlite.db"
    ]
    static let requiredFolders = ["besedi_pictures", "Pesni", "Panevritmia"]

    @Published private(set) var state: State = .missing
    @Published private(set) var downloadedBytes: Int64 = 0
    @Published private(set) var expectedBytes: Int64 = 0

    let dataDirectory: URL
    private var downloader: FileDownloader?

    /// Вграденият в бънда архив (ако има такъв — v1.11+).
    var bundledArchiveURL: URL? {
        Bundle.main.url(forResource: Self.bundledArchiveName, withExtension: "zip")
    }

    var hasBundledArchive: Bool { bundledArchiveURL != nil }

    var bundledExtraArchiveURL: URL? {
        Bundle.main.url(forResource: Self.extraArchiveName, withExtension: "zip")
    }

    /// Допълнителният архив (beinsabg_extra.db) е разопакован.
    var hasExtraData: Bool {
        FileManager.default.fileExists(atPath: dataDirectory.appendingPathComponent("beinsabg_extra.db").path)
    }

    /// Разопакова допълнителния архив веднъж (или когато версията е нова).
    func ensureExtraDataIfNeeded() async {
        guard let zipURL = bundledExtraArchiveURL else { return }
        let dir = dataDirectory
        let marker = dir.appendingPathComponent("beinsabg_extra.version")
        let current = (try? String(contentsOf: marker, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        if hasExtraData && current == Self.extraArchiveVersion { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        _ = try? await Task.detached(priority: .userInitiated) {
            try ZipExtractor.extract(zipURL: zipURL, to: dir) { _ in }
        }.value
        try? Self.extraArchiveVersion.write(to: marker, atomically: true, encoding: .utf8)
        excludeFromBackup()
    }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        dataDirectory = base.appendingPathComponent("Probujdane", isDirectory: true)
        excludeFromBackup()
        refreshState()
    }

    // MARK: - Проверки

    /// Потребителски данни (плейлисти, любими, бележки). НЕ е изключена от backup —
    /// влиза в iCloud/iTunes backup (за разлика от `dataDirectory`).
    var userDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("ProbujdaneUser", isDirectory: true)
    }

    func databaseURL(_ name: String) -> URL {
        dataDirectory.appendingPathComponent(name)
    }

    func picturesDirectory() -> URL {
        dataDirectory.appendingPathComponent("besedi_pictures", isDirectory: true)
    }

    /// URL на медия от допълнителния пакет (напр. PDF с ноти).
    func extraMediaURL(path: String) -> URL {
        dataDirectory
            .appendingPathComponent("beinsabg_extra_media", isDirectory: true)
            .appendingPathComponent(path)
    }

    func mediaDirectory(for song: Song) -> URL {
        dataDirectory.appendingPathComponent(song.folder, isDirectory: true)
    }

    func refreshState() {
        guard !state.isBusy else { return }
        state = isDataPresent() ? .ready : .missing
    }

    private func isDataPresent() -> Bool {
        let fm = FileManager.default
        for db in Self.requiredDatabases {
            let url = dataDirectory.appendingPathComponent(db)
            guard fm.fileExists(atPath: url.path) else { return false }
        }
        for folder in Self.requiredFolders {
            var isDir: ObjCBool = false
            let url = dataDirectory.appendingPathComponent(folder)
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else { return false }
        }
        return true
    }

    private func excludeFromBackup() {
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        var url = dataDirectory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    // MARK: - Сваляне + разопаковане

    /// При старт: ако няма данни, но има вграден архив — разопакова го автоматично.
    func prepareFromBundleIfNeeded() async {
        guard state == .missing, hasBundledArchive else { return }
        await installBundledArchive()
    }

    /// Разопакова вградената в приложението база (без сваляне от мрежата).
    func installBundledArchive() async {
        guard !state.isBusy else { return }
        guard let zipURL = bundledArchiveURL else { return }
        do {
            try checkDiskSpace()
            try await extract(zipURL: zipURL, removeArchive: false)
        } catch {
            state = .failed(Self.describe(error))
        }
    }

    func downloadAndExtract() async {
        guard !state.isBusy else { return }
        // Ако базата е вградена в приложението — ползваме нея (офлайн, без мрежа).
        if hasBundledArchive {
            await installBundledArchive()
            return
        }

        do {
            try checkDiskSpace()
            state = .downloading(0)
            downloadedBytes = 0
            expectedBytes = 0

            let tempZip = FileManager.default.temporaryDirectory.appendingPathComponent("besedi_sqlite.zip")
            try? FileManager.default.removeItem(at: tempZip)

            let dl = FileDownloader { [weak self] written, expected in
                Task { @MainActor in
                    guard let self else { return }
                    self.downloadedBytes = written
                    if expected > 0 { self.expectedBytes = expected }
                    let p = expected > 0 ? Double(written) / Double(expected) : 0
                    if case .downloading = self.state {
                        self.state = .downloading(min(max(p, 0), 1))
                    }
                }
            }
            downloader = dl
            defer { downloader = nil }

            let zipURL = try await dl.download(from: Self.archiveURL, to: tempZip)
            let size = (try? FileManager.default.attributesOfItem(atPath: zipURL.path)[.size] as? NSNumber)?.int64Value ?? 0
            guard size > 100_000_000 else {
                // Архивът е ~422 MB; по-малко значи грешка/HTML страница.
                throw DataError.badDownload(size)
            }
            if expectedBytes > 0 && size != expectedBytes {
                throw DataError.sizeMismatch(expected: expectedBytes, actual: size)
            }

            try await extract(zipURL: zipURL)
        } catch {
            state = .failed(Self.describe(error))
        }
    }

    /// Разопакова вече свален локален архив (за тестове/импорт).
    func importLocalArchive(_ url: URL) async {
        guard !state.isBusy else { return }
        do {
            try checkDiskSpace()
            let tempZip = FileManager.default.temporaryDirectory.appendingPathComponent("import_besedi_sqlite.zip")
            try? FileManager.default.removeItem(at: tempZip)

            // Някои URL-и от Files са security-scoped.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            try FileManager.default.copyItem(at: url, to: tempZip)
            try await extract(zipURL: tempZip)
        } catch {
            state = .failed(Self.describe(error))
        }
    }

    private func extract(zipURL: URL, removeArchive: Bool = true) async throws {
        state = .extracting(0)
        let dir = dataDirectory
        let result: Int = try await Task.detached(priority: .userInitiated) {
            try ZipExtractor.extract(zipURL: zipURL, to: dir) { p in
                Task { @MainActor [weak self] in
                    if case .extracting = self?.state {
                        self?.state = .extracting(p)
                    }
                }
            }
        }.value
        _ = result
        if removeArchive { try? FileManager.default.removeItem(at: zipURL) }
        excludeFromBackup()

        guard isDataPresent() else {
            throw DataError.incomplete
        }
        state = .ready
    }

    func removeAllData() {
        guard !state.isBusy else { return }
        try? FileManager.default.removeItem(at: dataDirectory)
        excludeFromBackup()
        state = .missing
    }

    // MARK: - Помощни

    private func checkDiskSpace() throws {
        let values = try? dataDirectory.deletingLastPathComponent()
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let available = values?.volumeAvailableCapacityForImportantUsage {
            // Разопакованата база е ~1.3 GB (с всички песни).
            if available < 1_800_000_000 {
                throw DataError.noSpace(available: Int64(available))
            }
        }
    }

    private static func describe(_ error: Error) -> String {
        if let e = error as? DataError { return e.errorDescription ?? "Грешка" }
        if let e = error as? ZipError { return e.errorDescription ?? "Грешка в архива" }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain { return "Мрежова грешка: \(ns.localizedDescription)" }
        return error.localizedDescription
    }

    enum DataError: LocalizedError {
        case io(String)
        case badDownload(Int64)
        case sizeMismatch(expected: Int64, actual: Int64)
        case incomplete
        case noSpace(available: Int64)

        var errorDescription: String? {
            switch self {
            case .io(let m): return m
            case .badDownload(let got): return "Сваленият файл е твърде малък (\(got) B) — вероятно няма връзка или адресът е сменен."
            case .sizeMismatch(let e, let a): return "Сваленият файл е с грешен размер: очаквани \(e) B, получени \(a) B."
            case .incomplete: return "След разопаковане липсват файлове от данните."
            case .noSpace(let available): return "Няма достатъчно място. Свободни: \(available / 1_000_000) MB, нужни: ~1800 MB."
            }
        }
    }
}
