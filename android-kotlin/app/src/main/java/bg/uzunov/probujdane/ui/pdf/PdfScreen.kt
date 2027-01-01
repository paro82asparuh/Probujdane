package bg.uzunov.probujdane.ui.pdf

import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import bg.uzunov.probujdane.ui.common.nightInvertFilter
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import bg.uzunov.probujdane.ui.PdfRoute
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import javax.inject.Inject

/** Вграден PDF четец (PdfRenderer) — нотите се гледат в приложението, не в чужд. */
@HiltViewModel
class PdfViewModel @Inject constructor(savedStateHandle: SavedStateHandle) : ViewModel() {

    private val route = savedStateHandle.toRoute<PdfRoute>()
    val path: String = route.path
    val title: String = route.title

    private val _pageCount = MutableStateFlow(0)
    val pageCount: StateFlow<Int> = _pageCount.asStateFlow()

    private val _error = MutableStateFlow<String?>(null)
    val error: StateFlow<String?> = _error.asStateFlow()

    private var descriptor: ParcelFileDescriptor? = null
    private var renderer: PdfRenderer? = null
    private val mutex = Mutex()

    init {
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val file = File(path)
                    require(file.exists()) { "Липсва файл: ${file.name}" }
                    val fd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
                    descriptor = fd
                    val r = PdfRenderer(fd)
                    renderer = r
                    r.pageCount
                }
            }
            result.onSuccess { _pageCount.value = it }
                .onFailure { _error.value = it.message ?: "PDF не може да се отвори" }
        }
    }

    /** Рендерира страница като Bitmap с дадена ширина (px). */
    suspend fun render(index: Int, widthPx: Int): Bitmap? = withContext(Dispatchers.IO) {
        mutex.withLock {
            val r = renderer ?: return@withLock null
            if (index < 0 || index >= r.pageCount) return@withLock null
            runCatching {
                r.openPage(index).use { page ->
                    val scale = widthPx.toFloat() / page.width.toFloat()
                    val height = (page.height * scale).toInt().coerceAtLeast(1)
                    val bitmap = Bitmap.createBitmap(widthPx, height, Bitmap.Config.ARGB_8888)
                    bitmap.eraseColor(android.graphics.Color.WHITE)
                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    bitmap
                }
            }.getOrNull()
        }
    }

    override fun onCleared() {
        runCatching { renderer?.close() }
        runCatching { descriptor?.close() }
        super.onCleared()
    }
}

@Composable
fun PdfScreen(
    onBack: () -> Unit,
    viewModel: PdfViewModel = hiltViewModel(),
) {
    val pageCount by viewModel.pageCount.collectAsStateWithLifecycle()
    val error by viewModel.error.collectAsStateWithLifecycle()
    val pagerState = rememberPagerState(pageCount = { pageCount })
    val density = LocalDensity.current

    ScreenScaffold(
        title = viewModel.title.ifBlank { "Ноти" },
        onBack = onBack,
    ) { padding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .background(Color(0xFF202020)),
        ) {
            val err = error
            if (err != null) {
                Text(
                    "Грешка: $err",
                    color = Color(0xFFFF8A80),
                    modifier = Modifier
                        .align(Alignment.Center)
                        .padding(24.dp),
                )
                return@ScreenScaffold
            }
            if (pageCount == 0) {
                Column(modifier = Modifier.align(Alignment.Center)) {
                    LinearProgressIndicator()
                    Text("Зареждане…", color = Color.White, modifier = Modifier.padding(top = 12.dp))
                }
                return@ScreenScaffold
            }

            HorizontalPager(
                state = pagerState,
                modifier = Modifier.fillMaxSize(),
            ) { page ->
                PdfPage(
                    page = page,
                    render = { index, width -> viewModel.render(index, width) },
                )
            }

            Text(
                "${pagerState.currentPage + 1} / $pageCount",
                color = Color.White,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(12.dp)
                    .background(Color(0x88000000))
                    .padding(horizontal = 10.dp, vertical = 4.dp),
            )
        }
    }
}

@Composable
private fun PdfPage(
    page: Int,
    render: suspend (Int, Int) -> Bitmap?,
) {
    var widthPx by remember { mutableStateOf(0) }
    var scale by remember { mutableFloatStateOf(1f) }
    var offsetX by remember { mutableFloatStateOf(0f) }
    var offsetY by remember { mutableFloatStateOf(0f) }

    val bitmap by produceState<Bitmap?>(initialValue = null, page, widthPx) {
        if (widthPx > 0) {
            value = render(page, (widthPx * 2).coerceAtLeast(600))
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .onSizeChanged { widthPx = it.width }
            .pointerInput(Unit) {
                detectTransformGestures { _, pan, zoom, _ ->
                    scale = (scale * zoom).coerceIn(1f, 5f)
                    if (scale > 1f) {
                        offsetX += pan.x
                        offsetY += pan.y
                    } else {
                        offsetX = 0f
                        offsetY = 0f
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        val bmp = bitmap
        if (bmp != null) {
            Image(
                bitmap = bmp.asImageBitmap(),
                contentDescription = "Страница ${page + 1}",
                modifier = Modifier
                    .fillMaxWidth()
                    .graphicsLayer(
                        scaleX = scale,
                        scaleY = scale,
                        translationX = offsetX,
                        translationY = offsetY,
                    ),
                colorFilter = nightInvertFilter(),
            )
        } else {
            LinearProgressIndicator(modifier = Modifier.fillMaxWidth(0.4f))
        }
    }
}
