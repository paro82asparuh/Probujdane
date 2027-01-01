package bg.uzunov.probujdane.playback

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import bg.uzunov.probujdane.R
import bg.uzunov.probujdane.data.PlayerController
import dagger.hilt.android.AndroidEntryPoint
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import javax.inject.Inject

/**
 * Фоново възпроизвеждане: ExoPlayer + MediaSession (за слушалки, Bluetooth и Android Auto)
 * и медийна нотификация с Play/Pause.
 */
@AndroidEntryPoint
class PlaybackService : MediaSessionService() {

    @Inject
    lateinit var controller: PlayerController

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var watcher: Job? = null

    override fun onCreate() {
        super.onCreate()
        controller.attachSession(this)
        createChannel()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? =
        controller.session

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_TOGGLE) {
            controller.toggle()
        }
        if (intent?.action == ACTION_CLOSE) {
            controller.stop()
            stopSelf()
            return START_NOT_STICKY
        }
        val state = controller.state.value
        val notification = buildNotification(state.title, state.playType.title, state.isPlaying)
        if (notification != null) {
            runCatching { startForeground(NOTIFICATION_ID, notification) }
                .onFailure { notifyOnly(notification) }
        }
        watch()
        return START_STICKY
    }

    /** Обновява нотификацията при смяна на песента/състоянието. */
    private fun watch() {
        if (watcher != null) return
        watcher = scope.launch {
            controller.state.collectLatest { state ->
                val notification = buildNotification(state.title, state.playType.title, state.isPlaying)
                if (notification != null && state.songId >= 0) {
                    notifyOnly(notification)
                }
            }
        }
    }

    private fun notifyOnly(notification: Notification) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIFICATION_ID, notification)
    }

    private fun buildNotification(title: String, subtitle: String, playing: Boolean): Notification? {
        val session = controller.session ?: return null
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, bg.uzunov.probujdane.MainActivity::class.java),
            flags,
        )
        val toggleIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, PlaybackService::class.java).setAction(ACTION_TOGGLE),
            flags,
        )
        val closeIntent = PendingIntent.getService(
            this,
            2,
            Intent(this, PlaybackService::class.java).setAction(ACTION_CLOSE),
            flags,
        )

        val builder = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.probujdane_icon)
            .setContentTitle(title.ifBlank { "Пробуждане" })
            .setContentText(subtitle)
            .setContentIntent(contentIntent)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(playing)
            .setOnlyAlertOnce(true)
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(session.platformToken)
                    .setShowActionsInCompactView(0),
            )
        val body = this@PlaybackService
        if (playing) {
            builder.addAction(
                Notification.Action.Builder(
                    R.drawable.probujdane_icon,
                    "Пауза",
                    toggleIntent,
                ).build()
            )
        } else {
            builder.addAction(
                Notification.Action.Builder(
                    R.drawable.probujdane_icon,
                    "Пусни",
                    toggleIntent,
                ).build()
            )
        }
        builder.addAction(
            Notification.Action.Builder(
                R.drawable.probujdane_icon,
                "Спри",
                closeIntent,
            ).build()
        )
        return builder.build()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Плейър",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Управление на песните"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = controller.playerOrNull()
        if (player == null || !player.playWhenReady || player.mediaItemCount == 0) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        watcher?.cancel()
        watcher = null
        scope.cancel()
        controller.releaseSession()
        super.onDestroy()
    }

    companion object {
        const val CHANNEL_ID = "playback"
        const val NOTIFICATION_ID = 4201
        const val ACTION_TOGGLE = "bg.uzunov.probujdane.action.TOGGLE"
        const val ACTION_CLOSE = "bg.uzunov.probujdane.action.CLOSE"
    }
}
