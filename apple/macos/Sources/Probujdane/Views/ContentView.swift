import SwiftUI

/// Източници за простите четци (молитви / формули).
enum SimpleSource: String, Hashable {
    case molitvi
    case formuli

    var title: String {
        switch self {
        case .molitvi: return "Молитви"
        case .formuli: return "Формули"
        }
    }

    var icon: String {
        switch self {
        case .molitvi: return "hands.and.sparkles.fill"
        case .formuli: return "sparkles"
        }
    }
}

/// Навигационните дестинации — една карта за целия app.
enum Route: Hashable {
    case besediMenu
    case besediOtherMenu
    case besediList(BesediType)
    case besediCycle(BesediCycle)
    case beseda(BesedaSummary, String)      // summary + заявка за маркиране (може "")
    case bookMenu
    case nauka
    case zavet
    case simpleReader(SimpleSource)
    case simpleItem(SimpleSource, Int)
    case extraLibrary
    case extraList(String, String)
    case extraItem(Int)
    case favorites
    case notesList
    case noteEditor(NoteTarget)
    case notifications
}

struct ContentView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var data: DataStore

    var body: some View {
        Group {
            if data.state.isReady {
                MainTabView()
            } else {
                DownloadView()
            }
        }
        .overlay(alignment: .bottom) {
            SoundCloudHost()
                .environmentObject(env.soundcloud)
        }
        .task {
            await data.prepareFromBundleIfNeeded()
            await data.ensureExtraDataIfNeeded()
            env.openExtraIfReady()
        }
        .onChange(of: data.state) { _, newState in
            env.refreshAfterDataChange()
            if newState == .ready {
                Task {
                    await data.ensureExtraDataIfNeeded()
                    env.openExtraIfReady()
                }
            }
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject private var env: AppEnvironment
    @State private var tab = QARoute.initialTab
    @State private var homePath = QARoute.initialPath

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $homePath) {
                Group {
                    if QARoute.isBesedaHost {
                        QABesedaHost()
                    } else if QARoute.isNaukaReaderHost {
                        QANaukaReaderHost()
                    } else if QARoute.isZavetReaderHost {
                        QAZavetReaderHost()
                    } else {
                        HomeView()
                    }
                }
                .routeDestinations()
                .playerInset()
            }
            .tabItem { Label("Начало", systemImage: "house.fill") }
            .tag(0)

            NavigationStack {
                SearchView(initialQuery: QARoute.searchQuery).routeDestinations().playerInset()
            }
            .tabItem { Label("Търсене", systemImage: "magnifyingglass") }
            .tag(1)

            NavigationStack {
                Group {
                    if let qaSongID = QARoute.playSongID {
                        QAPlayHost(songID: qaSongID)
                    } else {
                        MusicView()
                    }
                }
                .routeDestinations()
                .playerInset()
            }
            .tabItem { Label("Музика", systemImage: "music.note") }
            .tag(2)

            NavigationStack {
                SettingsView().routeDestinations().playerInset()
            }
            .tabItem { Label("Настройки", systemImage: "gearshape.fill") }
            .tag(3)
        }
        .onReceive(NotificationCenter.default.publisher(for: .probujdaneGoHome)) { _ in
            tab = 0
            homePath = NavigationPath()
        }
    }
}

private extension View {
    /// Мини плейърът се закача за съдържанието на всеки таб (не за самия TabView —
    /// там safeAreaInset не се показва над таб бара).
    func playerInset() -> some View {
        modifier(PlayerInsetModifier())
    }
}

private struct PlayerInsetModifier: ViewModifier {
    /// Задължително `player` е отделен EnvironmentObject — промените в `env.player`
    /// не задействат обновяване на изглед, който следи само `env`.
    @EnvironmentObject private var player: AudioPlayer

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if player.currentSong != nil {
                PlayerBar()
            }
        }
    }
}

extension Notification.Name {
    /// „Начало“ — връща към корена на текущия таб.
    static let probujdaneGoHome = Notification.Name("bg.uzunov.probujdane.goHome")
}

/// Бутон „Начало“ в навигационната лента на всяка вътрешна страница.
struct HomeToolbarModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    NotificationCenter.default.post(name: .probujdaneGoHome, object: nil)
                } label: {
                    Label("Начало", systemImage: "house.fill")
                }
                .help("Към началото")
            }
        }
    }
}

extension View {
    func routeDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            RouteDestination(route: route).modifier(HomeToolbarModifier())
        }
    }
}

struct RouteDestination: View {
    let route: Route

    var body: some View {
        switch route {
        case .besediMenu:
            BesediMenuView(showOther: false)
        case .besediOtherMenu:
            BesediMenuView(showOther: true)
        case .besediList(let type):
            BesediListView(type: type)
        case .besediCycle(let cycle):
            BesediListView(type: .predSestrite, ids: cycle.ids, customTitle: cycle.title)
        case .beseda(let summary, let query):
            BesedaView(summary: summary, initialQuery: query)
        case .bookMenu:
            BookMenuView()
        case .nauka:
            NaukaView()
        case .zavet:
            ZavetView()
        case .simpleReader(let source):
            SimpleReaderView(source: source)
        case .simpleItem(let source, let id):
            SimpleItemView(source: source, itemID: id)
        case .extraLibrary:
            ExtraLibraryView()
        case .extraList(let collection, let title):
            ExtraListView(collection: collection, title: title)
        case .extraItem(let id):
            ExtraReaderView(itemID: id)
        case .favorites:
            FavoritesView()
        case .notesList:
            NotesListView()
        case .noteEditor(let target):
            NoteEditorView(target: target)
        case .notifications:
            NotificationPlaceholderView()
        }
    }
}
