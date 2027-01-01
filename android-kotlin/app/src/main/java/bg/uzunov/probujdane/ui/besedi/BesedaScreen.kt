package bg.uzunov.probujdane.ui.besedi

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.OpenInBrowser
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.Pictures
import bg.uzunov.probujdane.data.ViewModes
import bg.uzunov.probujdane.data.db.HighlightEntity
import bg.uzunov.probujdane.ui.common.BookBlock
import bg.uzunov.probujdane.ui.common.BookPager
import bg.uzunov.probujdane.ui.common.Markers
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import coil.compose.AsyncImage
import bg.uzunov.probujdane.ui.common.nightInvertFilter
import bg.uzunov.probujdane.ui.common.rememberReaderChrome
import kotlinx.coroutines.launch

@Composable
fun BesedaScreen(
    onBack: () -> Unit,
    viewModel: BesedaViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val viewMode by viewModel.viewMode.collectAsStateWithLifecycle()
    val twoPage by viewModel.twoPage.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val summary = viewModel.summary
    val fontSize = (state.textSize + 2).sp
    val bookMode = viewMode == ViewModes.BOOK

    // Оригиналът на беседата в браузър (Link от базата, напр. http://beinsa.bg/beseda.php?id=82).
    val openSource: () -> Unit = {
        val url = summary.link
        if (url.isNotBlank()) {
            runCatching {
                context.startActivity(
                    Intent(
                        Intent.ACTION_VIEW,
                        Uri.parse(if (url.startsWith("http")) url else "https://beinsa.bg/beseda.php?id=$url"),
                    )
                )
            }
        }
    }

    var editorBlock by remember { mutableStateOf<Pair<Int, String>?>(null) }
    var editorColor by remember { mutableStateOf(Markers.colors.first().second) }
    var editorNote by remember { mutableStateOf("") }
    var noteDialog by remember { mutableStateOf(false) }
    var noteText by remember { mutableStateOf("") }

    // Контроли при четене: скрол надолу ги скрива, нагоре ги показва, докосване ги превключва.
    val listState = rememberLazyListState()
    val chrome = rememberReaderChrome(listState)

    ScreenScaffold(
        title = summary.name,
        onBack = onBack,
        chromeVisible = if (bookMode) true else chrome.visible,
        // Режим „Книга“ е цял екран: без горна/долна лента и без системни ленти.
        fullScreen = bookMode,
        actions = {
            IconButton(onClick = openSource) {
                Icon(Icons.Filled.OpenInBrowser, contentDescription = "Отвори линка в браузър")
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
        },
    ) { padding ->
        if (state.loading) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
                verticalArrangement = Arrangement.Center,
            ) {
                CircularProgressIndicator(modifier = Modifier.padding(24.dp))
            }
            return@ScreenScaffold
        }

        val blocks = remember(state.detail, state.showStar) {
            if (state.showStar && state.starText != null) emptyList()
            else state.detail?.blocks?.filter { it.hasText || it.imageName.isNotBlank() } ?: emptyList()
        }
        val starMode = state.showStar && state.starText != null

        // Локално търсене в беседата (като в iOS): списък с попадения и прескачане.
        var localQuery by remember { mutableStateOf("") }
        var matchIndex by remember { mutableStateOf(0) }
        val targets = remember(blocks, starMode, state.starText) {
            if (starMode) listOf(1 to state.starText.orEmpty())
            else blocks.mapIndexed { i, b -> (1 + i) to b.text }
        }
        val matches = remember(localQuery, targets) {
            val q = localQuery.trim()
            if (q.length < 2) emptyList() else targets.filter { it.second.contains(q, ignoreCase = true) }
        }
        val scope = rememberCoroutineScope()

        if (bookMode) {
            // Режим „Книга“: страница по страница (по избор две страници на таблет).
            val onSurface = MaterialTheme.colorScheme.onSurface
            val onSurfaceVariant = MaterialTheme.colorScheme.onSurfaceVariant
            val accent = MaterialTheme.colorScheme.primary
            val errorColor = MaterialTheme.colorScheme.error
            val titleStyle = MaterialTheme.typography.headlineSmall.copy(color = onSurface)
            val invertFilter = nightInvertFilter()
            val bookBlocks = remember(
                blocks, starMode, state.starText, state.notes, state.highlights, state.audio,
                state.error, state.textSize, summary, state.detail,
                onSurface, onSurfaceVariant, accent, errorColor, invertFilter,
            ) {
                val out = ArrayList<BookBlock>()
                val base = TextStyle(fontSize = fontSize, lineHeight = fontSize * 1.5f, color = onSurface)
                val small = TextStyle(
                    fontSize = state.textSize.sp,
                    lineHeight = (state.textSize * 1.4f).sp,
                    color = onSurfaceVariant,
                )
                val italicSmall = small.copy(fontStyle = FontStyle.Italic)
                out += BookBlock(text = summary.name, style = titleStyle, spacingAfterDp = 6)
                // Малко повече въздух между заглавието/датата и самата беседа.
                val series = state.detail?.series.orEmpty().trim()
                out += BookBlock(
                    text = summary.dateText,
                    style = small,
                    spacingAfterDp = if (series.isNotBlank()) 4 else 22,
                )
                // Поредица/цикъл под датата (напр. „Неделни беседи“).
                if (series.isNotBlank()) {
                    out += BookBlock(text = series, style = small, spacingAfterDp = 22)
                }
                state.error?.let {
                    out += BookBlock(text = "Грешка: $it", style = base.copy(color = errorColor), spacingAfterDp = 10)
                }
                state.notes.forEach { note ->
                    out += BookBlock(text = note.body, style = italicSmall, spacingAfterDp = 6)
                }
                if (starMode) {
                    out += BookBlock(text = state.starText.orEmpty().trim(), style = base, spacingAfterDp = 10)
                } else {
                    val detailNow = state.detail
                    if (detailNow == null) {
                        out += BookBlock(text = "Беседата не е намерена в базата.", style = base, spacingAfterDp = 10)
                    } else if (detailNow.location.isNotBlank()) {
                        out += BookBlock(text = detailNow.location, style = small, spacingAfterDp = 12)
                    }
                    blocks.forEach { block ->
                        val marks = state.highlights.filter { it.block == block.textNumber }
                        val markColor: Color? = marks.lastOrNull()?.let { Markers.colorOf(it.color) }
                        if (block.text.isNotBlank()) {
                            out += BookBlock(
                                text = block.text.trim(),
                                style = base,
                                background = markColor?.copy(alpha = 0.45f),
                                spacingAfterDp = 12,
                            )
                        }
                        marks.filter { it.note.isNotBlank() }.forEach { mark ->
                            out += BookBlock(text = "„${mark.note}“", style = italicSmall, spacingAfterDp = 6)
                        }
                        if (block.imageName.isNotBlank()) {
                            val file = Pictures.file(context, block.imageName)
                            if (file != null) {
                                out += BookBlock(
                                    image = file,
                                    imageHeight = 220.dp,
                                    imageColorFilter = invertFilter,
                                    contentDescription = "Картинка към беседата",
                                    spacingAfterDp = 12,
                                )
                            }
                        }
                    }
                    // Подпис в края на беседата, както в книгите:
                    // „Изнесена в София, 29 март 1914 г.“ (или без място, ако няма).
                    if (detailNow != null && summary.fullDateText.isNotBlank()) {
                        val place = detailNow.location.trim()
                        val where = if (place.isNotBlank()) "в $place" else "на"
                        out += BookBlock(
                            text = "Изнесена $where ${summary.fullDateText} г.",
                            style = italicSmall.copy(
                                color = onSurfaceVariant,
                                textAlign = TextAlign.Center,
                            ),
                            spacingAfterDp = 10,
                        )
                    }
                    // Линк към оригинала (Link от базата) — отваря се в браузър.
                    if (summary.link.isNotBlank()) {
                        out += BookBlock(
                            text = "Оригинал в beinsa.bg",
                            style = base.copy(color = accent),
                            spacingAfterDp = 10,
                            onClick = openSource,
                        )
                    }
                    if (state.audio.isNotEmpty()) {
                        out += BookBlock(text = "Записи (SoundCloud)", style = small, spacingAfterDp = 4)
                        state.audio.forEach { audio ->
                            val label = audio.label.ifBlank { "Запис" }
                            out += BookBlock(
                                text = "▶ $label",
                                style = base.copy(color = accent),
                                spacingAfterDp = 6,
                                onClick = { viewModel.playAudio(audio) },
                            )
                        }
                    }
                }
                out
            }
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
            ) {
                if (state.starText != null) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        FilterChip(
                            selected = state.showStar,
                            onClick = { viewModel.toggleStar() },
                            label = { Text(if (state.showStar) "Нова редакция" else "Стар правопис") },
                        )
                    }
                }
                BookPager(
                    blocks = bookBlocks,
                    twoPage = twoPage,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth(),
                )
            }
        } else
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            if (chrome.visible && (blocks.isNotEmpty() || starMode)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    OutlinedTextField(
                        value = localQuery,
                        onValueChange = {
                            localQuery = it
                            matchIndex = 0
                        },
                        placeholder = { Text("Търсене в беседата") },
                        singleLine = true,
                        modifier = Modifier.weight(1f),
                    )
                    if (localQuery.trim().length >= 2) {
                        if (matches.isEmpty()) {
                            Text(
                                "Няма попадения",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        } else {
                            Text(
                                "${matchIndex + 1} от ${matches.size}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            IconButton(onClick = {
                                if (matches.isNotEmpty()) {
                                    val i = (matchIndex - 1 + matches.size) % matches.size
                                    matchIndex = i
                                    scope.launch { listState.animateScrollToItem(matches[i].first) }
                                }
                            }) { Icon(Icons.Filled.KeyboardArrowUp, contentDescription = "Предишно") }
                            IconButton(onClick = {
                                if (matches.isNotEmpty()) {
                                    val i = (matchIndex + 1) % matches.size
                                    matchIndex = i
                                    scope.launch { listState.animateScrollToItem(matches[i].first) }
                                }
                            }) { Icon(Icons.Filled.KeyboardArrowDown, contentDescription = "Следващо") }
                        }
                    }
                }
            }

            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                item(key = "header") {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Text(summary.name, style = MaterialTheme.typography.headlineSmall)
                        Text(
                            summary.dateText,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        // Поредица/цикъл (напр. „Неделни беседи“) — под датата.
                        val series = state.detail?.series.orEmpty().trim()
                        if (series.isNotBlank()) {
                            Text(
                                series,
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }

                        if (state.starText != null) {
                            FilterChip(
                                selected = state.showStar,
                                onClick = { viewModel.toggleStar() },
                                label = { Text(if (state.showStar) "Нова редакция" else "Стар правопис") },
                            )
                        }

                        val error = state.error
                        if (error != null) {
                            Text("Грешка: $error", color = MaterialTheme.colorScheme.error)
                        }

                        if (state.notes.isNotEmpty()) {
                            Text("Бележки", style = MaterialTheme.typography.labelLarge)
                            state.notes.forEach { note ->
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        note.body,
                                        style = MaterialTheme.typography.bodyMedium,
                                        fontStyle = FontStyle.Italic,
                                        modifier = Modifier.weight(1f),
                                    )
                                    IconButton(onClick = { viewModel.deleteNote(note.id) }) {
                                        Icon(Icons.Filled.Delete, contentDescription = "Изтрий бележката")
                                    }
                                }
                            }
                        }

                        val detailNow = state.detail
                        if (!starMode && detailNow == null) {
                            Text(
                                "Беседата не е намерена в базата.",
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        if (!starMode && detailNow != null && detailNow.location.isNotBlank()) {
                            Text(
                                detailNow.location,
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }

                if (starMode) {
                    item(key = "star") {
                        Text(
                            text = state.starText.orEmpty().trim(),
                            fontSize = fontSize,
                            lineHeight = fontSize * 1.5f,
                            modifier = Modifier
                                .fillMaxWidth()
                                .combinedClickable(
                                    onClick = { chrome.toggle() },
                                    onLongClick = { editorBlock = 1 to state.starText.orEmpty() },
                                ),
                        )
                    }
                } else {
                    itemsIndexed(blocks, key = { i, b -> "b$i-${b.textNumber}" }) { _, block ->
                        val marks = state.highlights.filter { it.block == block.textNumber }
                        val markColor: Color? = marks.lastOrNull()?.let { Markers.colorOf(it.color) }
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .then(
                                    if (markColor != null) Modifier.background(markColor.copy(alpha = 0.45f))
                                    else Modifier
                                )
                                .combinedClickable(
                                    onClick = { chrome.toggle() },
                                    onLongClick = {
                                        editorBlock = block.textNumber to block.text
                                        editorColor = marks.lastOrNull()?.color ?: Markers.colors.first().second
                                        editorNote = marks.lastOrNull()?.note.orEmpty()
                                    },
                                ),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            if (block.text.isNotBlank()) {
                                Text(
                                    text = block.text.trim(),
                                    fontSize = fontSize,
                                    lineHeight = fontSize * 1.5f,
                                )
                            }
                            if (block.imageName.isNotBlank()) {
                                val file = Pictures.file(context, block.imageName)
                                if (file != null) {
                                    AsyncImage(
                                        model = file,
                                        contentDescription = "Картинка към беседата",
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .heightIn(max = 420.dp),
                                        colorFilter = nightInvertFilter(),
                                    )
                                }
                            }
                            marks.filter { it.note.isNotBlank() }.forEach { mark ->
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        Icons.Filled.Edit,
                                        contentDescription = null,
                                        modifier = Modifier.padding(end = 6.dp),
                                    )
                                    Text(
                                        mark.note,
                                        style = MaterialTheme.typography.bodySmall,
                                        fontStyle = FontStyle.Italic,
                                        modifier = Modifier.weight(1f),
                                    )
                                    IconButton(onClick = { viewModel.deleteHighlight(mark.id) }) {
                                        Icon(Icons.Filled.Delete, contentDescription = "Изтрий маркера")
                                    }
                                }
                            }
                        }
                    }

                    if (state.audio.isNotEmpty()) {
                        item(key = "audio") {
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text("Записи (SoundCloud)", style = MaterialTheme.typography.labelLarge)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    state.audio.forEach { audio ->
                                        val label = audio.label.ifBlank { "Запис" }
                                        TextButton(onClick = { viewModel.playAudio(audio) }) { Text("▶ $label") }
                                    }
                                }
                            }
                        }
                    }

                    if (summary.link.isNotBlank()) {
                        item(key = "source") {
                            TextButton(onClick = openSource) { Text("Оригинал в beinsa.bg") }
                        }
                    }
                }
            }
        }
    }

    // Редактор на маркер
    val editing = editorBlock
    if (editing != null) {
        AlertDialog(
            onDismissRequest = { editorBlock = null },
            title = { Text("Маркер") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        "„" + editing.second.trim().take(140) + "“",
                        style = MaterialTheme.typography.bodySmall,
                        fontStyle = FontStyle.Italic,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Markers.colors.forEach { (name, hex) ->
                            FilterChip(
                                selected = editorColor == hex,
                                onClick = { editorColor = hex },
                                label = { Text(name) },
                            )
                        }
                    }
                    OutlinedTextField(
                        value = editorNote,
                        onValueChange = { editorNote = it },
                        label = { Text("Бележка (по избор)") },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Row {
                        TextButton(onClick = { editorBlock = null }) { Text("Отказ") }
                        TextButton(onClick = {
                            copyToClipboard(context, editing.second)
                            editorBlock = null
                        }) { Text("Копирай") }
                        TextButton(onClick = {
                            viewModel.addHighlight(editing.first, editing.second, editorColor, editorNote)
                            editorBlock = null
                        }) { Text("Запази") }
                    }
                }
            },
            confirmButton = { },
        )
    }

    // Нова бележка
    if (noteDialog) {
        AlertDialog(
            onDismissRequest = { noteDialog = false },
            title = { Text("Нова бележка") },
            text = {
                OutlinedTextField(
                    value = noteText,
                    onValueChange = { noteText = it },
                    label = { Text("Бележка към беседата") },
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

private fun copyToClipboard(context: Context, text: String) {
    val manager = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
    manager.setPrimaryClip(ClipData.newPlainText("Пробуждане", text))
}
