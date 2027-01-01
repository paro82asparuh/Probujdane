package bg.uzunov.probujdane.ui.common

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import kotlinx.coroutines.flow.distinctUntilChanged

/**
 * Контроли при четене (като в iOS/macOS): скриват се при скрол надолу, показват се
 * при скрол нагоре, а едно докосване по текста ги превключва.
 */
@Stable
class ReaderChromeState(initialVisible: Boolean = true) {
    var visible by mutableStateOf(initialVisible)
        private set

    private var lastPos: Int = -1

    fun toggle() { visible = !visible }
    fun hide() { visible = false }
    fun show() { visible = true }

    internal fun onScroll(newPos: Int) {
        val prev = lastPos
        lastPos = newPos
        if (prev < 0) return
        val delta = newPos - prev
        if (delta > 24 && visible) {
            visible = false
        } else if (delta < -24 && !visible) {
            visible = true
        }
    }
}

/** Проследява скрола на LazyColumn. */
@Composable
fun rememberReaderChrome(listState: LazyListState): ReaderChromeState {
    val state = remember { ReaderChromeState() }
    LaunchedEffect(listState) {
        snapshotFlow { listState.firstVisibleItemIndex * 100_000 + listState.firstVisibleItemScrollOffset }
            .distinctUntilChanged()
            .collect { state.onScroll(it) }
    }
    return state
}

/** Проследява скрола на Column + verticalScroll. */
@Composable
fun rememberReaderChrome(scrollState: ScrollState): ReaderChromeState {
    val state = remember { ReaderChromeState() }
    LaunchedEffect(scrollState) {
        snapshotFlow { scrollState.value }
            .distinctUntilChanged()
            .collect { state.onScroll(it) }
    }
    return state
}

/** Едно докосване по съдържанието: скрива/показва контролите. */
fun Modifier.readerTapToggle(chrome: ReaderChromeState): Modifier =
    pointerInput(chrome) {
        detectTapGestures(onTap = { chrome.toggle() })
    }
