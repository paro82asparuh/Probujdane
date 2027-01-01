package bg.uzunov.probujdane.ui.besedi

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import bg.uzunov.probujdane.data.BesediRepository
import bg.uzunov.probujdane.data.ExtraRepository
import bg.uzunov.probujdane.data.SoundCloudController
import bg.uzunov.probujdane.data.SettingsRepository
import bg.uzunov.probujdane.data.ViewModes
import bg.uzunov.probujdane.data.UserRepository
import bg.uzunov.probujdane.data.db.HighlightEntity
import bg.uzunov.probujdane.data.db.NoteEntity
import bg.uzunov.probujdane.data.model.AudioLink
import bg.uzunov.probujdane.data.model.BesedaDetail
import bg.uzunov.probujdane.data.model.BesedaSummary
import bg.uzunov.probujdane.ui.BesedaRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

data class BesedaUiState(
    val loading: Boolean = true,
    val detail: BesedaDetail? = null,
    val starText: String? = null,
    val showStar: Boolean = false,
    val audio: List<AudioLink> = emptyList(),
    val favorite: Boolean = false,
    val textSize: Int = 18,
    val error: String? = null,
    val notes: List<NoteEntity> = emptyList(),
    val highlights: List<HighlightEntity> = emptyList(),
)

@HiltViewModel
class BesedaViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val besedi: BesediRepository,
    private val extra: ExtraRepository,
    private val user: UserRepository,
    private val settings: SettingsRepository,
    private val soundCloud: SoundCloudController,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<BesedaRoute>()

    val summary = BesedaSummary(route.link, route.name, route.day, route.month, route.year)

    private val _state = MutableStateFlow(BesedaUiState())
    val state: StateFlow<BesedaUiState> = _state.asStateFlow()

    /** Начин на четене от настройките: "scroll" или "book". */
    val viewMode: StateFlow<String> = settings.viewMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), ViewModes.SCROLL)

    /** Две страници една до друга (само при широк екран в режим „Книга“). */
    val twoPage: StateFlow<Boolean> = settings.twoPage
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    init {
        viewModelScope.launch {
            user.isFavorite(UserRepository.Kinds.BESEDA, summary.ref).collect { fav ->
                _state.update { it.copy(favorite = fav) }
            }
        }
        viewModelScope.launch {
            settings.textSize.collect { size -> _state.update { it.copy(textSize = size) } }
        }
        viewModelScope.launch {
            user.notesFor(UserRepository.Kinds.BESEDA, summary.ref).collect { list ->
                _state.update { it.copy(notes = list) }
            }
        }
        viewModelScope.launch {
            user.highlightsFor(UserRepository.Kinds.BESEDA, summary.ref).collect { list ->
                _state.update { it.copy(highlights = list) }
            }
        }
        viewModelScope.launch {
            val result = runCatching {
                withContext(Dispatchers.IO) {
                    val detail = besedi.detail(summary)
                    val star = extra.starTextForBeseda(summary.ref)
                    val audio = extra.besedaAudio(summary.link)
                    Triple(detail, star, audio)
                }
            }
            result.onSuccess { (detail, star, audio) ->
                _state.update {
                    it.copy(loading = false, detail = detail, starText = star, audio = audio, error = null)
                }
            }.onFailure { e ->
                _state.update { it.copy(loading = false, error = e.message ?: "не може да се чете базата") }
            }
        }
    }

    fun toggleFavorite() {
        viewModelScope.launch {
            user.toggleFavorite(
                UserRepository.Kinds.BESEDA,
                summary.ref,
                summary.name,
                summary.dateText,
            )
        }
    }

    fun toggleStar() = _state.update { it.copy(showStar = !it.showStar) }

    /** Пуска записа във вградения SoundCloud плейър (като iOS). */
    fun playAudio(audio: AudioLink) = soundCloud.play(audio, summary.name)

    fun addNote(body: String) {
        val text = body.trim()
        if (text.isEmpty()) return
        viewModelScope.launch {
            user.addNote(UserRepository.Kinds.BESEDA, summary.ref, summary.name, text)
        }
    }

    fun deleteNote(id: Long) {
        viewModelScope.launch { user.deleteNote(id) }
    }

    fun addHighlight(block: Int, text: String, color: String, note: String) {
        viewModelScope.launch {
            user.addHighlight(
                kind = UserRepository.Kinds.BESEDA,
                ref = summary.ref,
                title = summary.name,
                block = block,
                text = text.trim().take(600),
                color = color,
                note = note.trim(),
            )
        }
    }

    fun deleteHighlight(id: Long) {
        viewModelScope.launch { user.deleteHighlight(id) }
    }
}
