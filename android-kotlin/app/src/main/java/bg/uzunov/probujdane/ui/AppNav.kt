package bg.uzunov.probujdane.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScaffoldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import bg.uzunov.probujdane.data.DataBootstrap
import bg.uzunov.probujdane.data.model.BesediType
import bg.uzunov.probujdane.ui.besedi.BesedaScreen
import bg.uzunov.probujdane.ui.besedi.BesediListScreen
import bg.uzunov.probujdane.ui.besedi.BesediMenuScreen
import bg.uzunov.probujdane.ui.common.BookModeState
import bg.uzunov.probujdane.ui.books.BooksMenuScreen
import bg.uzunov.probujdane.ui.books.NaukaChapterScreen
import bg.uzunov.probujdane.ui.books.NaukaScreen
import bg.uzunov.probujdane.ui.books.SimpleTextListScreen
import bg.uzunov.probujdane.ui.books.SimpleTextScreen
import bg.uzunov.probujdane.ui.books.ZavetChapterScreen
import bg.uzunov.probujdane.ui.books.ZavetScreen
import bg.uzunov.probujdane.ui.favorites.FavoritesScreen
import bg.uzunov.probujdane.ui.home.HomeScreen
import bg.uzunov.probujdane.ui.import.ImportScreen
import bg.uzunov.probujdane.ui.library.BibleTocScreen
import bg.uzunov.probujdane.ui.library.ExtraListScreen
import bg.uzunov.probujdane.ui.library.ExtraReaderScreen
import bg.uzunov.probujdane.ui.music.MiniPlayerBar
import bg.uzunov.probujdane.ui.music.MusicScreen
import bg.uzunov.probujdane.ui.music.PlayerScreen
import bg.uzunov.probujdane.ui.music.PlaylistScreen
import bg.uzunov.probujdane.ui.notes.NotesScreen
import bg.uzunov.probujdane.ui.pdf.PdfScreen
import bg.uzunov.probujdane.ui.search.SearchScreen
import bg.uzunov.probujdane.ui.settings.SettingsScreen
import bg.uzunov.probujdane.ui.soundcloud.SoundCloudHost

/** Долните раздели — като TabView в iOS: Начало, Търсене, Музика, Настройки. */
private enum class Tab(val route: Any, val title: String, val icon: ImageVector) {
    Home(HomeRoute, "Начало", Icons.Filled.Home),
    Search(SearchRoute, "Търсене", Icons.Filled.Search),
    Music(MusicRoute, "Музика", Icons.Filled.MusicNote),
    Settings(SettingsRoute, "Настройки", Icons.Filled.Settings),
}

@Composable
fun AppNav() {
    // Първо стартиране: разопаковане на вградените архиви (besedi_sqlite.zip, beinsabg_extra.zip).
    val phase by DataBootstrap.phase.collectAsState()
    if (phase != DataBootstrap.Phase.Ready) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text("Подготвяне на данните…")
        }
        return
    }

    val nav = rememberNavController()
    val backStack by nav.currentBackStackEntryAsState()
    val currentRoute = backStack?.destination?.route.orEmpty()
    val onPlayerScreen = currentRoute.startsWith("bg.uzunov.probujdane.ui.PlayerRoute") ||
        currentRoute.startsWith("bg.uzunov.probujdane.ui.PdfRoute")

    val routeTab = when {
        currentRoute.startsWith("bg.uzunov.probujdane.ui.HomeRoute") -> Tab.Home
        currentRoute.startsWith("bg.uzunov.probujdane.ui.SearchRoute") -> Tab.Search
        currentRoute.startsWith("bg.uzunov.probujdane.ui.MusicRoute") -> Tab.Music
        currentRoute.startsWith("bg.uzunov.probujdane.ui.SettingsRoute") -> Tab.Settings
        else -> null
    }
    // Като в iOS: лентата с разделите остава видима и на под-екраните; помним
    // последния избран раздел, за да е маркиран и когато сме влязло навътре.
    var currentTab by rememberSaveable { mutableStateOf(Tab.Home) }
    LaunchedEffect(routeTab) { if (routeTab != null) currentTab = routeTab }
    // Режим „Книга“: четящият екран е наистина цял екран — долната лента с
    // разделите (и мини плейърът) се скриват; връщат се при изход от беседата.
    val bookMode = BookModeState.active

    Box(modifier = Modifier.fillMaxSize()) {
    Scaffold(
        bottomBar = {
            if (!bookMode) {
                Column {
                    if (!onPlayerScreen) {
                        MiniPlayerBar(onOpen = { nav.navigate(PlayerRoute()) })
                    }
                    NavigationBar {
                        Tab.entries.forEach { tab ->
                            NavigationBarItem(
                                selected = currentTab == tab,
                                onClick = {
                                    if (routeTab != tab) nav.switchTab(tab)
                                },
                                icon = { Icon(tab.icon, contentDescription = tab.title) },
                                label = { Text(tab.title) },
                            )
                        }
                    }
                }
            }
        },
        contentWindowInsets = if (bookMode) WindowInsets(0, 0, 0, 0) else ScaffoldDefaults.contentWindowInsets,
    ) { padding ->
        NavHost(
            navController = nav,
            startDestination = HomeRoute,
            modifier = Modifier.padding(padding),
        ) {
            composable<HomeRoute> {
                HomeScreen(
                    onBesedi = { nav.navigate(BesediMenuRoute) },
                    onBooks = { nav.navigate(BooksRoute) },
                    onMolitvi = { nav.navigate(SimpleTextListRoute("molitvi", "Молитви")) },
                    onFormuli = { nav.navigate(SimpleTextListRoute("formuli", "Формули")) },
                    onFavorites = { nav.navigate(FavoritesRoute) },
                    onNotes = { nav.navigate(NotesRoute) },
                )
            }
            composable<BesediMenuRoute> {
                BesediMenuScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { type -> nav.navigate(BesediListRoute(type.id)) },
                    onCycle = { ids, title ->
                        nav.navigate(BesediListRoute(BesediType.PredSestrite.id, ids, title))
                    },
                )
            }
            composable<BesediListRoute> {
                BesediListScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { s ->
                        nav.navigate(BesedaRoute(s.link, s.name, s.day, s.month, s.year))
                    },
                )
            }
            composable<BesedaRoute> {
                BesedaScreen(onBack = { nav.popBackStack() })
            }
            composable<SearchRoute> {
                SearchScreen(
                    onOpen = { item ->
                        when (item.source) {
                            // При „Навсякъде“ резултатите носят своя конкретен източник.
                            bg.uzunov.probujdane.data.SearchSource.All -> Unit

                            bg.uzunov.probujdane.data.SearchSource.Besedi -> {
                                val parts = item.ref.split("|")
                                if (parts.size == 5) {
                                    nav.navigate(
                                        BesedaRoute(
                                            parts[0],
                                            parts[1],
                                            parts[2].toIntOrNull() ?: 1,
                                            parts[3].toIntOrNull() ?: 1,
                                            parts[4].toIntOrNull() ?: 1900,
                                        )
                                    )
                                }
                            }

                            bg.uzunov.probujdane.data.SearchSource.Molitvi ->
                                nav.navigate(SimpleTextRoute("molitvi", item.ref.toIntOrNull() ?: 0))

                            bg.uzunov.probujdane.data.SearchSource.Formuli ->
                                nav.navigate(SimpleTextRoute("formuli", item.ref.toIntOrNull() ?: 0))

                            bg.uzunov.probujdane.data.SearchSource.Nauka ->
                                nav.navigate(NaukaChapterRoute(item.ref.toIntOrNull() ?: 0))

                            bg.uzunov.probujdane.data.SearchSource.Zavet ->
                                nav.navigate(ZavetChapterRoute(item.ref.toIntOrNull() ?: 7))

                            bg.uzunov.probujdane.data.SearchSource.Music ->
                                nav.navigate(PlayerRoute(item.ref.toIntOrNull() ?: 0))

                            bg.uzunov.probujdane.data.SearchSource.Extra ->
                                nav.navigate(ExtraReaderRoute(item.ref.toIntOrNull() ?: 0))
                        }
                    },
                )
            }
            composable<NotesRoute> {
                NotesScreen(
                    onBack = { nav.popBackStack() },
                    onOpenBeseda = { link, name, day, month, year ->
                        nav.navigate(BesedaRoute(link, name, day, month, year))
                    },
                )
            }
            composable<FavoritesRoute> {
                FavoritesScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { fav ->
                        when (fav.kind) {
                            "beseda" -> {
                                val parts = fav.ref.split("|")
                                if (parts.size == 4) {
                                    val year = parts[1].toIntOrNull()
                                    val month = parts[2].toIntOrNull()
                                    val day = parts[3].toIntOrNull()
                                    if (year != null && month != null && day != null) {
                                        nav.navigate(BesedaRoute(parts[0], fav.title, day, month, year))
                                    }
                                }
                            }

                            "song" -> nav.navigate(PlayerRoute(fav.ref.toIntOrNull() ?: 0))
                            "simple" -> {
                                val parts = fav.ref.split("|")
                                if (parts.size == 2) {
                                    nav.navigate(SimpleTextRoute(parts[0], parts[1].toIntOrNull() ?: 0))
                                }
                            }

                            "extra" -> nav.navigate(ExtraReaderRoute(fav.ref.toIntOrNull() ?: 0))
                        }
                    },
                )
            }
            composable<SettingsRoute> {
                // Импортът на данни и „Свали всички песни“ са премахнати от Настройки
                // (по искане на собственика); екранът за импорт остава само за вътрешна употреба.
                SettingsScreen()
            }
            composable<ImportRoute> {
                ImportScreen(
                    onBack = { nav.popBackStack() },
                    onImported = { nav.popBackStack() },
                )
            }

            // Книги и библиотека
            composable<BooksRoute> {
                BooksMenuScreen(
                    onBack = { nav.popBackStack() },
                    onNauka = { nav.navigate(NaukaRoute) },
                    onZavet = { nav.navigate(ZavetRoute) },
                    onCollection = { id, title -> nav.navigate(ExtraListRoute(id, title)) },
                )
            }
            composable<NaukaRoute> {
                NaukaScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { id -> nav.navigate(NaukaChapterRoute(id)) },
                )
            }
            composable<NaukaChapterRoute> { NaukaChapterScreen(onBack = { nav.popBackStack() }) }
            composable<ZavetRoute> {
                ZavetScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { id -> nav.navigate(ZavetChapterRoute(id)) },
                )
            }
            composable<ZavetChapterRoute> { ZavetChapterScreen(onBack = { nav.popBackStack() }) }
            composable<SimpleTextListRoute> {
                SimpleTextListScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { source, id -> nav.navigate(SimpleTextRoute(source, id)) },
                )
            }
            composable<SimpleTextRoute> { SimpleTextScreen(onBack = { nav.popBackStack() }) }

            // Музика
            composable<MusicRoute> {
                MusicScreen(
                    onOpenPlaylist = { id -> nav.navigate(PlaylistRoute(id)) },
                    onOpenExtraItem = { id -> nav.navigate(ExtraReaderRoute(id)) },
                    onOpenPlayer = { nav.navigate(PlayerRoute()) },
                )
            }
            composable<PlayerRoute> {
                PlayerScreen(
                    onBack = { nav.popBackStack() },
                    onOpenPdf = { path, title -> nav.navigate(PdfRoute(path, title)) },
                )
            }
            composable<PlaylistRoute> {
                PlaylistScreen(
                    onBack = { nav.popBackStack() },
                    onOpenPlayer = { nav.navigate(PlayerRoute()) },
                )
            }

            // Библиотека
            composable<ExtraListRoute> {
                ExtraListScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { id -> nav.navigate(ExtraReaderRoute(id)) },
                )
            }
            composable<ExtraReaderRoute> {
                ExtraReaderScreen(
                    onBack = { nav.popBackStack() },
                    onOpenPdf = { path, title -> nav.navigate(PdfRoute(path, title)) },
                )
            }
            composable<BibleTocRoute> {
                BibleTocScreen(
                    onBack = { nav.popBackStack() },
                    onOpen = { itemId -> nav.navigate(ExtraReaderRoute(itemId)) },
                )
            }
            composable<PdfRoute> { PdfScreen(onBack = { nav.popBackStack() }) }
        }
    }
        // Като в iOS: SoundCloud плейърът е отдолу върху екрана (не в лентата),
        // така музиката продължава и докато четеш друга беседа.
        SoundCloudHost(modifier = Modifier.align(Alignment.BottomCenter))
    }
}

private fun NavHostController.switchTab(tab: Tab) {
    navigate(tab.route) {
        popUpTo(HomeRoute) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}
