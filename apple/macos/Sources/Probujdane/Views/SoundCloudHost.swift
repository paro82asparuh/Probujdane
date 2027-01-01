import SwiftUI

/// Глобален SoundCloud плейър: може да се свие до лента в дъното (като музикалния
/// плейър) и да продължи да свири, докато четеш друга беседа.
@MainActor
final class SoundCloudPlayer: ObservableObject {
    @Published var current: BesedaAudio?
    @Published var title: String = ""
    @Published var isExpanded: Bool = false

    func play(track: BesedaAudio, title: String) {
        self.title = title
        self.current = track
        self.isExpanded = true
    }

    func minimize() { isExpanded = false }
    func expand() { isExpanded = true }

    func stop() {
        current = nil
        isExpanded = false
        title = ""
    }
}

/// Показва се в дъното на екрана: разгънат (плейър + заглавие) или свит (лента).
/// WKWebView-ът е един и същ през цялото време — затова музиката не спира при свиване.
struct SoundCloudHost: View {
    @EnvironmentObject private var sc: SoundCloudPlayer

    var body: some View {
        if sc.current != nil {
            VStack(spacing: 0) {
                if sc.isExpanded {
                    HStack(spacing: 8) {
                        Image(systemName: "cloud.fill")
                            .foregroundStyle(.tint)
                        Text(sc.title)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            withAnimation { sc.minimize() }
                        } label: {
                            Image(systemName: "chevron.down.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Свий плейъра")

                        Button {
                            sc.stop()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Спри и затвори")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }

                SoundCloudPlayerView(trackURL: sc.current?.url ?? "")
                    .frame(height: sc.isExpanded ? 180 : 1)
                    .opacity(sc.isExpanded ? 1 : 0.02)
                    .allowsHitTesting(sc.isExpanded)
                    #if os(macOS)
                    .frame(maxWidth: sc.isExpanded ? .infinity : 1)
                    #endif

                if !sc.isExpanded {
                    HStack(spacing: 10) {
                        Image(systemName: "cloud.fill")
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(sc.title).font(.footnote).lineLimit(1)
                            Text(sc.current?.label ?? "SoundCloud")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button {
                            withAnimation { sc.expand() }
                        } label: {
                            Image(systemName: "chevron.up.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Разгъни плейъра")

                        Button {
                            sc.stop()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Спри и затвори")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
            }
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) {
                Divider()
            }
        }
    }
}
