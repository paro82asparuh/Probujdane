package bg.uzunov.probujdane.ui.settings

import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import bg.uzunov.probujdane.data.ViewModes
import bg.uzunov.probujdane.ui.common.ScreenScaffold
import bg.uzunov.probujdane.ui.common.isWideScreen
import java.time.LocalDate

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    onBack: (() -> Unit)? = null,
    navigationBar: @Composable () -> Unit = {},
    viewModel: SettingsViewModel = hiltViewModel(),
) {
    val textSize by viewModel.textSize.collectAsStateWithLifecycle()
    val viewMode by viewModel.viewMode.collectAsStateWithLifecycle()
    val twoPage by viewModel.twoPage.collectAsStateWithLifecycle()
    val bookVolumeKeys by viewModel.bookVolumeKeys.collectAsStateWithLifecycle()
    val wide = isWideScreen()
    val dataSize by viewModel.dataSize.collectAsStateWithLifecycle()
    val backup by viewModel.backup.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current

    // Системният избор дава и „Запази на устройството“ (Downloads), и Google Drive / облак.
    val createBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/zip")
    ) { uri ->
        if (uri != null) viewModel.createBackup(uri)
    }
    val openBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) viewModel.prepareRestore(uri)
    }
    val suggestedName = remember { "probujdane-backup-${LocalDate.now()}.zip" }

    LaunchedEffect(backup.message) {
        val message = backup.message
        if (message != null) {
            Toast.makeText(context, message, Toast.LENGTH_LONG).show()
            viewModel.clearMessage()
        }
    }

    LifecycleResumeEffect(Unit) {
        viewModel.refresh()
        onPauseOrDispose { }
    }

    ScreenScaffold(
        title = "Настройки",
        onBack = onBack,
        bottomBar = navigationBar,
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState()),
        ) {
            // Текст
            Text(
                "Размер на текста",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
            )
            Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                Text("$textSize", style = MaterialTheme.typography.titleMedium)
                Slider(
                    value = textSize.toFloat(),
                    onValueChange = { viewModel.setTextSize(it.toInt()) },
                    valueRange = 14f..34f,
                    steps = 19,
                )
                Text("Пример", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(
                    "И ще познаете истината, и истината ще ви освободи.",
                    fontSize = textSize.sp,
                    modifier = Modifier.padding(vertical = 6.dp),
                )
            }
            HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp))

            // Четене
            Text(
                "Четене",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
            )
            Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                Text("Начин на четене", style = MaterialTheme.typography.titleSmall)
                Text(
                    if (viewMode == ViewModes.BOOK) "Страница по страница, като в книга"
                    else "Непрекъснат текст с вертикално превъртане",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                SingleChoiceSegmentedButtonRow(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 8.dp),
                ) {
                    SegmentedButton(
                        selected = viewMode != ViewModes.BOOK,
                        onClick = { viewModel.setViewMode(ViewModes.SCROLL) },
                        shape = SegmentedButtonDefaults.itemShape(index = 0, count = 2),
                    ) { Text("Превъртане") }
                    SegmentedButton(
                        selected = viewMode == ViewModes.BOOK,
                        onClick = { viewModel.setViewMode(ViewModes.BOOK) },
                        shape = SegmentedButtonDefaults.itemShape(index = 1, count = 2),
                    ) { Text("Книга") }
                }
            }
            if (wide) {
                ListItem(
                    headlineContent = { Text("Две страници една до друга") },
                    supportingContent = {
                        Text(
                            if (viewMode == ViewModes.BOOK) "Две страници на един екран (за таблет)"
                            else "Изберете „Книга“"
                        )
                    },
                    trailingContent = {
                        Switch(
                            checked = twoPage && viewMode == ViewModes.BOOK,
                            onCheckedChange = { viewModel.setTwoPage(it) },
                            enabled = viewMode == ViewModes.BOOK,
                        )
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable(enabled = viewMode == ViewModes.BOOK) {
                            viewModel.setTwoPage(!twoPage)
                        },
                )
            }
            ListItem(
                headlineContent = { Text("Бутоните за звука прелистват страници") },
                supportingContent = {
                    Text("В режим „Книга“ Volume Down/Up обръщат страница (надолу – следваща, нагоре – предишна), освен когато свири музика")
                },
                trailingContent = {
                    Switch(
                        checked = bookVolumeKeys,
                        onCheckedChange = { viewModel.setBookVolumeKeys(it) },
                    )
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { viewModel.setBookVolumeKeys(!bookVolumeKeys) },
            )
            HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp))

            // Данни
            Text(
                "Данни",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
            )
            ListItem(headlineContent = { Text("Заети") }, supportingContent = { Text(dataSize) })
            HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp))

            // Резервно копие
            Text(
                "Резервно копие",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
            )
            ListItem(
                headlineContent = { Text("Създай резервно копие") },
                supportingContent = {
                    Text("Любими, бележки, маркери, плейлисти и настройки — в един файл. Системният избор ви дава да го запазите на устройството (Downloads) или в Google Drive.")
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(enabled = !backup.busy) { createBackupLauncher.launch(suggestedName) },
            )
            ListItem(
                headlineContent = { Text("Възстанови от резервно копие") },
                supportingContent = { Text("Избери запазен файл probujdane-backup-….zip") },
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(enabled = !backup.busy) {
                        openBackupLauncher.launch(
                            arrayOf(
                                "application/zip",
                                "application/x-zip-compressed",
                                "application/octet-stream",
                                "*/*",
                            )
                        )
                    },
            )
            if (backup.busy) {
                Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) {
                    LinearProgressIndicator(modifier = Modifier.fillMaxWidth())
                    Text(
                        "Моля, изчакайте…",
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.padding(top = 6.dp),
                    )
                }
            }
            HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp))

            // За приложението
            Text(
                "За приложението",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
            )
            ListItem(
                headlineContent = { Text("Версия") },
                supportingContent = { Text(viewModel.appVersion.ifBlank { "—" }) },
            )
            ListItem(
                headlineContent = { Text("beinsadouno.org") },
                supportingContent = { Text("Официалният сайт") },
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { uriHandler.openUri("https://www.beinsadouno.org/") },
            )
            Text(
                "Това е Android приложението „Пробуждане“, създадено от брат Аспарух Григоров. Съдържа беседи, музика, молитви, формули, „Науката и възпитанието“ и „Завета на цветните лъчи на светлината“.",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            Text(
                "Благодарим на Бог за възможността да се докоснем до Словото Му. Благодарим на всички Светли същества, на Учителя ни и на всички братя и сестри, които съдействат то да достига до нас. Благодарим Ви!",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
        }
    }

    // Потвърждение преди възстановяване
    val pending = backup.pending
    if (pending != null) {
        AlertDialog(
            onDismissRequest = { viewModel.cancelRestore() },
            title = { Text("Възстановяване") },
            text = {
                Column {
                    Text("Това ще замести текущите данни и настройки. Да продължа ли?")
                    if (backup.pendingSummary.isNotBlank()) {
                        Text(
                            backup.pendingSummary,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(top = 10.dp),
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(
                    onClick = { viewModel.confirmRestore() },
                    enabled = !backup.busy,
                ) { Text("Да, възстанови") }
            },
            dismissButton = {
                TextButton(onClick = { viewModel.cancelRestore() }) { Text("Отказ") }
            },
        )
    }
}
