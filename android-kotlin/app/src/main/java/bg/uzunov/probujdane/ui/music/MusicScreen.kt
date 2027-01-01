package bg.uzunov.probujdane.ui.music

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.data.model.Song
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import java.io.File

@Composable
fun MusicScreen(
    onOpenPlaylist: (Int) -> Unit,
    onOpenExtraItem: (Int) -> Unit,
    onOpenPlayer: () -> Unit,
    navigationBar: @Composable () -> Unit = {},
    viewModel: MusicViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val context = LocalContext.current
    var newPlaylistDialog by remember { mutableStateOf(false) }
    var newPlaylistName by remember { mutableStateOf("") }

    ScreenScaffold(
        title = "Музика",
        bottomBar = navigationBar,
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            SingleChoiceSegmentedButtonRow(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
            ) {
                MusicTab.entries.forEachIndexed { index, tab ->
                    SegmentedButton(
                        selected = state.tab == tab,
                        onClick = { viewModel.onTabChange(tab) },
                        shape = SegmentedButtonDefaults.itemShape(index = index, count = MusicTab.entries.size),
                    ) { Text(tab.title) }
                }
            }

            if (state.tab != MusicTab.Playlists) {
                OutlinedTextField(
                    value = state.query,
                    onValueChange = viewModel::onQueryChange,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp),
                    singleLine = true,
                    placeholder = { Text("Търсене на песен") },
                )
            }

            if (state.loading) {
                Text("Зареждане…", modifier = Modifier.padding(16.dp))
                return@ScreenScaffold
            }

            when (state.tab) {
                MusicTab.Songs -> LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(state.shownSongs, key = { it.id }) { song ->
                        SongRow(
                            song = song,
                            hasLocalFile = hasLocalFile(context, song),
                            onPlay = {
                                val list = state.shownSongs
                                viewModel.onSongClick(song, list, list.indexOf(song))
                                if (!(song.hasVocal && song.hasInstrumental)) onOpenPlayer()
                            },
                            onPlayAs = { viewModel.playAs(song, it) },
                            onAddToPlaylist = { viewModel.addToPlaylist(song, it) },
                            onFavorite = { viewModel.toggleFavorite(song) },
                            playlists = state.playlists,
                        )
                    }
                    if (state.shownNotesOnly.isNotEmpty()) {
                        item(key = "notes-only-header") {
                            Text(
                                "Само ноти (без аудио)",
                                style = MaterialTheme.typography.labelLarge,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
                            )
                        }
                        items(state.shownNotesOnly, key = { "extra-${it.id}" }) { item ->
                            ListItem(
                                headlineContent = { Text(item.title) },
                                supportingContent = { Text("ноти · без аудио") },
                                leadingContent = { Icon(Icons.Filled.PlayArrow, contentDescription = null) },
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { onOpenExtraItem(item.id) },
                            )
                        }
                    }
                    if (state.shownSongs.isEmpty() && state.shownNotesOnly.isEmpty()) {
                        item {
                            Text(
                                "Няма песни",
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(16.dp),
                            )
                        }
                    }
                }

                MusicTab.Panevritmia -> LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(state.shownPanevritmia, key = { it.id }) { song ->
                        SongRow(
                            song = song,
                            hasLocalFile = hasLocalFile(context, song),
                            onPlay = {
                                val list = state.shownPanevritmia
                                viewModel.onSongClick(song, list, list.indexOf(song))
                                if (!(song.hasVocal && song.hasInstrumental)) onOpenPlayer()
                            },
                            onPlayAs = { viewModel.playAs(song, it) },
                            onAddToPlaylist = { viewModel.addToPlaylist(song, it) },
                            onFavorite = { viewModel.toggleFavorite(song) },
                            playlists = state.playlists,
                        )
                    }
                }

                MusicTab.Playlists -> LazyColumn(modifier = Modifier.fillMaxSize()) {
                    item {
                        ListItem(
                            headlineContent = { Text("Нов плейлист") },
                            leadingContent = { Icon(Icons.Filled.Add, contentDescription = null) },
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { newPlaylistDialog = true },
                        )
                    }
                    item {
                        Text(
                            "Плейлисти",
                            style = MaterialTheme.typography.labelLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
                        )
                    }
                    items(state.playlists, key = { it.id }) { playlist ->
                        ListItem(
                            headlineContent = { Text(playlist.name) },
                            supportingContent = { Text("${playlist.songs.size} песни") },
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { onOpenPlaylist(playlist.id) },
                        )
                    }
                }
            }
        }
    }

    // Избор „Вокал / Инструментал“ преди пускане
    val chooser = state.chooser
    if (chooser != null) {
        AlertDialog(
            onDismissRequest = { viewModel.dismissChooser() },
            title = { Text("Пусни „${chooser.title}“ като") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    TextButton(onClick = {
                        viewModel.confirmChooser(PlayType.Vocal)
                        onOpenPlayer()
                    }) { Text("Вокал") }
                    TextButton(onClick = {
                        viewModel.confirmChooser(PlayType.Instrumental)
                        onOpenPlayer()
                    }) { Text("Инструментал") }
                }
            },
            confirmButton = {
                TextButton(onClick = { viewModel.dismissChooser() }) { Text("Отказ") }
            },
        )
    }

    if (newPlaylistDialog) {
        AlertDialog(
            onDismissRequest = { newPlaylistDialog = false },
            title = { Text("Нов плейлист") },
            text = {
                OutlinedTextField(
                    value = newPlaylistName,
                    onValueChange = { newPlaylistName = it },
                    label = { Text("Име") },
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.createPlaylist(newPlaylistName)
                    newPlaylistName = ""
                    newPlaylistDialog = false
                }) { Text("Създай") }
            },
            dismissButton = {
                TextButton(onClick = { newPlaylistDialog = false }) { Text("Отказ") }
            },
        )
    }
}

private fun hasLocalFile(context: android.content.Context, song: Song): Boolean {
    val name = song.fileName(song.initialPlayType)
    if (name.isBlank()) return false
    val dir = context.getExternalFilesDir(null) ?: context.filesDir
    return File(dir, "${song.folder}/$name").exists()
}

@Composable
private fun SongRow(
    song: Song,
    hasLocalFile: Boolean,
    onPlay: () -> Unit,
    onPlayAs: (PlayType) -> Unit,
    onAddToPlaylist: (Int) -> Unit,
    onFavorite: () -> Unit,
    playlists: List<bg.uzunov.probujdane.data.model.Playlist>,
) {
    var menuOpen by remember { mutableStateOf(false) }
    ListItem(
        headlineContent = { Text(song.title) },
        supportingContent = {
            val parts = mutableListOf<String>()
            if (song.hasVocal) parts.add("вокал")
            if (song.hasInstrumental) parts.add("инстр.")
            Text(parts.joinToString(" · ").ifBlank { if (song.isPanevritmia) "паневритмия" else "песен" })
        },
        trailingContent = {
            Row {
                IconButton(onClick = onPlay) {
                    Icon(
                        if (hasLocalFile) Icons.Filled.PlayArrow else Icons.Filled.ArrowDownward,
                        contentDescription = "Пусни",
                    )
                }
                IconButton(onClick = { menuOpen = true }) {
                    Icon(Icons.Filled.MoreVert, contentDescription = "Още")
                }
                DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                    DropdownMenuItem(
                        text = { Text("В любими") },
                        onClick = {
                            onFavorite()
                            menuOpen = false
                        },
                    )
                    if (song.hasVocal) {
                        DropdownMenuItem(
                            text = { Text("Пусни вокал") },
                            onClick = {
                                onPlayAs(PlayType.Vocal)
                                menuOpen = false
                            },
                        )
                    }
                    if (song.hasInstrumental) {
                        DropdownMenuItem(
                            text = { Text("Пусни инструментал") },
                            onClick = {
                                onPlayAs(PlayType.Instrumental)
                                menuOpen = false
                            },
                        )
                    }
                    playlists.forEach { playlist ->
                        DropdownMenuItem(
                            text = { Text("Добави в „${playlist.name}“") },
                            onClick = {
                                onAddToPlaylist(playlist.id)
                                menuOpen = false
                            },
                        )
                    }
                }
            }
        },
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onPlay() },
    )
}
