package bg.uzunov.probujdane.ui.common

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix

/**
 * Инверсия бяло ↔ черно за нощен режим.
 *
 * PDF страниците и картинките (сканирани страници, ноти, снимки на беседи) са с
 * бял фон и черно мастило. В тъмна тема това е бял екран в очите, затова когато
 * системният нощен режим е включен, цветовете се обръщат: фонът става черен, а
 * текстът/нотите — бели.
 */
private val invertMatrix = ColorMatrix(
    floatArrayOf(
        -1f, 0f, 0f, 0f, 255f,
        0f, -1f, 0f, 0f, 255f,
        0f, 0f, -1f, 0f, 255f,
        0f, 0f, 0f, 1f, 0f,
    ),
)

/** ColorFilter за картинки и PDF: инверсия само когато е включен нощен режим. */
@Composable
fun nightInvertFilter(): ColorFilter? =
    if (isSystemInDarkTheme()) ColorFilter.colorMatrix(invertMatrix) else null
