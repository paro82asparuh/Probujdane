import SwiftUI

/// Плейър на „голям екран“ с текста на песента (като Android `MusicEntireActivity`).
struct SongPlayerView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var player: AudioPlayer
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if let song = player.currentSong {
                header(song)
                progressSection
                if player.isLoading {
                    loadingRow
                } else {
                    controls(song)
                }
                Divider()
                lyrics(song)
            } else {
                ContentUnavailableView("Няма пусната песен", systemImage: "music.note",
                                       description: Text("Изберете песен от списъка."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Горна лента

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Label("Затвори", systemImage: "chevron.down")
                    .labelStyle(.iconOnly)
                    .font(.title3.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .background(.quaternary, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Затвори плейъра")

            Spacer()
            Text("Сега играе")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Spacer()

            // Балансиране на хоризонталното центриране.
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    // MARK: - Заглавие

    private func header(_ song: Song) -> some View {
        VStack(spacing: 6) {
            Text(song.title)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
            HStack(spacing: 6) {
                Text(song.isPanevritmia ? "Паневритмия" : "Песен")
                Text("·")
                Text(song.playType == .instrumental ? "инструментал" : "вокал")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    // MARK: - Прогрес

    private var progressSection: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { min(player.currentTime, max(player.duration, 0.01)) },
                    set: { player.seek(to: $0) }
                ),
                in: 0...max(player.duration, 0.01)
            )
            HStack {
                Text(AudioPlayer.timeString(player.currentTime))
                Spacer()
                Text(AudioPlayer.timeString(player.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    private var loadingRow: some View {
        VStack(spacing: 8) {
            ProgressView(value: player.loadProgress)
                .frame(maxWidth: 260)
            Text("Сваляне… \(Int(player.loadProgress * 100))%")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Отказ") { player.stop() }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.bottom, 16)
    }

    // MARK: - Контроли

    @ViewBuilder
    private func controls(_ song: Song) -> some View {
        HStack(spacing: 22) {
            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)

            Button {
                player.togglePlayPause()
            } label: {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 56))
            }
            .buttonStyle(.plain)

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 10)

        if song.hasVocal && song.hasInstrumental {
            HStack(spacing: 8) {
                typeButton("Вокал", type: .vocal, song: song)
                typeButton("Инструментал", type: .instrumental, song: song)
            }
            .padding(.bottom, 14)
        }
    }

    private func typeButton(_ title: String, type: PlayType, song: Song) -> some View {
        let selected = song.playType == type
        return Button {
            guard !selected else { return }
            player.switchPlayType(type)
        } label: {
            Label(title, systemImage: type == .instrumental ? "pianokeys" : "music.mic")
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(selected ? Color.accentColor.opacity(0.18) : Color.clear,
                            in: Capsule())
                .overlay(Capsule().stroke(Color.accentColor.opacity(selected ? 0.5 : 0.2)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected ? Color.accentColor : Color.primary)
    }

    // MARK: - Текст на песента

    private func lyrics(_ song: Song) -> some View {
        ScrollView {
            Text(song.text.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: CGFloat(settings.textSize)))
                .lineSpacing(CGFloat(settings.textSize) * 0.35)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .textSelection(.enabled)
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
        }
    }
}

extension View {
    /// На iOS — на цял екран (fullScreenCover); на macOS — голям sheet.
    @ViewBuilder
    func songPlayerCover(isPresented: Binding<Bool>) -> some View {
        #if os(iOS)
        self.fullScreenCover(isPresented: isPresented) {
            SongPlayerView()
        }
        #else
        self.sheet(isPresented: isPresented) {
            SongPlayerView()
                .frame(minWidth: 560, minHeight: 680)
        }
        #endif
    }
}
