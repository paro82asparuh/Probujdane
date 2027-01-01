package bg.uzunov.probujdane.ui.search

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.SearchResultItem
import bg.uzunov.probujdane.data.SearchSource
import bg.uzunov.probujdane.data.model.SearchMode
import bg.uzunov.probujdane.ui.common.ScreenScaffold

@Composable
private fun SearchHitRow(hit: SearchResultItem, onOpen: (SearchResultItem) -> Unit) {
    ListItem(
        headlineContent = { Text(hit.title) },
        overlineContent = { Text(hit.subtitle) },
        supportingContent = { Text(hit.snippet, maxLines = 4) },
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onOpen(hit) },
    )
}

private data class SearchSection(val title: String, val items: List<SearchResultItem>)

/** Групира резултатите от „Навсякъде“ по вид, в реда: беседи, молитви, формули, музика, книги и архиви. */
private fun allSections(hits: List<SearchResultItem>): List<SearchSection> {
    val order = listOf(
        "Беседи" to setOf(SearchSource.Besedi),
        "Молитви" to setOf(SearchSource.Molitvi),
        "Формули" to setOf(SearchSource.Formuli),
        "Музика" to setOf(SearchSource.Music),
        "Книги и архиви" to setOf(SearchSource.Nauka, SearchSource.Zavet, SearchSource.Extra),
    )
    val sections = ArrayList<SearchSection>()
    for ((title, sources) in order) {
        val items = hits.filter { it.source in sources }
        if (items.isNotEmpty()) sections.add(SearchSection(title, items))
    }
    return sections
}

@Composable
fun SearchScreen(
    onBack: (() -> Unit)? = null,
    onOpen: (SearchResultItem) -> Unit,
    viewModel: SearchViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()

    ScreenScaffold(title = "Търсене", onBack = onBack) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedTextField(
                    value = state.query,
                    onValueChange = viewModel::onQueryChange,
                    modifier = Modifier.weight(1f),
                    singleLine = true,
                    placeholder = { Text("Търсене (напр. Любовта)") },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { viewModel.search() }),
                )
                IconButton(
                    onClick = { viewModel.search() },
                    enabled = state.query.isNotBlank() && !state.searching,
                ) {
                    Icon(Icons.Filled.Search, contentDescription = "Търси")
                }
            }

            // Източник
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                SearchSource.entries.forEach { source ->
                    FilterChip(
                        selected = state.source == source,
                        onClick = { viewModel.onSourceChange(source) },
                        label = { Text(source.title) },
                    )
                }
            }

            // Режим
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                SearchMode.entries.forEach { mode ->
                    FilterChip(
                        selected = state.mode == mode,
                        onClick = { viewModel.onModeChange(mode) },
                        label = { Text(mode.title) },
                    )
                }
            }

            val error = state.error
            if (error != null) {
                Text(
                    "Грешка: $error",
                    color = MaterialTheme.colorScheme.error,
                    modifier = Modifier.padding(16.dp),
                )
            }

            val grouped = state.source == SearchSource.All
            if (state.executed && state.hits.isEmpty() && !state.searching) {
                Text(
                    "Няма попадения.",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(16.dp),
                )
            } else if (state.hits.isNotEmpty()) {
                Text(
                    if (grouped) "Намерени общо: ${state.hits.size} (до ${bg.uzunov.probujdane.data.SearchRepository.ALL_GROUP_LIMIT} на раздел)"
                    else "Намерени: ${state.hits.size} (първите 50)",
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
                )
            }

            if (grouped) {
                val sections = allSections(state.hits)
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    sections.forEach { section ->
                        item {
                            Text(
                                "${section.title} (${section.items.size})",
                                style = MaterialTheme.typography.titleSmall,
                                color = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                            )
                        }
                        items(section.items) { hit ->
                            SearchHitRow(hit, onOpen)
                        }
                    }
                }
            } else {
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(state.hits) { hit -> SearchHitRow(hit, onOpen) }
                }
            }
        }
    }
}
