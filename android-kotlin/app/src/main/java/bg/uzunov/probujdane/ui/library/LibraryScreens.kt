package bg.uzunov.probujdane.ui.library

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import bg.uzunov.probujdane.data.ExtraRepository
import bg.uzunov.probujdane.data.SettingsRepository
import bg.uzunov.probujdane.data.ViewModes
import bg.uzunov.probujdane.data.model.BibleBook
import bg.uzunov.probujdane.data.model.ExtraCollection
import bg.uzunov.probujdane.data.model.ExtraItem
import bg.uzunov.probujdane.data.model.ExtraMedia
import bg.uzunov.probujdane.data.model.ExtraText
import bg.uzunov.probujdane.ui.BibleTocRoute
import bg.uzunov.probujdane.ui.ExtraListRoute
import bg.uzunov.probujdane.ui.ExtraReaderRoute
import bg.uzunov.probujdane.ui.common.BookBlock
import bg.uzunov.probujdane.ui.common.BookPager
import bg.uzunov.probujdane.ui.common.OpenFile
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import bg.uzunov.probujdane.ui.common.readerTapToggle
import bg.uzunov.probujdane.ui.common.rememberReaderChrome
import coil.compose.AsyncImage
import bg.uzunov.probujdane.ui.common.nightInvertFilter
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import javax.inject.Inject

// MARK: - ViewModels

@HiltViewModel
class LibraryViewModel @Inject constructor(private val repository: ExtraRepository) : ViewModel() {
    private val _collections = MutableStateFlow<List<ExtraCollection>?>(null)
    val collections: StateFlow<List<ExtraCollection>?> = _collections.asStateFlow()

    init {
        viewModelScope.launch {
            _collections.value = withContext(Dispatchers.IO) {
                runCatching { repository.collections() }.getOrDefault(emptyList())
            }
        }
    }
}

@HiltViewModel
class ExtraListViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: ExtraRepository,
) : ViewModel() {
    private val route = savedStateHandle.toRoute<ExtraListRoute>()
    val collection: String = route.collection
    val title: String = route.title
    private val _all = MutableStateFlow<List<ExtraItem>?>(null)
    val all: StateFlow<List<ExtraItem>?> = _all.asStateFlow()
    private val _shown = MutableStateFlow<List<ExtraItem>>(emptyList())
    val shown: StateFlow<List<ExtraItem>> = _shown.asStateFlow()
    private val _query = MutableStateFlow("")
    val query: StateFlow<String> = _query.asStateFlow()

    init {
        viewModelScope.launch {
            val list = withContext(Dispatchers.IO) {
                runCatching { repository.items(route.collection) }.getOrDefault(emptyList())
            }
            _all.value = list
            _shown.value = list
        }
    }

    fun onQueryChange(value: String) {
        _query.value = value
        val q = value.trim()
        val list = _all.value ?: return
        _shown.value = if (q.isEmpty()) list else list.filter {
            it.title.contains(q, ignoreCase = true) || it.subtitle.contains(q, ignoreCase = true)
        }
    }
}

@HiltViewModel
class ExtraReaderViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: ExtraRepository,
    private val settings: SettingsRepository,
) : ViewModel() {
    private val route = savedStateHandle.toRoute<ExtraReaderRoute>()
    val itemId: Int = route.itemId
    private val _item = MutableStateFlow<ExtraItem?>(null)
    val item: StateFlow<ExtraItem?> = _item.asStateFlow()
    private val _texts = MutableStateFlow<List<ExtraText>>(emptyList())
    val texts: StateFlow<List<ExtraText>> = _texts.asStateFlow()
    private val _media = MutableStateFlow<List<ExtraMedia>>(emptyList())
    val media: StateFlow<List<ExtraMedia>> = _media.asStateFlow()
    private val _textSize = MutableStateFlow(18)
    val textSize: StateFlow<Int> = _textSize.asStateFlow()
    val viewMode: StateFlow<String> = settings.viewMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), ViewModes.SCROLL)
    val twoPage: StateFlow<Boolean> = settings.twoPage
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    /** Файл от медията на колекциите (`beinsabg_extra_media/...`). */
    fun mediaFile(path: String): File? = repository.mediaFile(path)

    init {
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    Triple(repository.item(route.itemId), repository.texts(route.itemId), repository.media(route.itemId))
                }.getOrNull()
            }
            if (result != null) {
                _item.value = result.first
                _texts.value = result.second
                _media.value = result.third
            }
        }
        viewModelScope.launch {
            settings.textSize.collect { _textSize.value = it }
        }
    }
}

@HiltViewModel
class BibleTocViewModel @Inject constructor(private val repository: ExtraRepository) : ViewModel() {
    private val _books = MutableStateFlow<List<BibleBook>?>(null)
    val books: StateFlow<List<BibleBook>?> = _books.asStateFlow()

    init {
        viewModelScope.launch {
            _books.value = withContext(Dispatchers.IO) {
                runCatching { repository.bibleToc() }.getOrDefault(emptyList())
            }
        }
    }
}

// MARK: - Screens

@Composable
fun LibraryScreen(
    onBack: () -> Unit,
    onOpen: (String, String) -> Unit,
    onBibleToc: () -> Unit,
    viewModel: LibraryViewModel = hiltViewModel(),
) {
    val collections by viewModel.collections.collectAsStateWithLifecycle()

    ScreenScaffold(title = "Библиотека", onBack = onBack) { padding ->
        val list = collections
        if (list == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            if (list.isEmpty()) {
                item {
                    Text(
                        "Няма данни (липсва beinsabg_extra.db).",
                        modifier = Modifier.padding(16.dp),
                    )
                }
            }
            items(list, key = { it.id }) { collection ->
                ListItem(
                    headlineContent = { Text(collection.title) },
                    supportingContent = { Text("${collection.itemsCount} записа") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpen(collection.id, collection.title) },
                )
            }
            item {
                ListItem(
                    headlineContent = { Text("Библията на Учителя — съдържание") },
                    supportingContent = { Text("66 книги") },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onBibleToc() },
                )
            }
        }
    }
}

@Composable
fun ExtraListScreen(
    onBack: () -> Unit,
    onOpen: (Int) -> Unit,
    viewModel: ExtraListViewModel = hiltViewModel(),
) {
    val shown by viewModel.shown.collectAsStateWithLifecycle()
    val query by viewModel.query.collectAsStateWithLifecycle()
    val all by viewModel.all.collectAsStateWithLifecycle()

    ScreenScaffold(title = viewModel.title, onBack = onBack) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            androidx.compose.material3.OutlinedTextField(
                value = query,
                onValueChange = viewModel::onQueryChange,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                singleLine = true,
                placeholder = { Text("Филтър по заглавие…") },
            )
            Text(
                if (all == null) "Зареждане…" else "Показани ${shown.size} от ${all?.size ?: 0}",
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
            )
            LazyColumn(modifier = Modifier.fillMaxSize()) {
                items(shown, key = { it.id }) { item ->
                    ListItem(
                        headlineContent = { Text(item.title.ifBlank { item.sourceId }) },
                        supportingContent = { if (item.subtitle.isNotBlank()) Text(item.subtitle, maxLines = 2) },
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onOpen(item.id) },
                    )
                }
            }
        }
    }
}

@Composable
fun ExtraReaderScreen(
    onBack: () -> Unit,
    onOpenPdf: (String, String) -> Unit = { _, _ -> },
    viewModel: ExtraReaderViewModel = hiltViewModel(),
) {
    val item by viewModel.item.collectAsStateWithLifecycle()
    val texts by viewModel.texts.collectAsStateWithLifecycle()
    val media by viewModel.media.collectAsStateWithLifecycle()
    val textSize by viewModel.textSize.collectAsStateWithLifecycle()
    val viewMode by viewModel.viewMode.collectAsStateWithLifecycle()
    val twoPage by viewModel.twoPage.collectAsStateWithLifecycle()
    val bookMode = viewMode == ViewModes.BOOK
    val context = LocalContext.current

    val scrollState = rememberScrollState()
    val chrome = rememberReaderChrome(scrollState)
    ScreenScaffold(
        title = item?.title?.ifBlank { "Четене" } ?: "Четене",
        onBack = onBack,
        chromeVisible = if (bookMode) true else chrome.visible,
        // Режим „Книга“ е цял екран: без горна/долна лента и без системни ленти.
        fullScreen = bookMode,
    ) { padding ->
        val it0 = item
        if (it0 == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        if (bookMode) {
            val onSurface = MaterialTheme.colorScheme.onSurface
            val onSurfaceVariant = MaterialTheme.colorScheme.onSurfaceVariant
            val accent = MaterialTheme.colorScheme.primary
            val titleStyle = MaterialTheme.typography.headlineSmall.copy(color = onSurface)
            val invertFilter = nightInvertFilter()
            val headingStyle = MaterialTheme.typography.titleMedium.copy(
                color = onSurface,
                fontWeight = FontWeight.SemiBold,
            )
            val blocks = remember(it0, texts, media, textSize, onSurface, onSurfaceVariant, accent, invertFilter) {
                buildList {
                    add(
                        BookBlock(
                            text = it0.title.ifBlank { it0.sourceId },
                            style = titleStyle,
                            spacingAfterDp = 8,
                        )
                    )
                    if (it0.subtitle.isNotBlank()) {
                        add(
                            BookBlock(
                                text = it0.subtitle,
                                style = TextStyle(
                                    fontSize = (textSize - 3).sp,
                                    lineHeight = ((textSize - 3) * 1.4f).sp,
                                    color = onSurfaceVariant,
                                ),
                                spacingAfterDp = 20,
                            )
                        )
                    }
                    media.forEach { m ->
                        val file = viewModel.mediaFile(m.path)
                        if (file != null) {
                            if (m.path.lowercase().endsWith(".pdf")) {
                                val path = file.absolutePath
                                val title = it0.title
                                add(
                                    BookBlock(
                                        text = "📄 Отвори PDF (${file.name})",
                                        style = TextStyle(
                                            fontSize = (textSize - 2).sp,
                                            lineHeight = ((textSize - 2) * 1.4f).sp,
                                            color = accent,
                                        ),
                                        spacingAfterDp = 12,
                                        onClick = { onOpenPdf(path, title) },
                                    )
                                )
                            } else {
                                add(
                                    BookBlock(
                                        image = file,
                                        imageHeight = 240.dp,
                                        imageColorFilter = invertFilter,
                                        contentDescription = m.path,
                                        spacingAfterDp = 12,
                                    )
                                )
                            }
                        }
                    }
                    val bodyStyle = TextStyle(
                        fontSize = textSize.sp,
                        lineHeight = (textSize * 1.5f).sp,
                        color = onSurface,
                    )
                    texts.forEach { block ->
                        if (block.heading.isNotBlank()) {
                            add(BookBlock(text = block.heading, style = headingStyle, spacingAfterDp = 6))
                        }
                        block.body.trim().split(Regex("\\n+"))
                            .map { it.trim() }
                            .filter { it.isNotEmpty() }
                            .forEach { paragraph ->
                                add(BookBlock(text = paragraph, style = bodyStyle, spacingAfterDp = 12))
                            }
                    }
                    if (texts.isEmpty() && media.isEmpty()) {
                        add(
                            BookBlock(
                                text = "Няма текст за този запис.",
                                style = bodyStyle.copy(color = onSurfaceVariant, fontStyle = FontStyle.Italic),
                                spacingAfterDp = 12,
                            )
                        )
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
            Text(it0.title.ifBlank { it0.sourceId }, style = MaterialTheme.typography.headlineSmall)
            if (it0.subtitle.isNotBlank()) {
                Text(
                    it0.subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            media.forEach { m ->
                val file = viewModel.mediaFile(m.path)
                if (file != null) {
                    if (m.path.lowercase().endsWith(".pdf")) {
                        OutlinedButton(onClick = { onOpenPdf(file.absolutePath, it0.title) }) {
                            Text("📄 Отвори PDF (${file.name})")
                        }
                    } else {
                        AsyncImage(
                            model = file,
                            contentDescription = m.path,
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(max = 520.dp),
                            contentScale = ContentScale.Fit,
                            colorFilter = nightInvertFilter(),
                        )
                    }
                }
            }

            texts.forEach { block ->
                if (block.heading.isNotBlank()) {
                    Text(
                        block.heading,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
                if (block.body.isNotBlank()) {
                    SelectionContainer {
                        Text(
                            text = block.body.trim(),
                            fontSize = textSize.sp,
                            lineHeight = (textSize * 1.5f).sp,
                        )
                    }
                }
            }

            if (texts.isEmpty() && media.isEmpty()) {
                Text("Няма текст за този запис.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

@Composable
fun BibleTocScreen(
    onBack: () -> Unit,
    onOpen: (Int) -> Unit,
    viewModel: BibleTocViewModel = hiltViewModel(),
) {
    val books by viewModel.books.collectAsStateWithLifecycle()

    ScreenScaffold(title = "Библията на Учителя", onBack = onBack) { padding ->
        val list = books
        if (list == null) {
            Text("Зареждане…", modifier = Modifier.padding(padding).padding(16.dp))
            return@ScreenScaffold
        }
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            list.groupBy { it.section }.forEach { (section, booksInSection) ->
                if (section.isNotBlank()) {
                    item(key = "section-$section") {
                        Text(
                            section,
                            style = MaterialTheme.typography.labelLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                        )
                    }
                }
                items(booksInSection, key = { it.id }) { book ->
                    ListItem(
                        headlineContent = { Text(book.title) },
                        supportingContent = { Text("стр. ${book.page}") },
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onOpen(book.itemId) },
                    )
                }
            }
        }
    }
}
