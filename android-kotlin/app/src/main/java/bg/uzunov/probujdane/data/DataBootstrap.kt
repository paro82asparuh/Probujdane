package bg.uzunov.probujdane.data

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.concurrent.atomic.AtomicBoolean

/** Фоново разопаковане на вградените в APK-то архиви при старт. */
object DataBootstrap {
    enum class Phase { Idle, Extracting, Ready }

    private val _phase = MutableStateFlow(Phase.Idle)
    val phase: StateFlow<Phase> = _phase.asStateFlow()
    private val started = AtomicBoolean(false)

    fun start(context: Context) {
        if (!started.compareAndSet(false, true)) return
        val app = context.applicationContext
        _phase.value = Phase.Extracting
        Thread({
            try {
                DataFiles.ensureBundledData(app)
            } catch (t: Throwable) {
                android.util.Log.e("Probujdane", "ensureBundledData failed", t)
            } finally {
                _phase.value = Phase.Ready
            }
        }, "data-bootstrap").start()
    }
}
