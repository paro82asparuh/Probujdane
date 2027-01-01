package bg.uzunov.probujdane.ui.common

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.isSpecified
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import coil.compose.AsyncImage
import kotlinx.coroutines.launch
import kotlinx.coroutines.yield
import kotlin.math.abs

/** Широк екран (таблет): от тази ширина се предлага „Две страници една до друга“. */
const val WIDE_SCREEN_DP = 840

/** Едно парче съдържание в режим „Книга“: абзац текст или картинка. */
data class BookBlock(
    val text: String = "",
    val style: TextStyle = TextStyle.Default,
    val background: Color? = null,
    /** Модел за Coil (File, Uri, …). Ако е зададен, блокът е картинка. */
    val image: Any? = null,
    val imageHeight: Dp = 220.dp,
    val imageColorFilter: ColorFilter? = null,
    val contentDescription: String = "",
    val onClick: (() -> Unit)? = null,
    /** Празнина след блока (в dp); участва и в измерването. */
    val spacingAfterDp: Int = 10,
)

@Composable
fun isWideScreen(): Boolean = LocalConfiguration.current.screenWidthDp >= WIDE_SCREEN_DP

/**
 * Състояние на режим „Книга“ за екрана, който е отворен в момента.
 *
 * - [active] — AppNav крие долната лента с разделите (и мини плейъра), докато е книга.
 * - [canPage]/[next]/[prev] — MainActivity ги ползва, за да прелиства с бутоните за звука.
 *
 * Собственикът (token) пази състоянието от преждевременно изчистване, когато при
 * навигация старата и новата страница са в композицията за момент едновременно.
 */
object BookModeState {
    var active by mutableStateOf(false)
        private set

    private var owner: Any? = null
    private var nextAction: (() -> Unit)? = null
    private var prevAction: (() -> Unit)? = null

    val canPage: Boolean get() = active && nextAction != null && prevAction != null

    fun activate(token: Any) {
        owner = token
        if (!active) active = true
    }

    fun deactivate(token: Any) {
        if (owner !== token) return
        owner = null
        nextAction = null
        prevAction = null
        active = false
    }

    fun setActions(token: Any, next: (() -> Unit)?, prev: (() -> Unit)?) {
        if (owner !== token) return
        nextAction = next
        prevAction = prev
    }

    fun next(): Boolean {
        val action = nextAction ?: return false
        action()
        return true
    }

    fun prev(): Boolean {
        val action = prevAction ?: return false
        action()
        return true
    }
}

/**
 * Режим „Книга“: пагинация на [blocks] на страници, които се събират на екрана,
 * хоризонтален пейджър за обръщане (плъзгане, докосване вляво/вдясно или стрелките
 * долу), „3 / 87“ и стрелки в долния край. При [twoPage] на широк екран — две
 * последователни страници една до друга (две колони), листени по две.
 *
 * Докато е на екрана, режимът е наистина цял екран: крие системните ленти
 * (статус бар и навигационна лента), а [BookModeState] казва на AppNav да скрие
 * долната лента с разделите. При изход всичко се връща.
 */
@Composable
fun BookPager(
    blocks: List<BookBlock>,
    twoPage: Boolean,
    modifier: Modifier = Modifier,
    onTapCentre: () -> Unit = {},
) {
    val density = LocalDensity.current
    val measurer = rememberTextMeasurer()
    // Стиловете се сливат с LocalTextStyle — така измереният и нарисуваният текст съвпадат.
    val baseTextStyle = LocalTextStyle.current
    val mergedBlocks = remember(blocks, baseTextStyle) {
        blocks.map { b ->
            if (b.image != null) b else b.copy(style = baseTextStyle.merge(b.style))
        }
    }
    val wide = isWideScreen()
    val columns = if (twoPage && wide) 2 else 1
    val scope = rememberCoroutineScope()
    val token = remember { Any() }
    val view = LocalView.current
    val lifecycleOwner = LocalLifecycleOwner.current

    // Цял екран: докато книгата е на екрана, системните ленти (статус бар и
    // навигационна лента) се крият, а BookModeState казва на AppNav да скрие
    // долната лента с разделите. При изход всичко се връща.
    DisposableEffect(token, view, lifecycleOwner) {
        BookModeState.activate(token)
        val window = view.context.findActivity()?.window
        val controller = window?.let { WindowCompat.getInsetsController(it, view) }
        fun hideBars() {
            controller?.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            controller?.hide(WindowInsetsCompat.Type.systemBars())
        }
        hideBars()
        // След връщане от фон системните ленти идват пак — крием ги отново.
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) hideBars()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            BookModeState.deactivate(token)
            // Ако друга книга е поела екрана (при преход), лентите остават скрити.
            if (!BookModeState.active) controller?.show(WindowInsetsCompat.Type.systemBars())
        }
    }

    val pageHorizontalPadding = 20.dp
    // Малко повече място отгоре, за да не е текстът залепен за горния ръб на екрана.
    val pageTopPadding = 22.dp
    val pageBottomPadding = 12.dp
    val footerHeight = 48.dp
    val gutter = 24.dp

    BoxWithConstraints(modifier.fillMaxSize()) {
        val boundedHeight = if (constraints.hasBoundedHeight) constraints.maxHeight
        else with(density) { 640.dp.roundToPx() }
        // Всичко в цели пиксели — точно колкото отнемат padding-ите на реда по-долу.
        val hPadPx = with(density) { pageHorizontalPadding.roundToPx() }
        val topPadPx = with(density) { pageTopPadding.roundToPx() }
        val footerPx = with(density) { footerHeight.roundToPx() }
        val bottomPadPx = with(density) { pageBottomPadding.roundToPx() } + footerPx
        val gutterPx = with(density) { if (columns == 2) gutter.roundToPx() else 0 }

        val contentWidthPx = (constraints.maxWidth - 2 * hPadPx - gutterPx).coerceAtLeast(80)
        val pageWidthPx = (contentWidthPx / columns).coerceAtLeast(60)
        // -2 px: дребна застраховка срещу закръгляне, за да не се отреже последният ред.
        val pageHeightPx = (boundedHeight - topPadPx - bottomPadPx - 2).coerceAtLeast(60)

        var pages by remember { mutableStateOf<List<List<BookBlock>>?>(null) }

        LaunchedEffect(mergedBlocks, pageWidthPx, pageHeightPx, columns, measurer) {
            // Не нулираме старите страници — при смяна на височината (напр. скриване
            // на лентите) не премигва спинър, а се сменят веднага щом са готови.
            pages = paginateBlocks(mergedBlocks, measurer, pageWidthPx, pageHeightPx, density)
        }

        val computed = pages
        val spreads = remember(computed, columns) { computed?.chunked(columns) ?: emptyList() }
        val pagerState = rememberPagerState(pageCount = { spreads.size })
        // Колко трае анимираното обръщане на страница (като при iBooks — кратко и меко).
        val pageTurnSpec = remember {
            tween<Float>(durationMillis = 380, easing = FastOutSlowInEasing)
        }

        DisposableEffect(token, pagerState) {
            BookModeState.setActions(
                token = token,
                next = {
                    if (pagerState.currentPage < pagerState.pageCount - 1) {
                        scope.launch {
                            pagerState.animateScrollToPage(pagerState.currentPage + 1, animationSpec = pageTurnSpec)
                        }
                    }
                },
                prev = {
                    if (pagerState.currentPage > 0) {
                        scope.launch {
                            pagerState.animateScrollToPage(pagerState.currentPage - 1, animationSpec = pageTurnSpec)
                        }
                    }
                },
            )
            onDispose { BookModeState.setActions(token, null, null) }
        }

        when {
            computed == null -> {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
            }
            computed.isEmpty() -> Unit
            else -> {
                LaunchedEffect(spreads.size) {
                    if (spreads.isNotEmpty() && pagerState.currentPage > spreads.lastIndex) {
                        pagerState.scrollToPage(spreads.lastIndex)
                    }
                }

                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier.fillMaxSize(),
                ) { spreadIndex ->
                    val spread = spreads.getOrNull(spreadIndex) ?: emptyList()
                    Row(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = pageHorizontalPadding)
                            .padding(top = pageTopPadding, bottom = pageBottomPadding + footerHeight)
                            .pointerInput(spreadIndex, spreads.size) {
                                detectTapGestures { offset ->
                                    val w = size.width.toFloat()
                                    when {
                                        offset.x < w / 3f -> scope.launch {
                                            if (pagerState.currentPage > 0) {
                                                pagerState.animateScrollToPage(
                                                    pagerState.currentPage - 1,
                                                    animationSpec = pageTurnSpec,
                                                )
                                            }
                                        }
                                        offset.x > w * 2f / 3f -> scope.launch {
                                            if (pagerState.currentPage < spreads.lastIndex) {
                                                pagerState.animateScrollToPage(
                                                    pagerState.currentPage + 1,
                                                    animationSpec = pageTurnSpec,
                                                )
                                            }
                                        }
                                        else -> onTapCentre()
                                    }
                                }
                            },
                        horizontalArrangement = Arrangement.spacedBy(if (columns == 2) gutter else 0.dp),
                    ) {
                        for (c in 0 until columns) {
                            val page = spread.getOrNull(c)
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .fillMaxHeight()
                                    // Обръщане на страницата с 3D завъртане и сянка по ръба.
                                    // (слоят е отвън, за да не се реже завъртяната страница)
                                    .bookPageTurn(pagerState, spreadIndex)
                                    .clipToBounds(),
                            ) {
                                if (page != null) {
                                    page.forEach { block -> BookBlockView(block) }
                                }
                            }
                        }
                    }
                }

                val first = pagerState.currentPage * columns + 1
                val last = minOf(first + columns - 1, computed.size)
                val label = if (columns == 2 && last > first) "$first–$last / ${computed.size}"
                else "$first / ${computed.size}"
                // Долу: ‹ брояч › — единствените контроли в режим „Книга“.
                Row(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .padding(bottom = 2.dp),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconButton(
                        onClick = {
                            if (pagerState.currentPage > 0) {
                                scope.launch {
                                    pagerState.animateScrollToPage(
                                        pagerState.currentPage - 1,
                                        animationSpec = pageTurnSpec,
                                    )
                                }
                            }
                        },
                        enabled = pagerState.currentPage > 0,
                    ) {
                        Icon(
                            Icons.AutoMirrored.Filled.KeyboardArrowLeft,
                            contentDescription = "Предишна страница",
                        )
                    }
                    Text(
                        text = label,
                        style = MaterialTheme.typography.labelMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    IconButton(
                        onClick = {
                            if (pagerState.currentPage < spreads.lastIndex) {
                                scope.launch {
                                    pagerState.animateScrollToPage(
                                        pagerState.currentPage + 1,
                                        animationSpec = pageTurnSpec,
                                    )
                                }
                            }
                        },
                        enabled = pagerState.currentPage < spreads.lastIndex,
                    ) {
                        Icon(
                            Icons.AutoMirrored.Filled.KeyboardArrowRight,
                            contentDescription = "Следваща страница",
                        )
                    }
                }
            }
        }
    }
}

private fun Context.findActivity(): Activity? {
    var ctx: Context = this
    while (ctx is ContextWrapper) {
        if (ctx is Activity) return ctx
        ctx = ctx.baseContext
    }
    return null
}

/**
 * Колко е отместването на страницата спрямо центъра на екрана, в страници:
 * 0 — страницата е на екрана; положително — отгръща се наляво; отрицателно —
 * още е отдясно и идва. Чете се в фазата на рисуване, за да не се прекомпозира
 * на всеки кадър от плъзгането.
 */
private fun pageTurnOffset(pagerState: PagerState, pageIndex: Int): Float =
    (pagerState.currentPage - pageIndex) + pagerState.currentPageOffsetFraction

/**
 * Обръщане на страница „като истинска книжна страница“ (iBooks): докато
 * страницата се плъзга или се прелиства с анимация, тя се завърта в 3D около
 * ръба си (transformOrigin), леко се свива и по ръба ѝ пада мека сянка.
 *
 * @param pageIndex индексът на страницата/разтвора в пейджъра.
 */
fun Modifier.bookPageTurn(pagerState: PagerState, pageIndex: Int): Modifier =
    this
        .graphicsLayer {
            val t = pageTurnOffset(pagerState, pageIndex).coerceIn(-1f, 1f)
            if (t >= 0f) {
                // Страницата се отгръща наляво: върти се около левия си ръб, а
                // десният ръб се повдига към четящия.
                rotationY = -t * 55f
                transformOrigin = TransformOrigin(0f, 0.5f)
            } else {
                // Страницата идва отдясно: завърта се около десния си ръб и
                // ляга на място, докато наближава центъра.
                rotationY = t * 26f
                transformOrigin = TransformOrigin(1f, 0.5f)
            }
            // По-голямо разстояние до камерата = по-мека перспектива.
            cameraDistance = 14f * density
            val lift = abs(t)
            val shrink = 1f - 0.02f * lift
            scaleX = shrink
            scaleY = shrink
        }
        .drawWithContent {
            drawContent()
            drawBookPageTurnShade(pageTurnOffset(pagerState, pageIndex).coerceIn(-1f, 1f))
        }

/** Сянка по ръба на прелистващата се страница — колкото по-далеч е, толкова по-тъмна. */
private fun DrawScope.drawBookPageTurnShade(t: Float) {
    val strength = abs(t)
    if (strength < 0.001f) return
    val band = size.width * 0.42f
    val dark = if (t >= 0f) 0.34f else 0.22f
    drawRect(
        brush = Brush.horizontalGradient(
            0f to Color.Black.copy(alpha = dark * strength),
            1f to Color.Transparent,
            startX = 0f,
            endX = band,
        ),
        topLeft = Offset.Zero,
        size = Size(band, size.height),
    )
}

@Composable
private fun BookBlockView(block: BookBlock) {
    val spacing = block.spacingAfterDp.dp
    val image = block.image
    if (image != null) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = spacing),
        ) {
            AsyncImage(
                model = image,
                contentDescription = block.contentDescription.ifBlank { null },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(block.imageHeight),
                colorFilter = block.imageColorFilter,
            )
        }
        return
    }
    if (block.text.isEmpty()) return
    val onClick = block.onClick
    val modifier: Modifier = Modifier
        .fillMaxWidth()
        .then(
            if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier
        )
        .padding(bottom = spacing)
        .then(
            if (block.background != null) Modifier.background(block.background, RoundedCornerShape(6.dp))
            else Modifier
        )
    Text(
        text = block.text,
        style = block.style,
        modifier = modifier,
    )
}

/**
 * Разделя [blocks] на страници с размери [widthPx] × [heightPx].
 *
 * Мери с [TextMeasurer] БЕЗ ограничение по височина (само по ширина): така
 * разположението на редовете е точно това, което после ще нарисува Text, а
 * колко реда се побират се смята по `getLineBottom` срещу наличното място.
 * (С ограничение по височина Compose прекроява абзаца до `maxLines`, който се
 * побира, и тогава не може да се разбере, че текстът е отрязан — така се губеше
 * по половин страница текст на всеки дълъг абзац.)
 *
 * Прави се на парчета с [yield], за да не блокира интерфейса.
 */
private suspend fun paginateBlocks(
    blocks: List<BookBlock>,
    measurer: TextMeasurer,
    widthPx: Int,
    heightPx: Int,
    density: Density,
): List<List<BookBlock>> {
    val pages = ArrayList<List<BookBlock>>()
    var current = ArrayList<BookBlock>()
    var used = 0f

    fun gapPx(block: BookBlock): Float = with(density) { block.spacingAfterDp.dp.toPx() }

    fun flush() {
        if (current.isNotEmpty()) {
            pages.add(current)
            current = ArrayList()
            used = 0f
        }
    }

    for (raw in blocks) {
        if (raw.image != null) {
            val h = with(density) { raw.imageHeight.toPx() }
            val gap = gapPx(raw)
            if (current.isNotEmpty() && used + h + gap > heightPx) flush()
            current.add(raw)
            used += h + gap
            continue
        }
        var remaining = raw.text.trim()
        if (remaining.isEmpty()) continue
        val gap = gapPx(raw)
        val style = raw.style
        val fontSizePx = with(density) {
            if (style.fontSize.isSpecified) style.fontSize.toPx() else 18.sp.toPx()
        }
        val lineHeightPx = with(density) {
            if (style.lineHeight.isSpecified) style.lineHeight.toPx()
            else fontSizePx * 1.5f
        }.coerceAtLeast(1f)
        val charsPerLine = maxOf(8, (widthPx / (fontSizePx * 0.55f)).toInt())
        var guard = 0
        while (remaining.isNotEmpty() && guard++ < 100_000) {
            val availH = heightPx - used - gap
            if (availH < lineHeightPx * 0.5f && current.isNotEmpty()) {
                flush()
                continue
            }
            // Прозорец от текст — при много дълъг абзац не мерим целия остатък всеки път.
            // Вземаме ~2 страници, за да е сигурно, че има и текст за отрязване.
            val linesFit = maxOf(1, (availH.coerceAtLeast(lineHeightPx) / lineHeightPx).toInt())
            val windowChars = (charsPerLine * linesFit * 2 + 64).coerceAtMost(remaining.length)
            val window: String = if (windowChars >= remaining.length) remaining else {
                var cut = windowChars
                while (cut > windowChars / 2 && cut > 0 &&
                    !remaining[cut - 1].isWhitespace() && !remaining[cut].isWhitespace()
                ) {
                    cut--
                }
                val safeCut = if (cut <= windowChars / 2) windowChars else cut
                remaining.substring(0, safeCut.coerceAtMost(remaining.length))
            }
            val result = measurer.measure(
                text = AnnotatedString(window),
                style = style,
                overflow = TextOverflow.Clip,
                softWrap = true,
                maxLines = Int.MAX_VALUE,
                // Само ширина: разположението е пълно, височината проверяваме сами.
                constraints = Constraints(maxWidth = widthPx),
            )
            // Броим редовете, чийто долен ръб се побира в наличното място.
            var visibleLines = 0
            var lastBottom = 0f
            val totalLines = result.lineCount
            for (i in 0 until totalLines) {
                val bottom = result.getLineBottom(i)
                if (bottom <= availH + 0.5f) {
                    visibleLines = i + 1
                    lastBottom = bottom
                } else {
                    break
                }
            }
            if (totalLines > 0 && visibleLines == totalLines) {
                // Целият прозорец се побира на страницата.
                val head = window.trimEnd()
                if (head.isNotEmpty()) {
                    current.add(raw.copy(text = head))
                    used += lastBottom + gap
                }
                remaining = if (window.length >= remaining.length) "" else {
                    remaining.substring(window.length).trimStart()
                }
            } else if (visibleLines > 0) {
                // Побират се само първите visibleLines реда — режем до края на последния.
                var end = result.getLineEnd(visibleLines - 1)
                if (end <= 0) end = 1
                end = end.coerceAtMost(remaining.length)
                val head = remaining.substring(0, end).trimEnd()
                if (head.isNotEmpty()) {
                    current.add(raw.copy(text = head))
                    remaining = remaining.substring(end).trimStart()
                } else {
                    val forced = remaining.substring(0, 1)
                    current.add(raw.copy(text = forced))
                    remaining = remaining.substring(1).trimStart()
                }
                flush()
            } else {
                // Нито един ред не се побира.
                if (current.isNotEmpty()) {
                    flush()
                    continue
                }
                // Празна страница, а дори един ред не стига (много дребна височина/едър
                // шрифт): слагаме поне един ред, за да не циклим вечно.
                var end = if (totalLines > 0) result.getLineEnd(0) else 0
                if (end <= 0) end = 1
                end = end.coerceAtMost(remaining.length)
                val piece = remaining.substring(0, end)
                current.add(raw.copy(text = piece.trimEnd().ifEmpty { piece }))
                remaining = remaining.substring(end).trimStart()
                flush()
            }
            yield()
        }
    }
    flush()
    return pages
}

/** Помощно: стил на абзац с даден размер и цвят. */
fun bookTextStyle(fontSize: TextUnit, lineHeight: TextUnit, color: Color) = TextStyle(
    fontSize = fontSize,
    lineHeight = lineHeight,
    color = color,
)
