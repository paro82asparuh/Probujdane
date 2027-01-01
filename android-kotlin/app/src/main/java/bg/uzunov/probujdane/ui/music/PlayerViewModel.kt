package bg.uzunov.probujdane.ui.music

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import bg.uzunov.probujdane.data.ExtraRepository
import bg.uzunov.probujdane.data.MusicRepository
import bg.uzunov.probujdane.data.PlayerController
import bg.uzunov.probujdane.data.PlayerState
import bg.uzunov.probujdane.data.PlaylistRepository
import bg.uzunov.probujdane.data.SettingsRepository
import bg.uzunov.probujdane.data.UserRepository
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.data.model.Playlist
import bg.uzunov.probujdane.data.model.Song
import bg.uzunov.probujdane.ui.PlayerRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

data class PlayerUiState(
    val song: Song? = null,
    val loading: Boolean = true,
    val notesPath: String? = null,
    val favorite: Boolean = false,
    val playlists: List<Playlist> = emptyList(),
    val textSize: Int = 18,
    val showNotes: Boolean = false,
    val note: String? = null,
)

@HiltViewModel
class PlayerViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val music: MusicRepository,
    private val extra: ExtraRepository,
    private val user: UserRepository,
    private val settings: SettingsRepository,
    private val playlists: PlaylistRepository,
    val player: PlayerController,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<PlayerRoute>()

    private val _state = MutableStateFlow(PlayerUiState())
    val state: StateFlow<PlayerUiState> = _state.asStateFlow()

    val playerState: StateFlow<PlayerState> = player.state

    init {
        // PlayerRoute(id) — пусни тази песен; PlayerRoute(0) — покажи текущата.
        if (route.id > 0 && player.state.value.songId != route.id) {
            viewModelScope.launch {
                val song = withContext(Dispatchers.IO) { music.song(route.id) }
                if (song != null) player.play(song, song.initialPlayType)
            }
        }
        viewModelScope.launch {
            settings.textSize.collect { size -> _state.update { it.copy(textSize = size) } }
        }
        viewModelScope.launch {
            val lists = withContext(Dispatchers.IO) {
                runCatching { playlists.playlists() }.getOrDefault(emptyList())
            }
            _state.update { it.copy(playlists = lists) }
        }
        // Следим текущата песен (при смяна в опашката се сменя и текстът/нотите).
        viewModelScope.launch {
            player.state.collectLatest { ps ->
                if (ps.songId < 0) {
                    _state.update { it.copy(song = null, loading = false, notesPath = null) }
                    return@collectLatest
                }
                if (_state.value.song?.id == ps.songId && !_state.value.loading) return@collectLatest
                val song = withContext(Dispatchers.IO) {
                    runCatching { music.song(ps.songId) }.getOrNull()
                }
                val notes = withContext(Dispatchers.IO) {
                    runCatching {
                        extra.notesMediaPath(ps.songId)?.let { rel -> extra.mediaFile(rel)?.absolutePath }
                    }.getOrNull()
                }
                _state.update {
                    it.copy(song = song, notesPath = notes, loading = false, showNotes = false)
                }
            }
        }
        viewModelScope.launch {
            player.state.collectLatest { ps ->
                if (ps.songId < 0) return@collectLatest
                user.isFavorite(UserRepository.Kinds.SONG, ps.songId.toString()).collect { fav ->
                    _state.update { it.copy(favorite = fav) }
                }
            }
        }
    }

    fun toggleFavorite() {
        val song = _state.value.song ?: return
        viewModelScope.launch {
            user.toggleFavorite(
                UserRepository.Kinds.SONG,
                song.id.toString(),
                song.title,
                if (song.isPanevritmia) "Паневритмия" else "Песен",
            )
        }
    }

    fun setShowNotes(value: Boolean) = _state.update { it.copy(showNotes = value) }

    fun addToPlaylist(playlistId: Int, type: PlayType) {
        val song = _state.value.song ?: return
        viewModelScope.launch {
            withContext(Dispatchers.IO) { playlists.addSong(playlistId, song.id, type) }
        }
    }

    fun addNote(body: String) {
        val song = _state.value.song ?: return
        val text = body.trim()
        if (text.isEmpty()) return
        viewModelScope.launch {
            user.addNote(UserRepository.Kinds.SONG, song.id.toString(), song.title, text)
        }
    }

    fun togglePlay() = player.toggle()
    fun next() = player.next()
    fun previous() = player.previous()
    fun seekTo(positionMs: Long) = player.seekTo(positionMs)
    fun switchType(type: PlayType) = player.switchPlayType(type)
    fun stop() = player.stop()
}
