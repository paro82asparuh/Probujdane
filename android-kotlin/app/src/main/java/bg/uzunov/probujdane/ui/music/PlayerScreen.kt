package bg.uzunov.probujdane.ui.music

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Fullscreen
import androidx.compose.material.icons.filled.Print
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import bg.uzunov.probujdane.ui.pdf.PdfPageView
import bg.uzunov.probujdane.ui.pdf.printPdf

@Composable
fun PlayerScreen(
    onBack: () -> Unit,
    onOpenPdf: (String, String) -> Unit = { _, _ -> },
    viewModel: PlayerViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val playback by viewModel.playerState.collectAsStateWithLifecycle()
    val song = state.song
    var menuOpen by remember { mutableStateOf(false) }
    var noteDialog by remember { mutableStateOf(false) }
    var noteText by remember { mutableStateOf("") }
    val context = LocalContext.current

    ScreenScaffold(
        title = "Сега играе",
        onBack = onBack,
        actions = {
            val notesFile = state.notesPath
            if (state.showNotes && notesFile != null) {
                IconButton(onClick = { onOpenPdf(notesFile, song?.title ?: "Ноти") }) {
                    Icon(Icons.Filled.Fullscreen, contentDescription = "Ноти на цял екран")
                }
                IconButton(onClick = { printPdf(context, notesFile, song?.title ?: "Ноти") }) {
                    Icon(Icons.Filled.Print, contentDescription = "Печат на нотите")
                }
            }
            IconButton(onClick = { noteDialog = true }) {
                Icon(Icons.Filled.Edit, contentDescription = "Бележка")
            }
            IconButton(onClick = { viewModel.toggleFavorite() }) {
                Icon(
                    imageVector = if (state.favorite) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                    contentDescription = if (state.favorite) "Премахни от любими" else "В любими",
                )
            }
            IconButton(onClick = { menuOpen = true }) {
                Icon(Icons.Filled.MoreVert, contentDescription = "Още")
            }
            DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                state.playlists.forEach { playlist ->
                    DropdownMenuItem(
                        text = { Text("Добави в „${playlist.name}“") },
                        onClick = {
                            viewModel.addToPlaylist(playlist.id, playback.playType)
                            menuOpen = false
                        },
                    )
                }
            }
        },
    ) { padding ->
        if (state.loading) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        if (song == null) {
            Text(
                "Няма пусната песен. Избери песен от списъка.",
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(padding).padding(24.dp),
            )
            return@ScreenScaffold
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                song.title,
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 6.dp),
            )
            Text(
                (if (song.isPanevritmia) "Паневритмия" else "Песен") + " · " +
                    if (playback.playType == PlayType.Instrumental) "инструментал" else "вокал",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            // Прогрес
            val duration = playback.durationMs.coerceAtLeast(1)
            Slider(
                value = playback.positionMs.coerceIn(0, duration).toFloat(),
                onValueChange = { viewModel.seekTo(it.toLong()) },
                valueRange = 0f..duration.toFloat(),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 24.dp),
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 28.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(formatMs(playback.positionMs), style = MaterialTheme.typography.labelSmall)
                Text(formatMs(playback.durationMs), style = MaterialTheme.typography.labelSmall)
            }

            // Контроли
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(18.dp),
                modifier = Modifier.padding(vertical = 8.dp),
            ) {
                IconButton(onClick = { viewModel.previous() }) {
                    Icon(Icons.Filled.SkipPrevious, contentDescription = "Предишна")
                }
                IconButton(onClick = { viewModel.togglePlay() }) {
                    Icon(
                        imageVector = if (playback.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                        contentDescription = if (playback.isPlaying) "Пауза" else "Пусни",
                    )
                }
                IconButton(onClick = { viewModel.next() }) {
                    Icon(Icons.Filled.SkipNext, contentDescription = "Следваща")
                }
            }

            // Вокал / Инструментал
            if (song.hasVocal && song.hasInstrumental) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.padding(bottom = 8.dp),
                ) {
                    listOf(
                        PlayType.Vocal to "Вокал",
                        PlayType.Instrumental to "Инструментал",
                    ).forEach { (type, label) ->
                        val selected = playback.playType == type
                        androidx.compose.material3.FilterChip(
                            selected = selected,
                            onClick = { if (!selected) viewModel.switchType(type) },
                            label = { Text(label) },
                        )
                    }
                }
            }

            val error = playback.error
            if (error != null) {
                Text(
                    error,
                    color = MaterialTheme.colorScheme.error,
                    style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.padding(horizontal = 24.dp, vertical = 4.dp),
                )
            }

            val notesPath = state.notesPath
            if (notesPath != null) {
                SingleChoiceSegmentedButtonRow(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 24.dp, vertical = 6.dp),
                ) {
                    SegmentedButton(
                        selected = !state.showNotes,
                        onClick = { viewModel.setShowNotes(false) },
                        shape = SegmentedButtonDefaults.itemShape(index = 0, count = 2),
                    ) { Text("Текст") }
                    SegmentedButton(
                        selected = state.showNotes,
                        onClick = { viewModel.setShowNotes(true) },
                        shape = SegmentedButtonDefaults.itemShape(index = 1, count = 2),
                    ) { Text("Ноти") }
                }
            }

            if (state.showNotes && notesPath != null) {
                PdfPageView(
                    path = notesPath,
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(horizontal = 6.dp, vertical = 4.dp),
                )
            } else {
                SelectionContainer {
                    Text(
                        text = song.text.trim(),
                        fontSize = state.textSize.sp,
                        lineHeight = (state.textSize * 1.35f).sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .fillMaxSize()
                            .verticalScroll(rememberScrollState())
                            .padding(horizontal = 22.dp, vertical = 12.dp),
                    )
                }
            }
        }
    }

    if (noteDialog) {
        AlertDialog(
            onDismissRequest = { noteDialog = false },
            title = { Text("Бележка към песента") },
            text = {
                OutlinedTextField(
                    value = noteText,
                    onValueChange = { noteText = it },
                    label = { Text("Бележка") },
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.addNote(noteText)
                    noteText = ""
                    noteDialog = false
                }) { Text("Запази") }
            },
            dismissButton = {
                TextButton(onClick = { noteDialog = false }) { Text("Отказ") }
            },
        )
    }
}

private fun formatMs(ms: Long): String {
    val total = (ms / 1000).coerceAtLeast(0)
    val minutes = total / 60
    val seconds = total % 60
    return "%d:%02d".format(minutes, seconds)
}
