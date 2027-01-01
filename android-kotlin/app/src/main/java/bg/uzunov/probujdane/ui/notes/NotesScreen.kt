package bg.uzunov.probujdane.ui.notes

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
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import bg.uzunov.probujdane.data.UserRepository
import bg.uzunov.probujdane.data.db.HighlightEntity
import bg.uzunov.probujdane.data.db.NoteEntity
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject

@HiltViewModel
class NotesViewModel @Inject constructor(
    private val user: UserRepository,
) : ViewModel() {

    val notes: StateFlow<List<NoteEntity>> =
        user.notes.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val highlights: StateFlow<List<HighlightEntity>> =
        user.allHighlights.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    fun deleteNote(id: Long) {
        viewModelScope.launch { user.deleteNote(id) }
    }

    fun deleteHighlight(id: Long) {
        viewModelScope.launch { user.deleteHighlight(id) }
    }
}

@Composable
fun NotesScreen(
    onBack: () -> Unit,
    onOpenBeseda: (String, String, Int, Int, Int) -> Unit,
    viewModel: NotesViewModel = hiltViewModel(),
) {
    val notes by viewModel.notes.collectAsStateWithLifecycle()
    val highlights by viewModel.highlights.collectAsStateWithLifecycle()
    var tab by remember { mutableStateOf(0) }

    ScreenScaffold(title = "Бележки и маркери", onBack = onBack) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                FilterChip(
                    selected = tab == 0,
                    onClick = { tab = 0 },
                    label = { Text("Бележки (${notes.size})") },
                )
                FilterChip(
                    selected = tab == 1,
                    onClick = { tab = 1 },
                    label = { Text("Маркери (${highlights.size})") },
                )
            }

            if (tab == 0) {
                if (notes.isEmpty()) {
                    Text(
                        "Няма бележки. Отвори беседа и натисни иконата за бележка.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(16.dp),
                    )
                }
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(notes, key = { it.id }) { note ->
                        ListItem(
                            overlineContent = { Text(note.title.ifBlank { note.kind }) },
                            headlineContent = { Text(note.body) },
                            trailingContent = {
                                IconButton(onClick = { viewModel.deleteNote(note.id) }) {
                                    Icon(Icons.Filled.Delete, contentDescription = "Изтрий")
                                }
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable(enabled = note.kind == UserRepository.Kinds.BESEDA) {
                                    val parts = note.ref.split("|")
                                    if (parts.size == 4) {
                                        onOpenBeseda(
                                            parts[0],
                                            note.title,
                                            parts[3].toIntOrNull() ?: 1,
                                            parts[2].toIntOrNull() ?: 1,
                                            parts[1].toIntOrNull() ?: 1900,
                                        )
                                    }
                                },
                        )
                    }
                }
            } else {
                if (highlights.isEmpty()) {
                    Text(
                        "Няма маркери. Натисни и задръж абзац в беседа, за да го отбележиш.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(16.dp),
                    )
                }
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(highlights, key = { it.id }) { mark ->
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp, vertical = 8.dp),
                        ) {
                            Text(
                                mark.title,
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Text(
                                "„" + mark.text.replace("\n", " ") + "“",
                                style = MaterialTheme.typography.bodyMedium,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 4.dp),
                            )
                            if (mark.note.isNotBlank()) {
                                Text(
                                    mark.note,
                                    style = MaterialTheme.typography.bodySmall,
                                    fontStyle = FontStyle.Italic,
                                    modifier = Modifier.padding(bottom = 4.dp),
                                )
                            }
                            Row(horizontalArrangement = Arrangement.End, modifier = Modifier.fillMaxWidth()) {
                                Text(
                                    "Маркер: " + (bg.uzunov.probujdane.ui.common.Markers.colors.firstOrNull { it.second == mark.color }?.first ?: mark.color),
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.weight(1f),
                                )
                                IconButton(onClick = { viewModel.deleteHighlight(mark.id) }) {
                                    Icon(Icons.Filled.Delete, contentDescription = "Изтрий")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
