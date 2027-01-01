package bg.uzunov.probujdane.ui.favorites

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.foundation.clickable
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.db.FavoriteEntity
import bg.uzunov.probujdane.ui.common.ScreenScaffold

@Composable
fun FavoritesScreen(
    onBack: () -> Unit,
    onOpen: (FavoriteEntity) -> Unit,
    viewModel: FavoritesViewModel = hiltViewModel(),
) {
    val favorites by viewModel.favorites.collectAsStateWithLifecycle()

    ScreenScaffold(title = "Любими", onBack = onBack) { padding ->
        if (favorites.isEmpty()) {
            Text(
                "Още няма любими. Отвори беседа и натисни сърцето.",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(padding).padding(16.dp),
            )
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                verticalArrangement = Arrangement.spacedBy(0.dp),
            ) {
                items(favorites, key = { it.kind + "|" + it.ref }) { fav ->
                    ListItem(
                        headlineContent = { Text(fav.title.ifBlank { fav.ref }) },
                        supportingContent = {
                            Text(fav.subtitle.ifBlank { when (fav.kind) {
                                "beseda" -> "Беседа"
                                "song" -> "Песен"
                                "simple" -> "Молитва / формула"
                                "extra" -> "Библиотека"
                                else -> fav.kind
                            } })
                        },
                        trailingContent = {
                            IconButton(onClick = { viewModel.remove(fav) }) {
                                Icon(Icons.Filled.Delete, contentDescription = "Премахни")
                            }
                        },
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onOpen(fav) },
                    )
                }
            }
        }
    }
}
