package bg.uzunov.probujdane.ui.music

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import bg.uzunov.probujdane.data.ExtraRepository
import bg.uzunov.probujdane.data.MusicRepository
import bg.uzunov.probujdane.data.PlayerController
import bg.uzunov.probujdane.data.PlaylistRepository
import bg.uzunov.probujdane.data.UserRepository
import bg.uzunov.probujdane.data.model.ExtraItem
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.data.model.Playlist
import bg.uzunov.probujdane.data.model.Song
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

enum class MusicTab(val title: String) {
    Songs("Песни"),
    Panevritmia("Паневритмия"),
    Playlists("Плейлисти"),
}

data class MusicUiState(
    val loading: Boolean = true,
    val songs: List<Song> = emptyList(),
    val panevritmia: List<Song> = emptyList(),
    val notesOnly: List<ExtraItem> = emptyList(),
    val playlists: List<Playlist> = emptyList(),
    val query: String = "",
    val tab: MusicTab = MusicTab.Songs,
    /** Песен, за която питаме „Вокал или инструментал“ преди пускане. */
    val chooser: Song? = null,
    val message: String? = null,
) {
    val shownSongs: List<Song> get() = filter(songs)
    val shownPanevritmia: List<Song> get() = filter(panevritmia)
    val shownNotesOnly: List<ExtraItem>
        get() {
            val q = query.trim()
            return if (q.isEmpty()) notesOnly else notesOnly.filter { it.title.contains(q, ignoreCase = true) }
        }

    private fun filter(list: List<Song>): List<Song> {
        val q = query.trim()
        if (q.isEmpty()) return list
        return list.filter { it.title.contains(q, ignoreCase = true) }
    }
}

@HiltViewModel
class MusicViewModel @Inject constructor(
    private val repository: MusicRepository,
    private val playlists: PlaylistRepository,
    private val extra: ExtraRepository,
    private val player: PlayerController,
    private val user: UserRepository,
) : ViewModel() {

    private val _state = MutableStateFlow(MusicUiState())
    val state: StateFlow<MusicUiState> = _state.asStateFlow()

    init {
        viewModelScope.launch {
            val loaded = runCatching {
                withContext(Dispatchers.IO) {
                    val songs = repository.songs()
                    val panev = repository.panevritmia()
                    val notes = runCatching { extra.notesOnlyItems() }.getOrDefault(emptyList())
                    Triple(songs, panev, notes)
                }
            }.getOrDefault(Triple(emptyList(), emptyList(), emptyList()))
            _state.update {
                it.copy(
                    loading = false,
                    songs = loaded.first,
                    panevritmia = loaded.second,
                    notesOnly = loaded.third,
                )
            }
            reloadPlaylists()
        }
    }

    fun reloadPlaylists() {
        viewModelScope.launch {
            val list = withContext(Dispatchers.IO) {
                runCatching { playlists.playlists() }.getOrDefault(emptyList())
            }
            _state.update { it.copy(playlists = list) }
        }
    }

    fun onQueryChange(value: String) = _state.update { it.copy(query = value) }

    fun onTabChange(tab: MusicTab) = _state.update { it.copy(tab = tab) }

    /** Натискане върху песен: ако има и вокал, и инструментал — питаме. */
    fun onSongClick(song: Song, list: List<Song>, index: Int) {
        if (song.hasVocal && song.hasInstrumental) {
            _state.update { it.copy(chooser = song) }
            pendingList = list
            pendingIndex = index
        } else {
            player.play(list, index)
        }
    }

    private var pendingList: List<Song> = emptyList()
    private var pendingIndex: Int = 0

    fun dismissChooser() = _state.update { it.copy(chooser = null) }

    fun confirmChooser(type: PlayType) {
        val song = _state.value.chooser ?: return
        val list = pendingList.toMutableList()
        val index = pendingIndex
        if (index in list.indices) list[index] = list[index].withType(type)
        player.play(list.ifEmpty { listOf(song.withType(type)) }, index)
        _state.update { it.copy(chooser = null) }
    }

    fun playAs(song: Song, type: PlayType) {
        player.play(listOf(song.withType(type)), 0)
    }

    fun addToPlaylist(song: Song, playlistId: Int) {
        val type = if (song.hasVocal) PlayType.Vocal else PlayType.Instrumental
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.addSong(playlistId, song.id, type) }
            reloadPlaylists()
        }
    }

    fun toggleFavorite(song: Song) {
        viewModelScope.launch {
            user.toggleFavorite(
                UserRepository.Kinds.SONG,
                song.id.toString(),
                song.title,
                if (song.isPanevritmia) "Паневритмия" else "Песен",
            )
        }
    }

    fun createPlaylist(name: String) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.createPlaylist(name) }
            reloadPlaylists()
        }
    }

    fun deletePlaylist(id: Int) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.deletePlaylist(id) }
            reloadPlaylists()
        }
    }
}
