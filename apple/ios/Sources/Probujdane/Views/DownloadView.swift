import SwiftUI
import UniformTypeIdentifiers

/// Първи старт: сваляне и разопаковане на данните (или импорт на локален архив).
struct DownloadView: View {
    @EnvironmentObject private var data: DataStore
    @State private var showImporter = false
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.tint)
                        .padding(.top, 40)

                    Text("Пробуждане")
                        .font(.largeTitle.bold())

                    Text(data.hasBundledArchive
                         ? "За да четете беседите, книгите и музиката, приложението разопакова вградената база с данни (около 1 GB, с всички песни) — еднократно, след което всичко работи офлайн."
                         : "За да четете беседите, книгите и музиката, приложението трябва да свали базата с данни (около 422 MB) — еднократно, след което всичко работи офлайн.")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 24)

                    stateView
                        .padding(.horizontal, 20)

                    Spacer(minLength: 20)

                    Button {
                        showImporter = true
                    } label: {
                        Label("Импортирай локален архив…", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .disabled(data.state.isBusy)

                    if let importError {
                        Text(importError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Text(data.hasBundledArchive
                         ? "Всички данни са вградени в приложението (besedi_sqlite.zip)."
                         : "Архивът е besedi_sqlite.zip — може да го свалите и на друго устройство и да го прехвърлите.")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                        .padding(.bottom, 30)
                }
                .frame(maxWidth: .infinity)
            }
            .navigationBarHidden(true)
            .task {
                #if DEBUG
                if QARoute.raw == "download" {
                    await data.downloadAndExtract()
                }
                #endif
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.zip, .data],
                          allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    importError = nil
                    Task { await data.importLocalArchive(url) }
                case .failure(let error):
                    importError = error.localizedDescription
                }
            }
        }
    }

    @ViewBuilder
    private var stateView: some View {
        switch data.state {
        case .missing:
            VStack(spacing: 10) {
                Button {
                    Task { await data.downloadAndExtract() }
                } label: {
                    Label("Свали данните", systemImage: "arrow.down.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Text("Ще бъдат използвани ~1.1 GB свободно място по време на разопаковането.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

        case .downloading(let progress):
            VStack(spacing: 8) {
                ProgressView(value: progress)
                Text("Сваляне… \(Int(progress * 100))%")
                    .font(.subheadline.monospacedDigit())
                if data.expectedBytes > 0 {
                    Text("\(bytes(data.downloadedBytes)) от \(bytes(data.expectedBytes))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

        case .extracting(let progress):
            VStack(spacing: 8) {
                ProgressView(value: progress)
                Text("Разархивиране… \(Int(progress * 100))%")
                    .font(.subheadline.monospacedDigit())
                Text("Това отнема няколко минути.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

        case .failed(let message):
            VStack(spacing: 10) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                Button {
                    Task { await data.downloadAndExtract() }
                } label: {
                    Label("Опитай пак", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
            }

        case .ready:
            ProgressView("Данните са готови…")
        }
    }

    private func bytes(_ value: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: value)
    }
}
