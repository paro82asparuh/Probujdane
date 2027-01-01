package bg.uzunov.probujdane.ui.books

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import bg.uzunov.probujdane.data.BookRepository
import bg.uzunov.probujdane.data.ExtraRepository
import bg.uzunov.probujdane.data.SettingsRepository
import bg.uzunov.probujdane.data.UserRepository
import bg.uzunov.probujdane.data.ViewModes
import bg.uzunov.probujdane.data.model.ExtraCollection
import bg.uzunov.probujdane.data.model.NaukaChapter
import bg.uzunov.probujdane.data.model.SimpleTextItem
import bg.uzunov.probujdane.data.model.ZavetLine
import bg.uzunov.probujdane.ui.NaukaChapterRoute
import bg.uzunov.probujdane.ui.SimpleTextListRoute
import bg.uzunov.probujdane.ui.SimpleTextRoute
import bg.uzunov.probujdane.ui.ZavetChapterRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import javax.inject.Inject

@HiltViewModel
class NaukaViewModel @Inject constructor(private val repository: BookRepository) : ViewModel() {
    private val _chapters = MutableStateFlow<List<NaukaChapter>?>(null)
    val chapters: StateFlow<List<NaukaChapter>?> = _chapters.asStateFlow()

    init {
        viewModelScope.launch {
            _chapters.value = withContext(Dispatchers.IO) {
                runCatching { repository.naukaChapters() }.getOrDefault(emptyList())
            }
        }
    }
}

@HiltViewModel
class NaukaChapterViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: BookRepository,
    settings: SettingsRepository,
) : ViewModel() {
    private val route = savedStateHandle.toRoute<NaukaChapterRoute>()
    private val _chapter = MutableStateFlow<NaukaChapter?>(null)
    val chapter: StateFlow<NaukaChapter?> = _chapter.asStateFlow()
    val textSize: StateFlow<Int> = settings.textSize
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 18)
    val viewMode: StateFlow<String> = settings.viewMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), ViewModes.SCROLL)
    val twoPage: StateFlow<Boolean> = settings.twoPage
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    init {
        viewModelScope.launch {
            _chapter.value = withContext(Dispatchers.IO) {
                runCatching { repository.naukaChapters().firstOrNull { it.id == route.id } }.getOrNull()
            }
        }
    }
}

@HiltViewModel
class ZavetViewModel @Inject constructor(private val repository: BookRepository) : ViewModel() {
    private val _chapters = MutableStateFlow<List<ZavetLine>?>(null)
    val chapters: StateFlow<List<ZavetLine>?> = _chapters.asStateFlow()

    init {
        viewModelScope.launch {
            _chapters.value = withContext(Dispatchers.IO) {
                runCatching { repository.zavetChapters() }.getOrDefault(emptyList())
            }
        }
    }
}

@HiltViewModel
class ZavetChapterViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: BookRepository,
    settings: SettingsRepository,
) : ViewModel() {
    private val route = savedStateHandle.toRoute<ZavetChapterRoute>()
    private val _lines = MutableStateFlow<List<ZavetLine>?>(null)
    val lines: StateFlow<List<ZavetLine>?> = _lines.asStateFlow()
    val startId: Int = route.startId
    val textSize: StateFlow<Int> = settings.textSize
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 18)
    val viewMode: StateFlow<String> = settings.viewMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), ViewModes.SCROLL)
    val twoPage: StateFlow<Boolean> = settings.twoPage
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    init {
        viewModelScope.launch {
            _lines.value = withContext(Dispatchers.IO) {
                runCatching { repository.zavetSection(route.startId) }.getOrDefault(emptyList())
            }
        }
    }
}

@HiltViewModel
class SimpleTextListViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: BookRepository,
) : ViewModel() {
    private val route = savedStateHandle.toRoute<SimpleTextListRoute>()
    val source: String = route.source
    val title: String = route.title
    private val _items = MutableStateFlow<List<SimpleTextItem>?>(null)
    val items: StateFlow<List<SimpleTextItem>?> = _items.asStateFlow()

    init {
        viewModelScope.launch {
            _items.value = withContext(Dispatchers.IO) {
                runCatching {
                    if (route.source == "molitvi") repository.molitvi() else repository.formuli()
                }.getOrDefault(emptyList())
            }
        }
    }
}

@HiltViewModel
class SimpleTextViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: BookRepository,
    private val settings: SettingsRepository,
    private val user: UserRepository,
) : ViewModel() {
    private val route = savedStateHandle.toRoute<SimpleTextRoute>()
    val source: String = route.source
    private val _item = MutableStateFlow<SimpleTextItem?>(null)
    val item: StateFlow<SimpleTextItem?> = _item.asStateFlow()
    private val _favorite = MutableStateFlow(false)
    val favorite: StateFlow<Boolean> = _favorite.asStateFlow()
    private val _textSize = MutableStateFlow(18)
    val textSize: StateFlow<Int> = _textSize.asStateFlow()
    val viewMode: StateFlow<String> = settings.viewMode
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), ViewModes.SCROLL)
    val twoPage: StateFlow<Boolean> = settings.twoPage
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    init {
        viewModelScope.launch {
            _item.value = withContext(Dispatchers.IO) {
                runCatching { repository.simpleItem(route.source, route.id) }.getOrNull()
            }
        }
        viewModelScope.launch {
            user.isFavorite(UserRepository.Kinds.SIMPLE, "${route.source}|${route.id}")
                .collect { _favorite.value = it }
        }
        viewModelScope.launch {
            settings.textSize.collect { _textSize.value = it }
        }
    }

    fun toggleFavorite() {
        val item = _item.value ?: return
        viewModelScope.launch {
            user.toggleFavorite(
                UserRepository.Kinds.SIMPLE,
                "${route.source}|${route.id}",
                item.title,
                if (route.source == "molitvi") "Молитва" else "Формула",
            )
        }
    }
}

/** Колекциите за меню „Книги и библиотека“ (без „Ноти“ и „Стар правопис“ — както в iOS). */
@HiltViewModel
class BooksMenuViewModel @Inject constructor(
    private val extra: ExtraRepository,
) : ViewModel() {

    private val _collections = MutableStateFlow<List<ExtraCollection>>(emptyList())
    val collections: StateFlow<List<ExtraCollection>> = _collections.asStateFlow()

    init {
        viewModelScope.launch {
            val list = withContext(Dispatchers.IO) {
                runCatching { extra.collections() }.getOrDefault(emptyList())
            }
            _collections.value = list.filter { it.id != "noti" && it.id != "star_pravopis" }
        }
    }
}
