package bg.uzunov.probujdane.data

import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import bg.uzunov.probujdane.data.model.PlayType
import bg.uzunov.probujdane.data.model.Song
import bg.uzunov.probujdane.playback.PlaybackService
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.io.File
import javax.inject.Inject
import javax.inject.Singleton

data class PlayerState(
    val songId: Int = -1,
    val title: String = "",
    val playType: PlayType = PlayType.Vocal,
    val isPanevritmia: Boolean = false,
    val hasVocal: Boolean = false,
    val hasInstrumental: Boolean = false,
    val isPlaying: Boolean = false,
    val isBuffering: Boolean = false,
    val positionMs: Long = 0,
    val durationMs: Long = 0,
    val error: String? = null,
    val queueSize: Int = 0,
    val queueIndex: Int = 0,
) {
    /** „Песен · инструментал · 3/170“ — както в PlayerBar на Apple версията. */
    val subtitle: String
        get() {
            val parts = mutableListOf<String>()
            parts.add(if (isPanevritmia) "Паневритмия" else "Песен")
            if (playType == PlayType.Instrumental) parts.add("инструментал")
            if (queueSize > 1) parts.add("${queueIndex + 1}/${queueSize}")
            return parts.joinToString(" · ")
        }
}

/** Един ExoPlayer за приложението + опашка (списък) + MediaSession за фоновата услуга. */
@Singleton
class PlayerController @Inject constructor(
    @ApplicationContext private val context: Context,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var player: ExoPlayer? = null
    private var mediaSession: MediaSession? = null
    private var ticker: Job? = null
    private var queue: List<Song> = emptyList()

    private val _state = MutableStateFlow(PlayerState())
    val state: StateFlow<PlayerState> = _state.asStateFlow()

    /** Активната MediaSession (за фоновата услуга). */
    val session: MediaSession? get() = mediaSession

    fun playerOrNull(): ExoPlayer? = player

    /** Създава сесията веднъж — извиква се от [PlaybackService]. */
    fun attachSession(context: Context) {
        ensurePlayer()
        ensureSession(context)
    }

    private fun ensureSession(context: Context) {
        val p = ensurePlayer()
        if (mediaSession == null) {
            mediaSession = MediaSession.Builder(context.applicationContext, p).build()
        }
    }

    fun releaseSession() {
        mediaSession?.release()
        mediaSession = null
    }

    private fun ensurePlayer(): ExoPlayer {
        player?.let { return it }
        val p = ExoPlayer.Builder(context).build()
        p.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                _state.update { it.copy(isPlaying = isPlaying) }
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                _state.update {
                    it.copy(
                        isBuffering = playbackState == Player.STATE_BUFFERING,
                        durationMs = p.duration.coerceAtLeast(0),
                    )
                }
            }

            override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                syncFromPlayer()
            }

            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                _state.update {
                    it.copy(
                        error = error.message ?: "грешка при възпроизвеждане",
                        isPlaying = false,
                    )
                }
            }
        })
        player = p
        ensureSession(context)
        return p
    }

    /** Локален файл за песента (по избрания режим), ако го има. */
    private fun localFile(song: Song, type: PlayType): File? {
        val name = song.fileName(type)
        if (name.isBlank()) return null
        val f = File(DataFiles.dataDir(context), "${song.folder}/$name")
        return if (f.exists()) f else null
    }

    /** Какво ще се пусне: локален файл или линк (Dropbox). */
    private fun sourceFor(song: Song, type: PlayType): String? {
        localFile(song, type)?.let { return it.absolutePath }
        song.link(type).takeIf { it.isNotBlank() }?.let { return it }
        val other = if (type == PlayType.Instrumental) PlayType.Vocal else PlayType.Instrumental
        localFile(song, other)?.let { return it.absolutePath }
        song.link(other).takeIf { it.isNotBlank() }?.let { return it }
        return null
    }

    private fun mediaItem(song: Song, type: PlayType): MediaItem? {
        val src = sourceFor(song, type) ?: return null
        return MediaItem.Builder()
            .setUri(src)
            .setMediaId(song.id.toString())
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(song.title)
                    .setArtist("Беинса Дуно")
                    .setAlbumTitle(if (song.isPanevritmia) "Паневритмия" else "Песни")
                    .build()
            )
            .build()
    }

    /** Пусни песен по id (сама или с опашката, от която идва). */
    fun play(song: Song, type: PlayType = song.initialPlayType) {
        play(listOf(song.withType(type)), 0)
    }

    /** Пусни списък от дадена позиция (като `play(queue:startAt:)` в iOS). */
    fun play(songs: List<Song>, startAt: Int) {
        val prepared = songs.mapNotNull { song ->
            val type = song.playType
            mediaItem(song, type)?.let { song to it }
        }
        if (prepared.isEmpty()) {
            _state.update {
                it.copy(
                    songId = songs.firstOrNull()?.id ?: -1,
                    title = songs.firstOrNull()?.title.orEmpty(),
                    isPlaying = false,
                    error = "Няма файл и линк за тази песен",
                )
            }
            return
        }
        val startSong = songs.getOrNull(startAt)
        val startIndex = prepared.indexOfFirst { it.first.id == startSong?.id }.coerceAtLeast(0)
        queue = prepared.map { it.first }
        val p = ensurePlayer()
        _state.update { it.copy(error = null, positionMs = 0, durationMs = 0) }
        startService()
        p.setMediaItems(prepared.map { it.second }, startIndex, 0L)
        p.prepare()
        p.playWhenReady = true
        syncFromPlayer()
        startTicker()
    }

    private fun syncFromPlayer() {
        val p = player ?: return
        val index = p.currentMediaItemIndex.coerceAtLeast(0)
        val song = queue.getOrNull(index)
        _state.update {
            it.copy(
                songId = song?.id ?: -1,
                title = song?.title.orEmpty(),
                playType = song?.playType ?: PlayType.Vocal,
                isPanevritmia = song?.isPanevritmia ?: false,
                hasVocal = song?.hasVocal ?: false,
                hasInstrumental = song?.hasInstrumental ?: false,
                queueSize = queue.size,
                queueIndex = index,
                durationMs = p.duration.coerceAtLeast(0),
            )
        }
    }

    /** Пуска фоновата услуга, за да свири и с изгасен екран/слушалки. */
    private fun startService() {
        runCatching {
            val intent = Intent(context, PlaybackService::class.java)
            ContextCompat.startForegroundService(context, intent)
        }
    }

    fun toggle() {
        val p = player ?: return
        if (p.isPlaying) p.pause() else p.play()
    }

    fun seekTo(positionMs: Long) {
        player?.seekTo(positionMs.coerceAtLeast(0))
        _state.update { it.copy(positionMs = positionMs) }
    }

    fun next() {
        val p = player ?: return
        if (p.hasNextMediaItem()) {
            p.seekToNextMediaItem()
        } else if (p.mediaItemCount > 0) {
            p.seekTo(0, 0)
        }
    }

    fun previous() {
        val p = player ?: return
        if (p.currentPosition > 3000) {
            p.seekTo(0)
            return
        }
        if (p.hasPreviousMediaItem()) {
            p.seekToPreviousMediaItem()
        } else if (p.mediaItemCount > 0) {
            p.seekTo(p.mediaItemCount - 1, 0)
        }
    }

    /** Смени вокал ↔ инструментал за текущата песен, без да губи позицията. */
    fun switchPlayType(type: PlayType) {
        val p = player ?: return
        val index = p.currentMediaItemIndex
        val song = queue.getOrNull(index) ?: return
        if (song.playType == type) return
        val item = mediaItem(song, type) ?: return
        val position = p.currentPosition
        queue = queue.toMutableList().also { it[index] = song.withType(type) }
        p.replaceMediaItem(index, item)
        p.seekTo(index, position)
        syncFromPlayer()
    }

    fun stop() {
        player?.stop()
        player?.clearMediaItems()
        queue = emptyList()
        _state.value = PlayerState()
        ticker?.cancel()
    }

    private fun startTicker() {
        ticker?.cancel()
        ticker = scope.launch {
            while (true) {
                val p = player ?: break
                _state.update {
                    it.copy(
                        positionMs = p.currentPosition.coerceAtLeast(0),
                        durationMs = p.duration.coerceAtLeast(0),
                        isPlaying = p.isPlaying,
                    )
                }
                delay(500)
            }
        }
    }
}
