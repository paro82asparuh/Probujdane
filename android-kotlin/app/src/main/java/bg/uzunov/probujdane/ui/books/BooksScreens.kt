package bg.uzunov.probujdane.ui.books

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.ViewModes
import bg.uzunov.probujdane.data.model.ZavetColor
import bg.uzunov.probujdane.ui.common.BookBlock
import bg.uzunov.probujdane.ui.common.BookPager
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import bg.uzunov.probujdane.ui.common.readerTapToggle
import bg.uzunov.probujdane.ui.common.rememberReaderChrome

@Composable
fun BooksMenuScreen(
    onBack: () -> Unit,
    onNauka: () -> Unit,
    onZavet: () -> Unit,
    onCollection: (String, String) -> Unit,
    viewModel: BooksMenuViewModel = hiltViewModel(),
) {
    val collections by viewModel.collections.collectAsStateWithLifecycle()

    ScreenScaffold(title = "Книги и библиотека", onBack = onBack) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            item {
                Text(
                    "Книги на Учителя",
                    style = MaterialTheme.typography.labelLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
                )
            }
            item {
                ListItem(
                    headlineContent = { Text("Науката и възпитанието") },
                    supportingContent = { Text("Книга на Учителя") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onNauka() },
                )
            }
            item {
                ListItem(
                    headlineContent = { Text("Завета на цветните лъчи") },
                    supportingContent = { Text("на светлината") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onZavet() },
                )
            }
            val list = collections
            if (list != null && list.isNotEmpty()) {
                item {
                    Text(
                        "Библиотека",
                        style = MaterialTheme.typography.labelLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
                    )
                }
                items(list, key = { it.id }) { collection ->
                    ListItem(
                        headlineContent = { Text(collection.title) },
                        supportingContent = { Text("${collection.itemsCount} части") },
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onCollection(collection.id, collection.title) },
                    )
                }
            }
        }
    }
}

@Composable
fun NaukaScreen(
    onBack: () -> Unit,
    onOpen: (Int) -> Unit,
    viewModel: NaukaViewModel = hiltViewModel(),
) {
    val chapters by viewModel.chapters.collectAsStateWithLifecycle()

    ScreenScaffold(title = "Науката и възпитанието", onBack = onBack) { padding ->
        val list = chapters
        if (list == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        if (list.isEmpty()) {
            Text("Няма данни (липсва nauka_vyzpitanie_sqlite.db).", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            items(list, key = { it.id }) { chapter ->
                val indent = ((chapter.level - 1).coerceAtLeast(0) * 16).dp
                ListItem(
                    headlineContent = {
                        Text(
                            chapter.title.ifBlank { "Без заглавие" },
                            fontWeight = if (chapter.level == 1) FontWeight.SemiBold else FontWeight.Normal,
                            fontSize = if (chapter.level == 1) 17.sp else 15.sp,
                        )
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = indent)
                        .clickable { onOpen(chapter.id) },
                )
            }
        }
    }
}

@Composable
fun NaukaChapterScreen(
    onBack: () -> Unit,
    viewModel: NaukaChapterViewModel = hiltViewModel(),
) {
    val chapter by viewModel.chapter.collectAsStateWithLifecycle()
    val textSize by viewModel.textSize.collectAsStateWithLifecycle()
    val viewMode by viewModel.viewMode.collectAsStateWithLifecycle()
    val twoPage by viewModel.twoPage.collectAsStateWithLifecycle()
    val bookMode = viewMode == ViewModes.BOOK

    val scrollState = rememberScrollState()
    val chrome = rememberReaderChrome(scrollState)
    ScreenScaffold(
        title = chapter?.title?.ifBlank { "Глава" } ?: "Глава",
        onBack = onBack,
        chromeVisible = if (bookMode) true else chrome.visible,
        // Режим „Книга“ е цял екран: без горна/долна лента и без системни ленти.
        fullScreen = bookMode,
    ) { padding ->
        val ch = chapter
        if (ch == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        if (bookMode) {
            val onSurface = MaterialTheme.colorScheme.onSurface
            val onSurfaceVariant = MaterialTheme.colorScheme.onSurfaceVariant
            val titleStyle = MaterialTheme.typography.headlineSmall.copy(color = onSurface)
            val blocks = remember(ch, textSize, onSurface, onSurfaceVariant) {
                buildList {
                    if (ch.title.isNotBlank()) {
                        add(BookBlock(text = ch.title, style = titleStyle, spacingAfterDp = 20))
                    }
                    val bodyStyle = TextStyle(
                        fontSize = textSize.sp,
                        lineHeight = (textSize * 1.5f).sp,
                        color = onSurface,
                    )
                    ch.content.split(Regex("\\n+" ))
                        .map { it.trim() }
                        .filter { it.isNotEmpty() }
                        .forEach { paragraph ->
                            add(BookBlock(text = paragraph, style = bodyStyle, spacingAfterDp = 12))
                        }
                }
            }
            BookPager(
                blocks = blocks,
                twoPage = twoPage,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
            )
            return@ScreenScaffold
        }
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(scrollState)
                .readerTapToggle(chrome)
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (ch.title.isNotBlank()) {
                Text(ch.title, style = MaterialTheme.typography.headlineSmall)
            }
            SelectionContainer {
                Text(
                    text = ch.content.trim(),
                    fontSize = textSize.sp,
                    lineHeight = (textSize * 1.5f).sp,
                )
            }
        }
    }
}

@Composable
fun ZavetScreen(
    onBack: () -> Unit,
    onOpen: (Int) -> Unit,
    viewModel: ZavetViewModel = hiltViewModel(),
) {
    val chapters by viewModel.chapters.collectAsStateWithLifecycle()

    ScreenScaffold(title = "Завета на цветните лъчи", onBack = onBack) { padding ->
        val list = chapters
        if (list == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        if (list.isEmpty()) {
            Text("Няма данни (липсва zavet_sqlite.db).", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            items(list, key = { it.id }) { chapter ->
                val label = chapter.center.replace("\n", " ").trim().ifBlank { "Глава ${chapter.chapter}" }
                Text(
                    text = label,
                    color = Color(android.graphics.Color.parseColor(ZavetColor.foreground(chapter.colorName))),
                    fontWeight = if (chapter.centerBold) FontWeight.Bold else FontWeight.Normal,
                    textAlign = TextAlign.Center,
                    fontSize = 16.sp,
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 4.dp)
                        .background(Color(android.graphics.Color.parseColor(ZavetColor.background(chapter.colorName))))
                        .clickable { onOpen(chapter.id) }
                        .padding(vertical = 14.dp, horizontal = 8.dp),
                )
            }
        }
    }
}

@Composable
fun ZavetChapterScreen(
    onBack: () -> Unit,
    viewModel: ZavetChapterViewModel = hiltViewModel(),
) {
    val lines by viewModel.lines.collectAsStateWithLifecycle()
    val textSize by viewModel.textSize.collectAsStateWithLifecycle()
    val viewMode by viewModel.viewMode.collectAsStateWithLifecycle()
    val twoPage by viewModel.twoPage.collectAsStateWithLifecycle()
    val bookMode = viewMode == ViewModes.BOOK

    val scrollState = rememberScrollState()
    val chrome = rememberReaderChrome(scrollState)
    ScreenScaffold(
        title = "Завета на цветните лъчи",
        onBack = onBack,
        chromeVisible = if (bookMode) true else chrome.visible,
        // Режим „Книга“ е цял екран: без горна/долна лента и без системни ленти.
        fullScreen = bookMode,
    ) { padding ->
        val list = lines
        if (list == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        if (bookMode) {
            val blocks = remember(list, textSize) {
                buildList {
                    list.forEach { line ->
                        val fg = Color(android.graphics.Color.parseColor(ZavetColor.foreground(line.colorName)))
                        val bg = Color(android.graphics.Color.parseColor(ZavetColor.background(line.colorName)))
                        val weight = if (line.centerBold) FontWeight.Bold else FontWeight.Normal
                        val hasSides = line.left.isNotBlank() || line.right.isNotBlank()
                        if (hasSides) {
                            if (line.center.isNotBlank()) {
                                add(
                                    BookBlock(
                                        text = line.center,
                                        style = TextStyle(
                                            fontSize = textSize.sp,
                                            lineHeight = (textSize * 1.45f).sp,
                                            color = fg,
                                            fontWeight = weight,
                                        ),
                                        background = bg,
                                        spacingAfterDp = 2,
                                    )
                                )
                            }
                            val sides = listOf(line.left, line.right)
                                .map { it.trim() }
                                .filter { it.isNotEmpty() }
                                .joinToString("  ·  ")
                            if (sides.isNotBlank()) {
                                add(
                                    BookBlock(
                                        text = sides,
                                        style = TextStyle(
                                            fontSize = (textSize - 3).sp,
                                            lineHeight = ((textSize - 3) * 1.4f).sp,
                                            color = fg,
                                            fontStyle = FontStyle.Italic,
                                        ),
                                        background = bg,
                                        spacingAfterDp = 10,
                                    )
                                )
                            }
                        } else {
                            add(
                                BookBlock(
                                    text = line.center,
                                    style = TextStyle(
                                        fontSize = textSize.sp,
                                        lineHeight = (textSize * 1.45f).sp,
                                        color = fg,
                                        fontWeight = weight,
                                    ),
                                    background = bg,
                                    spacingAfterDp = 10,
                                )
                            )
                        }
                    }
                }
            }
            BookPager(
                blocks = blocks,
                twoPage = twoPage,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
            )
            return@ScreenScaffold
        }
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(scrollState)
                .readerTapToggle(chrome)
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            list.forEach { line ->
                val hasLeft = line.left.isNotBlank()
                val hasRight = line.right.isNotBlank()
                val fg = Color(android.graphics.Color.parseColor(ZavetColor.foreground(line.colorName)))
                val bg = Color(android.graphics.Color.parseColor(ZavetColor.background(line.colorName)))
                val centerWeight = if (line.centerBold) FontWeight.Bold else FontWeight.Normal
                if (hasLeft || hasRight) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(bg)
                            .padding(vertical = 6.dp, horizontal = 4.dp),
                    ) {
                        Text(
                            text = line.left,
                            color = fg,
                            fontSize = (textSize - 3).sp,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = line.center,
                            color = fg,
                            fontWeight = centerWeight,
                            fontSize = textSize.sp,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.weight(2f),
                        )
                        Text(
                            text = line.right,
                            color = fg,
                            fontSize = (textSize - 3).sp,
                            textAlign = TextAlign.End,
                            modifier = Modifier.weight(1f),
                        )
                    }
                } else {
                    Text(
                        text = line.center,
                        color = fg,
                        fontWeight = centerWeight,
                        fontSize = textSize.sp,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(bg)
                            .padding(vertical = 6.dp, horizontal = 4.dp),
                    )
                }
            }
        }
    }
}

@Composable
fun SimpleTextListScreen(
    onBack: () -> Unit,
    onOpen: (String, Int) -> Unit,
    viewModel: SimpleTextListViewModel = hiltViewModel(),
) {
    val items by viewModel.items.collectAsStateWithLifecycle()

    ScreenScaffold(title = viewModel.title, onBack = onBack) { padding ->
        val list = items
        if (list == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            items(list, key = { it.id }) { item ->
                ListItem(
                    headlineContent = { Text(item.title.ifBlank { "№${item.id}" }) },
                    supportingContent = {
                        Text(
                            item.text.replace(Regex("\\s+"), " ").trim(),
                            maxLines = 2,
                        )
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpen(viewModel.source, item.id) },
                )
            }
        }
    }
}

@Composable
fun SimpleTextScreen(
    onBack: () -> Unit,
    viewModel: SimpleTextViewModel = hiltViewModel(),
) {
    val item by viewModel.item.collectAsStateWithLifecycle()
    val favorite by viewModel.favorite.collectAsStateWithLifecycle()
    val textSize by viewModel.textSize.collectAsStateWithLifecycle()
    val viewMode by viewModel.viewMode.collectAsStateWithLifecycle()
    val twoPage by viewModel.twoPage.collectAsStateWithLifecycle()
    val bookMode = viewMode == ViewModes.BOOK

    val scrollState = rememberScrollState()
    val chrome = rememberReaderChrome(scrollState)
    ScreenScaffold(
        title = item?.title?.ifBlank { if (viewModel.source == "molitvi") "Молитва" else "Формула" } ?: "",
        onBack = onBack,
        chromeVisible = if (bookMode) true else chrome.visible,
        // Режим „Книга“ е цял екран: без горна/долна лента и без системни ленти.
        fullScreen = bookMode,
        actions = {
            IconButton(onClick = { viewModel.toggleFavorite() }) {
                Icon(
                    imageVector = if (favorite) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                    contentDescription = if (favorite) "Премахни от любими" else "В любими",
                )
            }
        },
    ) { padding ->
        val it0 = item
        if (it0 == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        if (bookMode) {
            val onSurface = MaterialTheme.colorScheme.onSurface
            val titleStyle = MaterialTheme.typography.headlineSmall.copy(color = onSurface)
            val blocks = remember(it0, textSize, onSurface) {
                buildList {
                    if (it0.title.isNotBlank()) {
                        add(BookBlock(text = it0.title, style = titleStyle, spacingAfterDp = 20))
                    }
                    val bodyStyle = TextStyle(
                        fontSize = textSize.sp,
                        lineHeight = (textSize * 1.5f).sp,
                        color = onSurface,
                    )
                    it0.text.split(Regex("\\n+"))
                        .map { it.trim() }
                        .filter { it.isNotEmpty() }
                        .forEach { paragraph ->
                            add(BookBlock(text = paragraph, style = bodyStyle, spacingAfterDp = 12))
                        }
                }
            }
            BookPager(
                blocks = blocks,
                twoPage = twoPage,
                modifier = Modifier
                    .fillMaxSize()
                    .padding(padding),
            )
            return@ScreenScaffold
        }
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(scrollState)
                .readerTapToggle(chrome)
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (it0.title.isNotBlank()) {
                Text(it0.title, style = MaterialTheme.typography.headlineSmall)
            }
            SelectionContainer {
                Text(
                    text = it0.text.trim(),
                    fontSize = textSize.sp,
                    lineHeight = (textSize * 1.5f).sp,
                )
            }
        }
    }
}
