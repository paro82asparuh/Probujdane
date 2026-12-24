import SwiftUI

/// Лентата на плейъра над таб бара — вижда се, когато има пусната песен.
struct PlayerBar: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var player: AudioPlayer

    @State private var showPlayer = false

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            if let song = player.currentSong {
                VStack(spacing: 6) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(song.title)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            Text(subtitle(for: song))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { showPlayer = true }
                        Spacer(minLength: 8)
                        if player.isLoading {
                            ProgressView()
                                .controlSize(.small)
                            Text("\(Int(player.loadProgress * 100))%")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Button {
                                player.stop()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        } else {
                        Button {
                            player.previous()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.footnote)
                        }
                        .buttonStyle(.plain)
                        Button {
                            player.togglePlayPause()
                        } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title3)
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(.plain)
                        Button {
                            player.next()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.footnote)
                        }
                        .buttonStyle(.plain)
                        if song.hasVocal && song.hasInstrumental {
                            Button {
                                player.switchPlayType(song.playType == .instrumental ? .vocal : .instrumental)
                            } label: {
                                Text(song.playType == .instrumental ? "ИНСТР." : "ВОКАЛ")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            player.stop()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 8) {
                        Text(AudioPlayer.timeString(player.currentTime))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { min(player.currentTime, max(player.duration, 0.01)) },
                                set: { player.seek(to: $0) }
                            ),
                            in: 0...max(player.duration, 0.01)
                        )
                        .controlSize(.mini)
                        Text(AudioPlayer.timeString(player.duration))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.bar)
            }
        }
        .songPlayerCover(isPresented: $showPlayer)
    }

    private func subtitle(for song: Song) -> String {
        if player.isLoading { return "Сваляне…" }
        var parts: [String] = []
        parts.append(song.isPanevritmia ? "Паневритмия" : "Песен")
        if song.playType == .instrumental { parts.append("инструментал") }
        if player.queue.count > 1 {
            parts.append("\(player.queueIndex + 1)/\(player.queue.count)")
        }
        return parts.joined(separator: " · ")
    }
}
