package bg.uzunov.probujdane

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.lifecycle.lifecycleScope
import bg.uzunov.probujdane.data.PlayerController
import bg.uzunov.probujdane.data.DataBootstrap
import bg.uzunov.probujdane.data.SettingsRepository
import bg.uzunov.probujdane.data.SoundCloudController
import bg.uzunov.probujdane.ui.AppNav
import bg.uzunov.probujdane.ui.common.BookModeState
import bg.uzunov.probujdane.ui.theme.ProbujdaneTheme
import dagger.hilt.android.AndroidEntryPoint
import kotlinx.coroutines.launch
import javax.inject.Inject

@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    @Inject
    lateinit var playerController: PlayerController

    @Inject
    lateinit var soundCloudController: SoundCloudController

    @Inject
    lateinit var settings: SettingsRepository

    /** Настройка „Бутоните за звука прелистват страници“ (по подразбиране включена). */
    @Volatile
    private var bookVolumeKeys = true

    private val notificationPermission =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        DataBootstrap.start(applicationContext)
        askNotifications()
        lifecycleScope.launch {
            settings.bookVolumeKeys.collect { bookVolumeKeys = it }
        }
        setContent {
            ProbujdaneTheme {
                AppNav()
            }
        }
    }

    /**
     * Режим „Книга“: бутоните за звука обръщат страница (Volume Down = следваща,
     * Volume Up = предишна — както при повечето книги/четци) — но само когато на
     * екрана е отворена книга и в момента не се възпроизвежда музика/запис.
     * Иначе бутоните работят нормално (регулират звука).
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val code = event.keyCode
        val isVolume = code == KeyEvent.KEYCODE_VOLUME_UP || code == KeyEvent.KEYCODE_VOLUME_DOWN
        if (isVolume && bookVolumeKeys && BookModeState.canPage && !isAudioPlaying()) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                if (code == KeyEvent.KEYCODE_VOLUME_DOWN) BookModeState.next() else BookModeState.prev()
            }
            // Консумираме и отпускането, за да не прескочи системният диалог за звука.
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    /** Свири ли нещо в момента — ExoPlayer (песни) или SoundCloud панелът (записи). */
    private fun isAudioPlaying(): Boolean =
        playerController.state.value.isPlaying || soundCloudController.state.value.started

    /** Android 13+: без разрешение няма нотификация на плейъра и фоново свирене. */
    private fun askNotifications() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val granted = ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        if (!granted) notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
    }
}
