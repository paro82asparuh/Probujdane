# Котлин версия — предложения и пътна карта

_Обновено: 2026-12-26 · заедно с първия срез (комит `10e2e78`)_

Тук е записано какво предлагам за новата Android версия (Kotlin + Compose), подредено по
приоритет. Отметнатото с ✅ вече е в кода.

## Вече в кода ✅

- Compose + Material 3, **dynamic color** (Material You), **edge-to-edge** (`enableEdgeToEdge`)
- **MVVM**: `ViewModel` + `StateFlow` + `UiState` data класове
- **Hilt** (DI), **Navigation Compose** с type-safe `@Serializable` routes
- **Room** за любими/бележки/маркери (същите колони като Apple/Linux)
- **Paging 3** за списъците (PagingSource върху SQLite, `LIMIT/OFFSET`)
- **DataStore** за настройките (размер на текста)
- FTS4 търсене с `offsets()` + откъси; 5 режима
- Импорт на `.db` файловете през **SAF** (`OpenDocumentTree`)
- `SelectionContainer` + `SelectableText` за копиране на текст
- Версии в `gradle/libs.versions.toml`, Gradle KTS

## Следващи стъпки (по приоритет)

### 1. Функционална пълнота спрямо Java/Apple/Linux
- Картинки към беседите (`besedi_pictures/` или от `besedi_sqlite.zip`) + **Coil**
- **Музика**: `music_sqlite.db` (149 песни + 21 паневритмия), **Media3 / ExoPlayer** +
  `MediaSessionService` (фон, слушалки, Android Auto)
- **SoundCloud** widget в lifecycle-aware WebView + мини-плейър през MediaSession/нотификация
- **Книги**: Науката (глави с нива), Завета (три колони), Библията на Учителя (TOC 66 книги)
- **Библиотека**: 4 колекции от `beinsabg_extra.db` (Свещени думи, Ноти, Библия, Стар правопис)
  + PDF ноти (`beinsabg_extra_media/`)
- **Бележки** (NoteEditScreen) и **маркери** (текстови отметки с цвят) — схемата в Room е готова
- Търсене в рамките на една беседа; SoundCloud записи към беседа (има ги в `ExtraRepository`)

### 2. Споделен код с desktop — **Compose Multiplatform**
- Изваждане на `:core:data` като чист Kotlin модул (SQLite четци, модели, FTS) и desktop
  приложение със същия Compose UI.
- Така Linux/Windows портовете (сега C#/Avalonia) може да минат към един и същ код — по-малко
  дублиране, еднакви поправки.

### 3. Скорост и качество
- **Baseline Profile** + Macrobenchmark (старт, скрол на 1925 беседи, търсене)
- **Модуляризация** по-късно: `:core:data`, `:core:design`, `:feature:besedi`, `:feature:music`
- **Compose UI тестове** + **Gradle Managed Devices** (регресии на бавни устройства)
- Индекси/проверка на SQLite заявките: `Variant`, `Type_1..4`, `Link+дата` (FTS4 не позволява
  индекси — мерим и при нужда кешираме списъци в Room)
- **KSP вместо kapt**: при KSP 2.1.20 + Room 2.7.1 + Hilt 2.56.2 има NPE в
  `ResolverImpl.resolveJavaType`; с по-нов Kotlin/KSP (2.2.x) вероятно се връща KSP —
  по-бързи билдове.
- `String` заявки и `Locale`-безопасно форматиране на дати; тестове за `Fts.snippet`

### 4. Потребителски удобства
- **Widget „Беседа на деня“** (Glance) + нотификация с цитат
- **Predictive back**, анимации при навигация
- **Adaptive layouts** за таблети (`WindowSizeClass`, двупанелен изглед: списък + четец)
- Търсене с **история** на заявките и „скорошни търсения“
- Любими с групи и преименуване; подредба по дата/заглавие
- Експорт/внос на потребителските данни като **JSON** (пренос между Android/iOS/Linux)
- Споделяне на беседа като текст/файл (`ACTION_SEND`)
- Тъмна тема + Material You (вече автоматично), размер на шрифта (вече в настройките)
- Достъпност: `contentDescription` навсякъде, TalkBack, динамичен размер на текста

### 5. Доставка на данните
- **Първи старт**: `WorkManager` downloader на архива (както Java версията, 412 MB) +
  проверка **sha256** + защита срещу zip-bomb; докато тече — прогрес нотификация.
- Алтернатива: **Play Asset Delivery** (asset packs) за големите бази.
- Импорт от старата Java версия: SAF избор на папка (вече ✅) — плюс подсказка как да се
  копират файловете от `Android/data/com.grigorov…/files/` (на Android 11+ друго приложение
  няма достъп до тази папка).

### 6. Издаване
- Release конфигурация: signing config, R8/minify, `Bundle` за Play
- Play Billing не е нужен (приложението е безплатно)
- `versionName` схема: `2.x-kotlin-N`, `applicationId` **`bg.uzunov.probujdane`**
- CI/скрипт за билд на iMac (виж README) — може и автоматичен нощен билд с артефакт

## Известни ограничения на първия срез

- Без картинки към беседите (има ги в базата като имена, липсва показване)
- Без музика/книги/библиотека (има ги в Java версията; идват в следващите стъпки)
- `beinsabg_extra.db` НЕ е в стария Android пакет — трябва да се добави ръчно (или с
  downloader-а) в `Android/data/bg.uzunov.probujdane/files/`, за да работи стар правопис
- Тествано на Mi Pad 6 (Android 14): Начало, Беседи → Неделни (1925) → четец, любими, търсене
