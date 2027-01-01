package bg.uzunov.probujdane.ui.import

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.ui.common.ScreenScaffold

@Composable
fun ImportScreen(
    onBack: () -> Unit,
    onImported: () -> Unit,
    viewModel: ImportViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        if (uri != null) {
            viewModel.importFromTree(uri)
        }
    }

    ScreenScaffold(title = "Импорт на данни", onBack = onBack) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                "Базите се четат от папката на приложението. Можеш да ги копираш там по USB " +
                    "или да избереш папка с .db файловете (например Download) и приложението ще ги копира.",
                style = MaterialTheme.typography.bodyMedium,
            )

            Text("Папка на данните:", style = MaterialTheme.typography.labelLarge)
            Text(
                state.dir,
                style = MaterialTheme.typography.bodySmall,
                fontFamily = FontFamily.Monospace,
            )

            Button(
                onClick = { picker.launch(null) },
                enabled = !state.busy,
            ) {
                Text("Избери папка с .db файловете")
            }

            if (state.busy) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(modifier = Modifier.padding(8.dp))
                    Text("Копира…")
                }
            }

            state.message?.let { message ->
                Text(message, style = MaterialTheme.typography.bodyMedium)
            }

            state.files.forEach { (name, present) ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(name, style = MaterialTheme.typography.bodyMedium, fontFamily = FontFamily.Monospace)
                    Text(
                        if (present) "✅" else "—",
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }

            Button(onClick = onImported) { Text("Готово") }
        }
    }
}
