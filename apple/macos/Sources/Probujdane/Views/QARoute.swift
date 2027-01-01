import SwiftUI

/// QA/скрийншот кукички (само в Debug билд): `SIMCTL_CHILD_PD_QA_ROUTE=zavet`
/// стартира приложението директно на даден екран.
enum QARoute {
    #if DEBUG
    static let raw: String = (ProcessInfo.processInfo.environment["PD_QA_ROUTE"] ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)

    static var initialTab: Int {
        if raw == "search" || raw.hasPrefix("search:") { return 1 }
        if raw == "music" || raw.hasPrefix("music:") || raw.hasPrefix("play:") || raw.hasPrefix("playinst:") { return 2 }
        if raw == "settings" || raw == "downloadmusic" { return 3 }
        return 0
    }

    static var isBesedaHost: Bool { raw == "beseda" || raw.hasPrefix("beseda:") }
    static var isNaukaReaderHost: Bool { raw == "naukaReader" }
    static var isZavetReaderHost: Bool { raw == "zavetReader" }

    /// Аргумент след двоеточие, напр. `search:Бог` → „Бог“.
    static var argument: String {
        guard let i = raw.firstIndex(of: ":") else { return "" }
        return String(raw[raw.index(after: i)...])
    }

    static var searchQuery: String {
        raw.hasPrefix("search:") ? argument : ""
    }

    /// `play:<ID>` / `playinst:<ID>` — пуска песен с дадено ID (за QA на плейъра).
    static var playSongID: Int? {
        guard raw.hasPrefix("play:") || raw.hasPrefix("playinst:") else { return nil }
        return Int(argument)
    }

    static var forceInstrumental: Bool { raw.hasPrefix("playinst:") }

    static var initialPath: NavigationPath {
        var path = NavigationPath()
        switch raw {
        case "besediMenu": path.append(Route.besediMenu)
        case "besediOtherMenu": path.append(Route.besediOtherMenu)
        case "besediList": path.append(Route.besediList(.nedelni))
        case "bookMenu": path.append(Route.bookMenu)
        case "nauka": path.append(Route.nauka)
        case "zavet": path.append(Route.zavet)
        case "molitvi": path.append(Route.simpleReader(.molitvi))
        case "formuli": path.append(Route.simpleReader(.formuli))
        case "extra": path.append(Route.extraLibrary)
        case "extraList": path.append(Route.extraList("svetni_dumi", "Свещени думи на Учителя"))
        case "extraItem": path.append(Route.extraItem(22882))
        case "notiList": path.append(Route.extraList("noti", "Ноти към песните"))
        case "notiItem": path.append(Route.extraItem(22915))
        case "bibleList": path.append(Route.extraList("bible_uchitelya", "Библията на Учителя"))
        case "bibleItem": path.append(Route.extraItem(23095))
        case "starList": path.append(Route.extraList("star_pravopis", "Стар правопис"))
        case "starItem": path.append(Route.extraItem(26027))
        case "notifications": path.append(Route.notifications)
        default: break
        }
        return path
    }
    #else
    static var initialTab: Int { 0 }
    static var searchQuery: String { "" }
    static var playSongID: Int? { nil }
    static var forceInstrumental: Bool { false }
    static var isBesedaHost: Bool { false }
    static var isNaukaReaderHost: Bool { false }
    static var isZavetReaderHost: Bool { false }
    static var initialPath: NavigationPath { NavigationPath() }
    #endif
}

#if DEBUG
/// Показва първата неделна беседа (за визуален QA на четеца).
struct QABesedaHost: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: AppSettings
    @State private var summary: BesedaSummary?

    var body: some View {
        Group {
            if let summary {
                BesedaView(summary: summary)
            } else {
                ProgressView("Зареждане…")
            }
        }
        .task {
            guard let store = env.besedi else { return }
            let wanted = Int(QARoute.argument)
            let loaded = await Task.detached(priority: .userInitiated) { () -> BesedaSummary? in
                if let wanted, wanted > 0 {
                    for t in BesediType.allCases {
                        if let hit = store.list(type: t).first(where: { $0.link.hasSuffix("id=\(wanted)") }) {
                            return hit
                        }
                    }
                }
                return store.list(type: .nedelni).first
            }.value
            summary = loaded
        }
    }
}

/// Показва първата глава на „Науката и възпитанието“ в четеца.
struct QANaukaReaderHost: View {
    @EnvironmentObject private var env: AppEnvironment
    @State private var startID: Int?

    var body: some View {
        Group {
            if let startID {
                NaukaReaderView(startID: startID)
            } else {
                ProgressView("Зареждане…")
            }
        }
        .task {
            guard let books = env.books else { return }
            let chapters = await Task.detached(priority: .userInitiated) { books.naukaChapters() }.value
            startID = chapters.first?.id
        }
    }
}

/// Показва музиката, пуска песен с дадено ID и отваря големия плейър (за QA).
struct QAPlayHost: View {
    @EnvironmentObject private var env: AppEnvironment
    let songID: Int
    @State private var showPlayer = false

    var body: some View {
        MusicView()
            .songPlayerCover(isPresented: $showPlayer)
            .task {
                guard let store = env.music, var song = store.song(id: songID) else { return }
                if QARoute.forceInstrumental { song.playType = .instrumental }
                env.player.play(song: song)
                try? await Task.sleep(nanoseconds: 500_000_000)
                showPlayer = true
            }
    }
}

/// Показва първата глава на „Завета на цветните лъчи“ в четеца.
struct QAZavetReaderHost: View {
    @EnvironmentObject private var env: AppEnvironment
    @State private var startID: Int?

    var body: some View {
        Group {
            if let startID {
                ZavetReaderView(startID: startID)
            } else {
                ProgressView("Зареждане…")
            }
        }
        .task {
            guard let books = env.books else { return }
            let lines = await Task.detached(priority: .userInitiated) { books.zavetLines() }.value
            startID = lines.first(where: { $0.id >= 7 && $0.level <= 1 })?.id
        }
    }
}
#else
struct QABesedaHost: View { var body: some View { EmptyView() } }
struct QANaukaReaderHost: View { var body: some View { EmptyView() } }
struct QAZavetReaderHost: View { var body: some View { EmptyView() } }
struct QAPlayHost: View { let songID: Int; var body: some View { EmptyView() } }
#endif
