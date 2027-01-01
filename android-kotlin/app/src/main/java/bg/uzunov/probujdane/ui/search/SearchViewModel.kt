package bg.uzunov.probujdane.ui.search

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import bg.uzunov.probujdane.data.SearchRepository
import bg.uzunov.probujdane.data.SearchResultItem
import bg.uzunov.probujdane.data.SearchSource
import bg.uzunov.probujdane.data.model.SearchMode
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

data class SearchUiState(
    val query: String = "",
    val mode: SearchMode = SearchMode.EveryWord,
    val source: SearchSource = SearchSource.All,
    val searching: Boolean = false,
    val hits: List<SearchResultItem> = emptyList(),
    val executed: Boolean = false,
    val error: String? = null,
)

@HiltViewModel
class SearchViewModel @Inject constructor(
    private val repository: SearchRepository,
) : ViewModel() {

    private val _state = MutableStateFlow(SearchUiState())
    val state: StateFlow<SearchUiState> = _state.asStateFlow()

    fun onQueryChange(value: String) = _state.update { it.copy(query = value) }

    fun onModeChange(mode: SearchMode) {
        _state.update { it.copy(mode = mode) }
        if (_state.value.executed) search()
    }

    fun onSourceChange(source: SearchSource) {
        _state.update { it.copy(source = source) }
        if (_state.value.executed) search()
    }

    fun search() {
        val q = _state.value.query.trim()
        if (q.isEmpty()) return
        val mode = _state.value.mode
        val source = _state.value.source
        viewModelScope.launch {
            _state.update { it.copy(searching = true, error = null) }
            val result = runCatching {
                withContext(Dispatchers.IO) { repository.search(q, mode, source) }
            }
            result.onSuccess { hits ->
                _state.update { it.copy(searching = false, hits = hits, executed = true) }
            }.onFailure { e ->
                _state.update {
                    it.copy(searching = false, hits = emptyList(), executed = true, error = e.message)
                }
            }
        }
    }
}
