import SwiftUI

/// Настройки: размер на текста, данни, информация.
struct SettingsView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var downloads: MusicDownloadManager

    @State private var dataSize: String = "…"
    @State private var confirmDelete = false
    @State private var pendingMusic = 0

    var body: some View {
        Form {
            textSection
            dataSection
            musicSection
            aboutSection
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
            Text("От 8 до 30. Същият ключ като в Android приложението.")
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
                Label("Свали данните отново", systemImage: "arrow.down.circle")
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
            Text("Локална папка: \(data.dataDirectory.path)\nИзключена от iCloud backup.\nИзточник: \(DataStore.archiveURL.host ?? "")")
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
            LabeledContent("Пакет", value: Bundle.main.bundleIdentifier ?? "—")
            LabeledContent("Данни", value: "1.10 (12) формат")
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
