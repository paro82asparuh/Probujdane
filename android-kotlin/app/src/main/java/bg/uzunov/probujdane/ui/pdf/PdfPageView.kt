package bg.uzunov.probujdane.ui.pdf

import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import bg.uzunov.probujdane.ui.common.nightInvertFilter
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File

/** Отворен PDF документ (PdfRenderer не е thread-safe → един mutex). */
class PdfDocument(path: String) {
    private val descriptor: ParcelFileDescriptor?
    private val renderer: PdfRenderer?
    private val mutex = Mutex()

    val pageCount: Int
    val error: String?

    init {
        var d: ParcelFileDescriptor? = null
        var r: PdfRenderer? = null
        var err: String? = null
        try {
            val file = File(path)
            require(file.exists()) { "Липсва файл: ${file.name}" }
            d = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            r = PdfRenderer(d)
        } catch (e: Exception) {
            err = e.message ?: "PDF не може да се отвори"
        }
        descriptor = d
        renderer = r
        error = err
        pageCount = runCatching { r?.pageCount ?: 0 }.getOrDefault(0)
    }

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

    fun close() {
        runCatching { renderer?.close() }
        runCatching { descriptor?.close() }
    }
}

/** Показва PDF на страници, една под друга (за нотите в плейъра и в библиотеката). */
@Composable
fun PdfPageView(
    path: String,
    modifier: Modifier = Modifier,
) {
    val document = remember(path) { PdfDocument(path) }
    DisposableEffect(path) {
        onDispose { document.close() }
    }

    val err = document.error
    if (err != null) {
        Text(
            "Грешка: $err",
            color = MaterialTheme.colorScheme.error,
            modifier = modifier.padding(16.dp),
        )
        return
    }

    LazyColumn(modifier = modifier) {
        items(document.pageCount) { page ->
            PdfPageImage(document = document, page = page)
        }
    }
}

@Composable
private fun PdfPageImage(document: PdfDocument, page: Int) {
    var widthPx by remember { mutableStateOf(0) }
    val bitmap by produceState<Bitmap?>(initialValue = null, page, widthPx) {
        if (widthPx > 0) value = document.render(page, (widthPx * 2).coerceAtLeast(600))
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .onSizeChanged { widthPx = it.width }
            .padding(vertical = 4.dp),
        contentAlignment = Alignment.Center,
    ) {
        val bmp = bitmap
        if (bmp != null) {
            Image(
                bitmap = bmp.asImageBitmap(),
                contentDescription = "Страница ${page + 1}",
                modifier = Modifier.fillMaxWidth(),
                colorFilter = nightInvertFilter(),
            )
        } else {
            Box(modifier = Modifier.fillMaxWidth().height(420.dp))
        }
    }
}
