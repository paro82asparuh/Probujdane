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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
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
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import bg.uzunov.probujdane.data.MusicRepository
import bg.uzunov.probujdane.data.PlayerController
import bg.uzunov.probujdane.data.PlaylistRepository
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.data.model.Song
import bg.uzunov.probujdane.ui.PlaylistRoute
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

data class PlaylistEntry(val song: Song, val playType: PlayType)

data class PlaylistUiState(
    val name: String = "",
    val entries: List<PlaylistEntry> = emptyList(),
    val allSongs: List<Song> = emptyList(),
    val loading: Boolean = true,
    val addQuery: String = "",
) {
    val addable: List<Song>
        get() {
            val q = addQuery.trim()
            return if (q.isEmpty()) allSongs else allSongs.filter { it.title.contains(q, ignoreCase = true) }
        }
}

@HiltViewModel
class PlaylistViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val playlists: PlaylistRepository,
    private val music: MusicRepository,
    private val player: PlayerController,
) : ViewModel() {
    private val route = savedStateHandle.toRoute<PlaylistRoute>()
    val playlistId: Int = route.id

    private val _state = MutableStateFlow(PlaylistUiState())
    val state: StateFlow<PlaylistUiState> = _state.asStateFlow()

    init {
        reload()
        viewModelScope.launch {
            val all = withContext(Dispatchers.IO) {
                runCatching { music.allSongs() }.getOrDefault(emptyList())
            }
            _state.update { it.copy(allSongs = all) }
        }
    }

    fun reload() {
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val playlist = playlists.playlist(playlistId)
                    val entries = playlist?.songs?.mapIndexedNotNull { index, songId ->
                        val song = music.song(songId) ?: return@mapIndexedNotNull null
                        PlaylistEntry(song, playlist.playTypes.getOrElse(index) { PlayType.Vocal })
                    }.orEmpty()
                    playlist?.name.orEmpty() to entries
                }.getOrDefault("" to emptyList())
            }
            _state.update { it.copy(name = result.first, entries = result.second, loading = false) }
        }
    }

    fun removeAt(index: Int) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.removeSongAt(playlistId, index) }
            reload()
        }
    }

    fun addSong(song: Song) {
        val type = if (song.hasVocal) PlayType.Vocal else PlayType.Instrumental
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.addSong(playlistId, song.id, type) }
            reload()
        }
    }

    fun rename(name: String) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.renamePlaylist(playlistId, name) }
            reload()
        }
    }

    fun delete() {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.deletePlaylist(playlistId) }
        }
    }

    fun onAddQueryChange(value: String) = _state.update { it.copy(addQuery = value) }

    /** Пусни целия плейлист от дадена позиция. */
    fun playFrom(index: Int) {
        val songs = _state.value.entries.map { it.song.withType(it.playType) }
        if (songs.isEmpty()) return
        player.play(songs, index)
    }
}

@Composable
fun PlaylistScreen(
    onBack: () -> Unit,
    onOpenPlayer: () -> Unit,
    viewModel: PlaylistViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    var menuOpen by remember { mutableStateOf(false) }
    var addDialog by remember { mutableStateOf(false) }
    var renameDialog by remember { mutableStateOf(false) }
    var renameText by remember { mutableStateOf("") }

    ScreenScaffold(
        title = state.name.ifBlank { "Плейлист" },
        onBack = onBack,
        actions = {
            IconButton(onClick = { addDialog = true }) {
                Icon(Icons.Filled.Add, contentDescription = "Добави песен")
            }
            IconButton(onClick = { menuOpen = true }) {
                Icon(Icons.Filled.MoreVert, contentDescription = "Още")
            }
            DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                DropdownMenuItem(
                    text = { Text("Пусни всички") },
                    onClick = {
                        menuOpen = false
                        viewModel.playFrom(0)
                        onOpenPlayer()
                    },
                )
                DropdownMenuItem(
                    text = { Text("Преименувай") },
                    onClick = {
                        menuOpen = false
                        renameText = state.name
                        renameDialog = true
                    },
                )
                if (viewModel.playlistId > 2) {
                    DropdownMenuItem(
                        text = { Text("Изтрий плейлиста") },
                        onClick = {
                            menuOpen = false
                            viewModel.delete()
                            onBack()
                        },
                    )
                }
            }
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            if (state.loading) {
                Text("Зареждане…", modifier = Modifier.padding(16.dp))
                return@ScreenScaffold
            }
            if (state.entries.isEmpty()) {
                Text(
                    "Плейлистът е празен. Добавете песни от менюто горе вдясно.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(16.dp),
                )
                return@ScreenScaffold
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp),
                verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    "${state.entries.size} песни",
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                TextButton(onClick = {
                    viewModel.playFrom(0)
                    onOpenPlayer()
                }) { Text("Пусни всички") }
            }
            LazyColumn(modifier = Modifier.fillMaxSize()) {
                itemsIndexed(state.entries, key = { index, entry -> "$index-${entry.song.id}" }) { index, entry ->
                    ListItem(
                        headlineContent = { Text(entry.song.title) },
                        supportingContent = {
                            Text(if (entry.playType == PlayType.Instrumental) "инстр." else "вокал")
                        },
                        trailingContent = {
                            IconButton(onClick = { viewModel.removeAt(index) }) {
                                Icon(Icons.Filled.Delete, contentDescription = "Премахни")
                            }
                        },
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                viewModel.playFrom(index)
                                onOpenPlayer()
                            },
                    )
                }
            }
        }
    }

    if (addDialog) {
        AlertDialog(
            onDismissRequest = { addDialog = false },
            title = { Text("Добави песен") },
            text = {
                Column {
                    OutlinedTextField(
                        value = state.addQuery,
                        onValueChange = viewModel::onAddQueryChange,
                        label = { Text("Търсене на песен") },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    LazyColumn(modifier = Modifier.fillMaxWidth()) {
                        items(state.addable.take(60), key = { it.id }) { song ->
                            ListItem(
                                headlineContent = { Text(song.title) },
                                supportingContent = {
                                    Text(if (song.isPanevritmia) "Паневритмия" else "Песен")
                                },
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        viewModel.addSong(song)
                                        addDialog = false
                                    },
                            )
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { addDialog = false }) { Text("Готово") }
            },
        )
    }

    if (renameDialog) {
        AlertDialog(
            onDismissRequest = { renameDialog = false },
            title = { Text("Преименувай") },
            text = {
                OutlinedTextField(
                    value = renameText,
                    onValueChange = { renameText = it },
                    label = { Text("Име") },
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.rename(renameText)
                    renameDialog = false
                }) { Text("Запази") }
            },
            dismissButton = {
                TextButton(onClick = { renameDialog = false }) { Text("Отказ") }
            },
        )
    }
}

