# android-kotlin — състояние (26.12.2026)

## 01.01.2027 — v2.0-kotlin-8-backup (резервно копие, по-чисти настройки, поредица на беседата)

- Настройки: премахнати са редът „Импорт на данни“ и секцията „Музика“ („Свали всички
  песни“, прогресът и „Отказ“). `MusicDownloadManager` и `ImportScreen` остават в кода,
  но не се показват в Настройки.
- Нова секция „Резервно копие“ в Настройки:
  - „Създай резервно копие“ → SAF `ACTION_CREATE_DOCUMENT` (application/zip,
    `probujdane-backup-ГГГГ-ММ-ДД.zip`) — системният избор дава Downloads или Google Drive.
    Zip съдържа `manifest.json` (формат/версия/дата/бройки), `data.json` (любими, бележки,
    маркери, плейлисти, настройки) и сурови копия `files/userdata_sqlite.db`,
    `files/playlists_sqlite.db`, `files/datastore/settings.preferences_pb`.
  - „Възстанови от резервно копие“ → SAF `ACTION_OPEN_DOCUMENT` → проверка (магически
    `format: probujdane-backup`, версия, валиден JSON) → диалог „Това ще замести текущите
    данни и настройки. Да продължа ли?“ → възстановява през DAO/PlaylistRepository/
    SettingsRepository → toast „Готово. Данните са възстановени.“
  - След успех: toast „Готово. Размер на копието: X.XX МБ“.
  - Нов `data/BackupManager.kt`; `UserDao` + clear/all/insert за favorites/notes/highlights;
    `SettingsRepository.snapshot()/restoreSnapshot()`; `PlaylistRepository.replaceAll()`.
- Беседа: `BesedaDetail.series` — първата непразна от `Type_1..Type_4` (напр. „Неделни
  беседи“), показвана под датата в „Превъртане“ (хедъра) и в „Книга“ (ред под датата).
  `Link` (оригиналът в beinsa.bg) е добавен като линк „Оригинал в beinsa.bg“ в края на
  беседата в двата режима. Филтрирането по `Type_1..Type_4` е непроменено.
- versionCode 8 / versionName 2.0-kotlin-8-backup; APK 1 378 678 393 B (debug).

## 01.01.2027 — v2.0-kotlin-7-book-turn (обръщане на бутоните, 3D прелистване, подпис)

- Бутоните за звука в режим „Книга“ са обърнати: **Volume Down → следваща страница**,
  **Volume Up → предишна**; при свирещо аудио/музика пак не прелистват (MainActivity).
- Прелистване с 3D ефект: `Modifier.bookPageTurn(pagerState, pageIndex)` в BookReader.kt —
  page curl завъртане (rotationY, transformOrigin по ръба, cameraDistance) + градиентна
  сянка по ръба, жива при плъзгане и при анимирано прелистване (380 ms, FastOutSlowInEasing);
  важи и при две страници (two_page).
- Отстояния: горен отстъп на страницата 22dp (текстът не е залепен за ръба); по-голям
  spacingAfterDp след заглавие/дата (BesedaScreen, BooksScreens, LibraryScreens).
- Подпис в края на беседата (режим „Книга“): „Изнесена в София, 29 март 1914 г.“
  (без място → „Изнесена на 29 март 1914 г.“), caption курсив/сив, центриран;
  `BesedaSummary.fullDateText` + пълни имена на месеците.
- versionCode 7 / versionName 2.0-kotlin-7-book-turn.

## 31.12.2026 22:30 — поправка: липсващи таблици в beinsabg_extra.db (грешка „no such table: beseda_alt“)

- Грешката при „локална база в APK-то“: вграденият `beinsabg_extra.zip` беше от 25.12 и
  `beinsabg_extra.db` нямаше `beseda_alt`, `bible_toc`, `beseda_audio` → `starSourceId()`
  хвърляше SQLITE_ERROR и екранът казваше „Беседата не е намерена в базата.“
- Нов `beinsabg_extra.zip` от актуалния експорт (`BeinsaBG/data/exports/beinsabg_extra.db`
  26.12: beseda_alt 1812, bible_toc 66, beseda_audio 1906 + медия) — 289 853 884 B;
  подменен във всички Resources/ (android assets, apple ios/macos, iOSPort, macOSPort).
- `EXTRA_VERSION = 2026-12-31.2` (DataFiles.kt / DataBootstrap.cs) → при вече инсталирано
  приложение extra-та се разопакова наново автоматично.
- versionCode 4 / versionName 2.0-kotlin-4; APK 1 378 563 697 B; Drive
  `Probujdane-Android/release/v5_2026-12-31_2230_kotlin-4-fixed-extra-db/`.
- Linux и Windows дистрибуциите — също обновени (v2 с поправения extra) и качени.


## 31.12.2026 — вградени данни в APK (v2.0-kotlin-3)

- `app/src/main/assets/besedi_sqlite.zip` (1.06 GB) + `beinsabg_extra.zip` (292 MB) —
  същите архиви като в iOS Resources.
- `DataFiles.ensureBundledData(context)`: ако няма бази (или версията на маркера
  `besedi_sqlite.version` / `beinsabg_extra.version` е друга) → разопакова asset-а в `dataDir`
  (ZipInputStream, със защита срещу zip-slip; версии 2026-12-31.1).
- `DataBootstrap` (StateFlow Idle/Extracting/Ready) — стартира се в `MainActivity.onCreate`;
  `AppNav` показва „Подготвяне на данните…“ докато трае.
- `build.gradle.kts`: `androidResources { noCompress += listOf("zip") }` (иначе
  compressDebugAssets гърми с Java heap space), versionCode 3, versionName 2.0-kotlin-3.
- APK: 1 380 506 005 B (`app/build/outputs/apk/debug/app-debug.apk`); качен в Drive
  `Probujdane-Android/release/v4_2026-12-31_1945_kotlin-3-with-all-data-apk/`.
- Ръчният импорт (SAF) остава в Настройки → Импорт.


Порт на функциите от iOS/macOS версията (`apple/ios`, `apple/macos`) към
Kotlin + Jetpack Compose приложението (`bg.uzunov.probujdane`).

## Направено и проверено на устройство (Mi Pad 6, Android 14)

| Екран | Какво има | Проверка |
|---|---|---|
| Начало | плочки: Беседи, Търсене, Великата майка, Книги, Музика, Библиотека, Любими, Бележки и маркери, Настройки, Импорт | ✅ |
| Беседи | 12 типа (Основни + Други), списък с Paging 3, „Великата майка“ (7 беседи по id от линка) | ✅ 120 от 1025 неделни |
| Четец на беседа | блокове текст, **картинки** (`besedi_pictures`), стар правопис ↔ нова редакция, бележка (✎), любими (сърце), SoundCloud записи, **дълго натискане → маркер с цвят + бележка**, копиране | ✅ („Образуване на един клас“: фиг. 4, 6 цвята, бележка „Test“) |
| Търсене | 7 източника (Беседи, Молитви, Формули, Науката, Завета, Песни, Библиотека) × 5 режима (Всяка дума, Точна фраза, Думи в близост, Цялото слово, FTS заявка), откъси с отмествания от `offsets()` | ✅ (1914 в Беседи → 50 попадения; Aum в Песни → 2) |
| Книги | Науката (68 глави, йерархично съдържание), Завета (13 глави, 8 цвята, 3 колони), Молитви (68), Формули (88) | ✅ |
| Музика | 170 записа, филтър, „Всички / Песни / Паневритмия / Плейлисти“, паневритмия 21 | ✅ |
| Плейър | ExoPlayer, Вокал / Инструментал, прогрес, ноти PDF (FileProvider), текст, любими, добавяне в плейлист, **фонова нотификация** (MediaSession + MediaStyle), свири с изгасен екран/слушалки/Bluetooth | ✅ (0:20 / 2:22, нотификация 4201, `isForeground=true`) |
| Плейлист | списък песни с тип, премахване, отваряне | ✅ |
| Мини плейър | лента в дъното (прогрес, заглавие, Пауза/Пусни, Спри), скрита на екрана на плейъра | ✅ |
| Библиотека | 4 колекции (Свещени думи 46, Ноти 180, Библията на Учителя 1112, Стар правопис 1869) + Съдържание на Библията (66 книги по раздели) | ✅ |
| Четец на библиотека | заглавие, подзаглавие, текст (101 хил. знака чете), медия | ✅ |
| Любими | беседи, песни, молитви/формули, библиотека, „Бележки и маркери“ | ✅ |
| Бележки и маркери | два таба: бележки (текст) и маркери (цитат, цвят, бележка), изтриване | ✅ (1 + 1) |
| Настройки | размер на текста (DataStore) | ✅ |
| Импорт | SAF избор на папка с `.db` файловете (аналог на `DownloadView` в iOS) | ✅ |

## Ново — 26.12.2026 (вечерта): SoundCloud, PDF ноти, паритет по менюта

| Какво | Бележки |
|---|---|
| **SoundCloud плейър вътре в приложението** | `data/SoundCloudController.kt` + `ui/soundcloud/SoundCloudHost.kt`: WebView с официалния widget (`w.soundcloud.com/player/`), показва се в дъното на екрана като overlay (като `SoundCloudHost` в iOS). Пуска се сам (натискаме `button.playButton` през JS, защото WebView не спазва `auto_play`), свива се до лента (WebView остава в дървото с височина 1dp → музиката не спира), затваря се с ✕. |
| **Поправка на височината на widget-а** | В WebView процентните височини се разрешават на 0 → плеърът беше черен/празен. Затова `onPageFinished` + `OnLayoutChangeListener` вкарват `html/body/#widget { height: Npx !important }`. |
| **PDF четец за нотите** | `ui/pdf/PdfPageView.kt` (страници една под друга в плейъра и в библиотеката), `ui/pdf/PdfScreen.kt` (цял екран, `HorizontalPager`, pinch-zoom/pan, „1 / 1“), `ui/pdf/PrintPdf.kt` (системен печат). В плейъра: бутони „Ноти на цял екран“ и „Печат на нотите“ (като `NotesPDFPanel` в iOS). |
| **Долна лента с разделите** | Видима и на под-екраните (като `TabView` в iOS); помни последния раздел. SoundCloud лентата покрива разделите, когато е свита (като iOS). |
| **Търсене в беседата** | Поле „Търсене в беседата“ (от 2 знака), „N от M“, стрелки ↑/↓ — прескачат до съответния блок (LazyColumn). |
| **Отвори в браузър** | Икона в лентата на беседата (`summary.link`). |
| **Менюта 1:1 с iOS** | Начало (6 плочки + образ), Беседи (Основни/Поредици/Други), Книги, Читатели, Музика (Песни/Паневритмия/Плейлисти, „само ноти“ секция, „Нов плейлист“), Настройки, Любими, Бележки. |

## Липси спрямо iOS/macOS (за следващ етап)

- Мини плейър: няма ⏮/⏭ и опашка (има само текуща песен).
- Android Auto: само MediaSession (без browse дърво/списъци).
- Маркерите са на ниво абзац (iOS маркира от първата до последната докосната дума).
- Търсенето в беседата не оцветява попадението (само прескача до блока).
- Бележките не се редактират (само добавяне и изтриване).
- Четец на библиотека: няма бутон „Съдържание“ вътре в екрана (има го от менюто на Библиотеката).
- Песни без локален файл свирят по Dropbox линк — няма индикатор „свалено/онлайн“.

## Технически бележки

- Данните (`.db`, `Pesni/`, `Panevritmia/`, `besedi_pictures/`) живеят в
  `/sdcard/Android/data/bg.uzunov.probujdane/files/` (`DataFiles.dataDir`).
  При преминаване от старата Java версия се копират от
  `/sdcard/Android/data/com.grigorov.iv.asparuh.probujdane/files/`.
- `MediaSessionService` сам по себе си не вдига нотификация, когато никой
  `MediaController` не се е свързал → PlaybackService пуска собствена
  `Notification.MediaStyle` (канал `playback`, id 4201) и `startForeground`
  при `onStartCommand`. Затова услугата се стартира **преди** `prepare()`.
- Android 13+: без `POST_NOTIFICATIONS` нотификацията не се показва →
  `MainActivity` пита при старт.
- Кирилица не може да се въведе с `adb shell input text` — за проверка на
  търсенето се ползва латинска дума в източник „Песни“ (напр. `Aum`) или
  цифра (`1914`) в „Беседи“.
