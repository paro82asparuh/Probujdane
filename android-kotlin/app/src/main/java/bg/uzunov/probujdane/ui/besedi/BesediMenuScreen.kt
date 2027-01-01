package bg.uzunov.probujdane.ui.besedi

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.clickable
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import bg.uzunov.probujdane.data.model.BesediType
import bg.uzunov.probujdane.ui.common.ScreenScaffold

@Composable
fun BesediMenuScreen(
    onBack: () -> Unit,
    onOpen: (BesediType) -> Unit,
    onCycle: (List<Int>, String) -> Unit = { _, _ -> },
) {
    ScreenScaffold(title = "Беседи", onBack = onBack) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxWidth()
                .padding(padding),
            contentPadding = PaddingValues(vertical = 8.dp),
        ) {
            item { SectionHeader("Основни") }
            items(BesediType.main) { type ->
                ListItem(
                    headlineContent = { Text(type.title) },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpen(type) },
                    tonalElevation = 1.dp,
                    shadowElevation = 1.dp,
                )
            }
            item { SectionHeader("Поредици") }
            item {
                ListItem(
                    headlineContent = { Text("Великата майка") },
                    supportingContent = { Text("7 беседи · 1917 · пред сестрите") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onCycle(listOf(151, 153, 156, 159, 161, 167, 172), "Великата майка") },
                )
            }
            item { SectionHeader("Други беседи") }
            items(BesediType.other) { type ->
                ListItem(
                    headlineContent = { Text(type.title) },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpen(type) },
                    tonalElevation = 1.dp,
                    shadowElevation = 1.dp,
                )
            }
        }
    }
}

@Composable
private fun SectionHeader(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.labelLarge,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
    )
}
