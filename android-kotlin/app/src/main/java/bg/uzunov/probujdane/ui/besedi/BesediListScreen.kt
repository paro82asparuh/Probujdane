package bg.uzunov.probujdane.ui.besedi

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.foundation.clickable
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.paging.compose.collectAsLazyPagingItems
import bg.uzunov.probujdane.data.model.BesedaSummary
import bg.uzunov.probujdane.ui.common.ScreenScaffold

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BesediListScreen(
    onBack: () -> Unit,
    onOpen: (BesedaSummary) -> Unit,
    viewModel: BesediListViewModel = hiltViewModel(),
) {
    val items = viewModel.items.collectAsLazyPagingItems()
    val total = viewModel.total

    ScreenScaffold(title = viewModel.title, onBack = onBack) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            Text(
                text = if (total > 0) "Показани ${items.itemCount} от $total" else "Няма данни",
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            LazyColumn(modifier = Modifier.fillMaxSize()) {
                items(count = items.itemCount) { index ->
                    val summary = items[index]
                    if (summary != null) {
                        ListItem(
                            headlineContent = { Text(summary.name) },
                            supportingContent = { Text(summary.dateText) },
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { onOpen(summary) },
                        )
                    }
                }
            }
        }
    }
}
