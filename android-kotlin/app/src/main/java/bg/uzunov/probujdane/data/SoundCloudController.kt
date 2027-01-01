package bg.uzunov.probujdane.data

import bg.uzunov.probujdane.data.model.AudioLink
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import javax.inject.Inject
import javax.inject.Singleton

/** Състояние на вградения SoundCloud плейър (като `SoundCloudPlayer` в iOS). */
data class SoundCloudState(
    val url: String = "",
    val title: String = "",
    val label: String = "",
    val expanded: Boolean = true,
    val started: Boolean = false,
)

@Singleton
class SoundCloudController @Inject constructor() {

    private val _state = MutableStateFlow(SoundCloudState())
    val state: StateFlow<SoundCloudState> = _state.asStateFlow()

    fun play(track: AudioLink, title: String) {
        _state.update {
            it.copy(url = track.url, title = title, label = track.label, expanded = true, started = true)
        }
    }

    fun minimize() = _state.update { it.copy(expanded = false) }
    fun expand() = _state.update { it.copy(expanded = true) }

    fun stop() = _state.update { SoundCloudState() }
}

/** URL на официалния SoundCloud widget за даден запис. */
fun soundCloudWidgetUrl(track: String): String {
    val params = listOf(
        "url" to track,
        "color" to "#ff5500",
        "auto_play" to "true",
        "hide_related" to "true",
        "show_comments" to "false",
        "show_user" to "true",
        "show_artwork" to "true",
        "visual" to "false",
    )
    val query = params.joinToString("&") { (k, v) ->
        "$k=" + java.net.URLEncoder.encode(v, "UTF-8")
    }
    return "https://w.soundcloud.com/player/?$query"
}
