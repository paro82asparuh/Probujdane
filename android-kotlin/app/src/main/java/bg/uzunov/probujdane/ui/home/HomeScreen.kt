package bg.uzunov.probujdane.ui.home

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import bg.uzunov.probujdane.R
import bg.uzunov.probujdane.data.DataFiles
import bg.uzunov.probujdane.ui.common.HomeTile
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Начало — като `HomeView` в iOS: образът на Учителя и 6 плочки. */
@Composable
fun HomeScreen(
    onBesedi: () -> Unit,
    onBooks: () -> Unit,
    onMolitvi: () -> Unit,
    onFormuli: () -> Unit,
    onFavorites: () -> Unit,
    onNotes: () -> Unit,
    navigationBar: @Composable () -> Unit = {},
) {
    val context = LocalContext.current
    var hasData by remember { mutableStateOf(DataFiles.hasCore(context)) }
    LifecycleResumeEffect(Unit) {
        hasData = DataFiles.hasCore(context)
        onPauseOrDispose { }
    }

    val today = remember {
        runCatching {
            SimpleDateFormat("EEEE, d MMMM yyyy", Locale("bg", "BG")).format(Date())
        }.getOrDefault("")
    }

    ScreenScaffold(title = "Пробуждане", bottomBar = navigationBar) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState()),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(230.dp),
            ) {
                Image(
                    painter = painterResource(R.drawable.beinsadouno),
                    contentDescription = "Образът на Учителя Беинса Дуно",
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                )
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 14.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    "Словото, което буди душите",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                if (today.isNotBlank()) {
                    Text(
                        today,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                if (!hasData) {
                    Text(
                        "Няма намерени бази. Копирай .db файловете в папката на приложението или ги импортирай от Настройки.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.error,
                    )
                }

                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    HomeTile(
                        "Беседи",
                        "Словата на Учителя",
                        onBesedi,
                        modifier = Modifier.weight(1f),
                    )
                    HomeTile(
                        "Книги",
                        "Книги, библиотека, архиви",
                        onBooks,
                        modifier = Modifier.weight(1f),
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    HomeTile(
                        "Молитви",
                        "Молитви и формули",
                        onMolitvi,
                        modifier = Modifier.weight(1f),
                    )
                    HomeTile(
                        "Формули",
                        "Духовни формули",
                        onFormuli,
                        modifier = Modifier.weight(1f),
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    HomeTile(
                        "Любими",
                        "Беседи, песни, книги",
                        onFavorites,
                        modifier = Modifier.weight(1f),
                    )
                    HomeTile(
                        "Бележки",
                        "Твоите записки",
                        onNotes,
                        modifier = Modifier.weight(1f),
                    )
                }

                Text(
                    "Музика, търсене и настройки са в долните раздели.",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}
