import SwiftUI
import UniformTypeIdentifiers

/// Настройки: размер на текста, данни, информация.
struct SettingsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var downloads: MusicDownloadManager

    @State private var dataSize: String = "…"
    @State private var confirmDelete = false
    @State private var pendingMusic = 0

    // MARK: - Резервно копие

    @State private var backupDoc: BackupDocument?
    @State private var backupExport = false
    @State private var backupImport = false
    @State private var backupMessage: String?
    @State private var confirmRestore = false
    @State private var pendingRestore: BackupService.Payload?

    private var backupSection: some View {
        Section {
            Button {
                Task { await makeBackup() }
            } label: {
                Label("Създай резервно копие", systemImage: "square.and.arrow.up")
            }
            Button {
                backupImport = true
            } label: {
                Label("Възстанови от резервно копие", systemImage: "square.and.arrow.down")
            }
            if let backupMessage {
                Text(backupMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Резервно копие")
        } footer: {
            Text("Архивира любими, бележки, маркери, плейлисти и всички настройки. Запазва се като файл в „Файлове“ — локално, в iCloud Drive или в друга облачна папка. Вградените бази и музика не се включват.")
        }
    }

    private func makeBackup() async {
        let user = env.user
        let playlists = env.playlists
        do {
            let data = try BackupService.make(userDirectory: env.data.userDirectory,
                                              favorites: user.favorites.count,
                                              notes: user.notes.count,
                                              highlights: user.highlights.count,
                                              playlists: playlists.playlists.count)
            backupDoc = BackupDocument(data: data)
            backupMessage = nil
            backupExport = true
        } catch {
            backupMessage = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            backupMessage = error.localizedDescription
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let raw = try? Data(contentsOf: url) else {
                backupMessage = BackupService.BackupError.unreadable.localizedDescription
                return
            }
            do {
                pendingRestore = try BackupService.parse(raw)
                confirmRestore = true
            } catch {
                backupMessage = error.localizedDescription
            }
        }
    }

    private func applyRestore() {
        guard let payload = pendingRestore else { return }
        pendingRestore = nil
        BackupService.applySettings(payload.settings)
        if let b64 = payload.userdata, let raw = Data(base64Encoded: b64) {
            env.user.replaceDatabase(with: raw)
        }
        if let b64 = payload.playlists, let raw = Data(base64Encoded: b64) {
            env.playlists.replaceDatabase(with: raw)
        }
        // Презареждаме настройките в живия AppSettings.
        settings.reloadFromDefaults()
        backupMessage = "Готово. Данните и настройките са възстановени."
    }

    var body: some View {
        Form {
            textSection
            readingSection
            dataSection
            musicSection
            backupSection
            aboutSection
        }
        .fileExporter(isPresented: $backupExport,
                      document: backupDoc,
                      contentType: .json,
                      defaultFilename: BackupService.fileName()) { result in
            switch result {
            case .success(let url):
                backupMessage = "Готово. Резервното копие е записано: \(url.lastPathComponent)"
            case .failure(let error):
                backupMessage = error.localizedDescription
            }
        }
        .fileImporter(isPresented: $backupImport,
                      allowedContentTypes: [.json]) { result in
            handleImport(result)
        }
        .alert("Възстановяване", isPresented: $confirmRestore) {
            Button("Отказ", role: .cancel) { pendingRestore = nil }
            Button("Възстанови", role: .destructive) { applyRestore() }
        } message: {
            Text("Това ще замести текущите данни и настройки. Да продължа ли?")
        }
        .navigationTitle("Настройки")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await refreshSize()
            await refreshPendingMusic()
            #if DEBUG
            if QARoute.raw == "downloadmusic" {
                await startBulkDownload()
            }
            #endif
        }
        .onChange(of: data.state) { _, _ in
            Task { await refreshSize() }
        }
        .onChange(of: downloads.phase) { _, _ in
            Task { await refreshPendingMusic() }
        }
        .alert("Изтриване на данните", isPresented: $confirmDelete) {
            Button("Отказ", role: .cancel) {}
            Button("Изтрий", role: .destructive) {
                data.removeAllData()
                env.playlists.reopen()
            }
        } message: {
            Text("Ще бъдат изтрити всички бази, картинки и музикални файлове (около 1 GB). Ще трябва да ги свалите отново.")
        }
    }

    // MARK: - Текст

    private var textSection: some View {
        Section {
            Picker("Размер", selection: $settings.textSize) {
                ForEach(AppSettings.textSizes, id: \.self) { size in
                    Text("\(size)").tag(size)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 110)

            VStack(alignment: .leading, spacing: 6) {
                Text("Пример")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("И ще познаете истината, и истината ще ви освободи.")
                    .font(.system(size: CGFloat(settings.textSize)))
            }
            .padding(.vertical, 4)
        } header: {
            Text("Размер на текста")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Това е iOS порт на Android приложението „Пробуждане“, създадено от брат Аспарух Григоров. Съдържа беседи, музика, молитви, формули, „Науката и възпитанието“ и „Завета на цветните лъчи на светлината“.")
                Text("Благодарим на Бог за възможността да се докоснем до Словото Му. Благодарим на всички Светли същества, на Учителя ни и на всички братя и сестри, които съдействат то да достига до нас. Благодарим Ви!")
            }
        }
    }

    // MARK: - Четене

    private var readingSection: some View {
        Section {
            Picker("Начин на четене", selection: $settings.readingMode) {
                ForEach(ReadingMode.allCases) { m in
                    Text(m.title).tag(m)
                }
            }
            .pickerStyle(.segmented)

            if UIDevice.current.userInterfaceIdiom == .pad {
                Toggle("Две страници една до друга", isOn: $settings.twoPage)
                    .disabled(settings.readingMode != .book)
            }
        } header: {
            Text("Четене")
        } footer: {
            Text("„Книга“ показва текста страница по страница, като в iBooks. „Превъртане“ е досегашният изглед.")
        }
    }

    // MARK: - Данни

    private var dataSection: some View {
        Section {
            HStack {
                Label("Заети", systemImage: "internaldrive")
                Spacer()
                Text(dataSize)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Label("Състояние", systemImage: "checkmark.seal")
                Spacer()
                Text(stateText)
                    .foregroundStyle(.secondary)
            }
            if case .failed(let message) = data.state {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            Button {
                Task { await data.downloadAndExtract() }
            } label: {
                Label(data.hasBundledArchive ? "Разархивирай данните отново" : "Свали данните отново",
                      systemImage: "arrow.down.circle")
            }
            .disabled(data.state.isBusy)
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Label("Изтрий данните", systemImage: "trash")
            }
            .disabled(data.state.isBusy)
        } header: {
            Text("Данни")
        } footer: {
            Text("Локална папка: \(data.dataDirectory.path)\nИзключена от iCloud backup.\nИзточник: \(data.hasBundledArchive ? "вградена в приложението база" : (DataStore.archiveURL.host ?? ""))")
        }
    }

    // MARK: - Музика

    @ViewBuilder
    private var musicSection: some View {
        Section {
            if downloads.isRunning {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: downloads.fraction)
                    Text("Сваляне: \(downloads.completed) от \(downloads.total)")
                        .font(.footnote)
                    if !downloads.currentTitle.isEmpty {
                        Text(downloads.currentTitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 2)
                Button(role: .cancel) {
                    downloads.cancel()
                } label: {
                    Label("Отказ", systemImage: "stop.circle")
                }
            } else {
                Button {
                    Task { await startBulkDownload() }
                } label: {
                    Label(pendingMusic > 0
                          ? "Свали всички песни (\(pendingMusic) файла)"
                          : "Свали всички песни",
                          systemImage: "arrow.down.circle")
                }
                .disabled(env.music == nil || pendingMusic == 0)

                if downloads.phase == .finished || downloads.phase == .cancelled {
                    Text(resultText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Музика")
        } footer: {
            Text("Сваля наведнъж всички липсващи mp3 файлове (песни и паневритмия) от Dropbox линковете в базата. Може да спрете по всяко време с „Отказ“.")
        }
    }

    private var resultText: String {
        var parts = ["Свалени: \(downloads.completed - downloads.failed)"]
        if downloads.failed > 0 { parts.append("грешки: \(downloads.failed)") }
        if downloads.phase == .cancelled { parts.append("прекъснато") }
        if let err = downloads.lastError { parts.append("последна: \(err)") }
        return parts.joined(separator: " · ")
    }

    private func startBulkDownload() async {
        guard let store = env.music else { return }
        downloads.start(store: store, dataDirectory: data.dataDirectory)
    }

    private func refreshPendingMusic() async {
        guard let store = env.music else { pendingMusic = 0; return }
        let dir = data.dataDirectory
        let count = await Task.detached(priority: .utility) {
            MusicDownloadManager.pendingCount(store: store, dataDirectory: dir)
        }.value
        pendingMusic = count
    }

    private var stateText: String {
        switch data.state {
        case .missing: return "Липсват"
        case .downloading(let p): return "Сваля \(Int(p * 100))%"
        case .extracting(let p): return "Разопакова \(Int(p * 100))%"
        case .ready: return "Готови"
        case .failed: return "Грешка"
        }
    }

    // MARK: - Информация

    private var aboutSection: some View {
        Section {
            LabeledContent("Версия", value: Self.versionText)
            Link(destination: URL(string: "https://www.beinsadouno.org/")!) {
                Label("beinsadouno.org", systemImage: "safari")
            }
        } header: {
            Text("За приложението")
        } footer: {
            Text("Това е iOS порт на Android приложението „Пробуждане“, създадено от брат Аспарух Григоров. Съдържа беседи, музика, молитви, формули, „Науката и възпитанието“ и „Завета на цветните лъчи на светлината“.")
        }
    }

    private static var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.10"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "14"
        return "\(short) (\(build))"
    }

    private func refreshSize() async {
        let dir = data.dataDirectory
        let text = await Task.detached(priority: .utility) { () -> String in
            let fm = FileManager.default
            guard let enumerator = fm.enumerator(at: dir,
                                                 includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                                                 options: [.skipsHiddenFiles]) else { return "0 MB" }
            var total: Int64 = 0
            for case let url as URL in enumerator {
                guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                      values.isRegularFile == true else { continue }
                total += Int64(values.fileSize ?? 0)
            }
            return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
        }.value
        dataSize = text
    }
}
