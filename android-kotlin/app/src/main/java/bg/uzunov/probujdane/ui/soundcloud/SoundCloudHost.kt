package bg.uzunov.probujdane.ui.soundcloud

import android.annotation.SuppressLint
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.SoundCloudController
import bg.uzunov.probujdane.data.SoundCloudState
import bg.uzunov.probujdane.data.soundCloudWidgetUrl
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.StateFlow
import javax.inject.Inject

@HiltViewModel
class SoundCloudViewModel @Inject constructor(
    private val controller: SoundCloudController,
) : ViewModel() {
    val state: StateFlow<SoundCloudState> = controller.state
    fun minimize() = controller.minimize()
    fun expand() = controller.expand()
    fun stop() = controller.stop()
}

/** Лента/панел със SoundCloud плейъра в дъното на екрана; свива се до лента, без да спира музиката. */
@Composable
fun SoundCloudHost(
    modifier: Modifier = Modifier,
    viewModel: SoundCloudViewModel = hiltViewModel(),
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    if (!state.started) return

    Surface(
        modifier = modifier.fillMaxWidth(),
        tonalElevation = 5.dp,
        shadowElevation = 12.dp,
    ) {
        // Свит: лентата покрива лентата с разделите (както в iOS), затова пазим
        // мястото ѝ, за да не се подават икони изпод плейъра.
        val bottomPad = if (state.expanded) 0.dp else 80.dp
        Column(modifier = Modifier.navigationBarsPadding().padding(bottom = bottomPad)) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        state.title.ifBlank { "SoundCloud" },
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                    )
                    if (state.label.isNotBlank()) {
                        Text(
                            state.label,
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                        )
                    }
                }
                IconButton(onClick = { if (state.expanded) viewModel.minimize() else viewModel.expand() }) {
                    Icon(
                        if (state.expanded) Icons.Filled.KeyboardArrowDown else Icons.Filled.KeyboardArrowUp,
                        contentDescription = if (state.expanded) "Свий плейъра" else "Разгъни плейъра",
                    )
                }
                IconButton(onClick = { viewModel.stop() }) {
                    Icon(Icons.Filled.Close, contentDescription = "Спри и затвори")
                }
            }
            // WebView-ът остава в дървото и когато е свит (с височина 1dp) —
            // така музиката продължава да свири, както в iOS.
            SoundCloudWebView(
                url = soundCloudWidgetUrl(state.url),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(if (state.expanded) 200.dp else 1.dp)
                    .alpha(if (state.expanded) 1f else 0f),
            )
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
fun SoundCloudWebView(url: String, modifier: Modifier = Modifier) {
    AndroidView(
        modifier = modifier,
        factory = { context ->
            WebView(context).apply {
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = true
                settings.mediaPlaybackRequiresUserGesture = false
                // Страницата на widget-а е с прозрачен фон — фонът на WebView-а се вижда,
                // затова трябва да е бял (иначе плеърът изглежда като черен правоъгълник).
                setBackgroundColor(android.graphics.Color.WHITE)
                webViewClient = object : WebViewClient() {
                    override fun onPageFinished(view: WebView, url: String) {
                        // Widget-ът вдига височините си през CSS проценти; в WebView процентът
                        // спрямо изгледа понякога се разрешава на 0 и плеърът излиза с нулева
                        // височина. Затова задаваме изрично височината в пиксели.
                        view.forceWidgetHeight()
                        // Автоматично пускане: widget-ът идва с auto_play=true, но
                        // WebView-ът не го пуска сам — натискаме бутона за пускане.
                        view.postDelayed({ view.evaluateJavascript(AUTOPLAY_JS, null) }, 900)
                        view.postDelayed({ view.evaluateJavascript(AUTOPLAY_JS, null) }, 2600)
                    }
                }
                addOnLayoutChangeListener { v, _, _, _, _, _, _, _, _ -> (v as WebView).forceWidgetHeight() }
            }
        },
        update = { web ->
            if (web.url != url) web.loadUrl(url)
        },
    )
}

private const val AUTOPLAY_JS = """
(function () {
  try {
    var b = document.querySelector('button.playButton');
    if (b && !/playing/.test(b.className || '')) b.click();
  } catch (e) {}
})()
"""

private const val FORCE_HEIGHT_JS = """
(function () {
  var h = window.innerHeight || document.documentElement.clientHeight || 0;
  if (h < 10) return;
  document.documentElement.style.setProperty('height', h + 'px', 'important');
  document.body.style.setProperty('height', h + 'px', 'important');
  var w = document.getElementById('widget');
  if (w) w.style.setProperty('height', h + 'px', 'important');
})()
"""

private fun WebView.forceWidgetHeight() {
    if (height <= 0) return
    evaluateJavascript(FORCE_HEIGHT_JS, null)
    postDelayed({ evaluateJavascript(FORCE_HEIGHT_JS, null) }, 700)
}
