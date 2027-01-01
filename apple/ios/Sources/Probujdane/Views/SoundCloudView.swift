import SwiftUI
import WebKit

/// Един аудио запис (SoundCloud) за беседа.
struct BesedaAudio: Identifiable, Hashable {
    let url: String
    let label: String
    let duration: Double?
    var id: String { url }
}

/// Показва SoundCloud плейъра (официалният Widget) в WKWebView.
struct SoundCloudPlayerView: View {
    let trackURL: String
    @State private var reloadToken = 0

    var body: some View {
        SoundCloudWebView(widgetURL: Self.widgetURL(for: trackURL), reloadToken: reloadToken)
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    static func widgetURL(for track: String) -> URL? {
        var comps = URLComponents(string: "https://w.soundcloud.com/player/")
        comps?.queryItems = [
            URLQueryItem(name: "url", value: track),
            URLQueryItem(name: "color", value: "#ff5500"),
            URLQueryItem(name: "auto_play", value: "true"),
            URLQueryItem(name: "hide_related", value: "true"),
            URLQueryItem(name: "show_comments", value: "false"),
            URLQueryItem(name: "show_user", value: "true"),
            URLQueryItem(name: "show_artwork", value: "true"),
            URLQueryItem(name: "visual", value: "false")
        ]
        return comps?.url
    }
}

/// Лист с всички налични записи на беседата (обикновено един).
struct BesedaAudioSheet: View {
    let title: String
    let tracks: [BesedaAudio]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(tracks) { t in
                        VStack(alignment: .leading, spacing: 6) {
                            if !t.label.isEmpty {
                                Label(t.label, systemImage: "waveform")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            SoundCloudPlayerView(trackURL: t.url)
                            if let url = URL(string: t.url) {
                                Link(destination: url) {
                                    Label("Отвори в SoundCloud", systemImage: "cloud")
                                        .font(.subheadline)
                                }
                            }
                        }
                    }
                    Text("Записът се пуска през официалния плейър на SoundCloud и изисква интернет.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
            .navigationTitle("Слушане")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Затвори") { dismiss() }
                }
            }
        }
    }
}

private struct SoundCloudWebView: View {
    let widgetURL: URL?
    let reloadToken: Int

    var body: some View {
        #if os(iOS)
        SoundCloudUIView(url: widgetURL, token: reloadToken)
        #else
        SoundCloudNSView(url: widgetURL, token: reloadToken)
        #endif
    }
}

#if os(iOS)
private struct SoundCloudUIView: UIViewRepresentable {
    let url: URL?
    let token: Int

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        return WKWebView(frame: .zero, configuration: cfg)
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard let url, webView.url == nil || context.coordinator.token != token else { return }
        context.coordinator.token = token
        webView.load(URLRequest(url: url))
    }

    func makeCoordinator() -> Coord { Coord() }
    final class Coord { var token = -1 }
}
#else
private struct SoundCloudNSView: NSViewRepresentable {
    let url: URL?
    let token: Int

    func makeNSView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        return WKWebView(frame: .zero, configuration: cfg)
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        guard let url, webView.url == nil || context.coordinator.token != token else { return }
        context.coordinator.token = token
        webView.load(URLRequest(url: url))
    }

    func makeCoordinator() -> Coord { Coord() }
    final class Coord { var token = -1 }
}
#endif
