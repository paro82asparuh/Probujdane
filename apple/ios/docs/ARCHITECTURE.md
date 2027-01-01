# Архитектура на iOS порта

Цел: 1:1 функционалност с Android приложението „Пробуждане“ (виж `RESEARCH.md`), с
нативен SwiftUI изглед и без външни зависимости (само системни frameworks).

## Принципи

- **Офлайн първо.** Всичко живее локално; мрежа се ползва само за първоначално сваляне на
  `besedi_sqlite.zip`.
- **Без зависимости.** `SQLite3` (system), `Compression` (inflate), `AVFoundation` (mp3),
  `SwiftUI`. Няма SPM пакети — по-лесно ревю и по-малко чупливост.
- **Четящи заявки.** Всички бази са read-only; единствената пишеща база е
  `playlists_sqlite.db` (потребителски плейлисти) и `UserDefaults` за настройки.
- **Тънък слой данни.** Всеки източник има `…Store` клас с методи, които връщат Swift
  структури; изгледите не виждат SQL.
- **Тежки заявки извън главния thread.** FTS `MATCH` върху 341 MB може да отнеме стотици
  милисекунди; заявките минават през `DispatchQueue` и резултатът се връща на `@MainActor`.

## Структура

```
Probujdane-iOSPort/
├── project.yml                  # XcodeGen: app target "Probujdane" (iOS 17+)
├── Scripts/
│   ├── generate.sh              # xcodegen generate
│   └── build-simulator.sh       # xcodebuild за симулатор, без подпис
├── docs/                        # RESEARCH / DATA-MODEL / ARCHITECTURE / PORT-PLAN
└── Sources/Probujdane/
    ├── ProbujdaneApp.swift      # @main; инжектира AppEnvironment
    ├── Info.plist
    ├── Assets.xcassets/
    ├── Models/
    │   ├── SQLiteDB.swift       # тънка обвивка над sqlite3 (read-only + write)
    │   ├── ZipExtractor.swift   # EOCD → central directory → inflate (Compression)
    │   ├── DataStore.swift      # местоположение, download, extract, check
    │   ├── Records.swift        # BesedaSummary, Beseda, Song, BookLine, ZavetLine…
    │   ├── BesediStore.swift    # типове, списък, беседа, FTS търсене + offsets
    │   ├── MusicStore.swift     # песни, паневритмия, плейлист заявки
    │   ├── BookStore.swift      # Наука, Завет, Молитви, Формули
    │   ├── PlaylistStore.swift  # CRUD за потребителски плейлисти
    │   ├── Settings.swift       # AppSettings (textSize) през UserDefaults
    │   └── AudioPlayer.swift    # AVAudioPlayer + опашка (плейлист)
    └── Views/
        ├── ContentView.swift    # TabView/корен: меню + търсене
        ├── HomeView.swift       # 8 бутона като Android главното меню
        ├── DownloadView.swift   # първи старт / обновяване на данни
        ├── BesediMenuView.swift # типове
        ├── BesediListView.swift # списък по дата + филтри година
        ├── BesedaView.swift     # текст + картинки + локално търсене + варианти
        ├── SearchView.swift     # как + къде + резултати с маркери
        ├── MusicView.swift      # меню музика, песни, паневритмия, плейлисти
        ├── PlayerBar.swift      # мини плейър (Now Playing / напред-назад)
        ├── SimpleReaderView.swift # Молитви и Формули списък → текст
        ├── SettingsView.swift   # размер на текста, данни, инфо
        ├── BookMenuView.swift   # меню „Книги“
        ├── NaukaView.swift      # Науката и възпитанието (съдържание + четец)
        ├── ZavetView.swift      # Завета на цветните лъчи (глави + четец, 3 колони)
        └── NotificationPlaceholderView.swift
```

## Екранна карта (SwiftUI)

```
ContentView (TabView: Начало · Търсене · Музика · Настройки)
└── Начало (HomeView) — 6 бутона + Notifications + Options като Android:
      Книги → BookMenu → [Наука | Завет]
      Беседи → BesediMenu → BesediList → Beseda
      Молитви → SimpleReader(.molitvi) → Molitva
      Формули → SimpleReader(.formuli) → Formula
      Музика → MusicMenu → Songs / Panevritmia / Instrumental / Playlists → Player
      Notifications → NotificationPlaceholderView („още не е готово“)
      Options → SettingsView
      Search → SearchView
```

Навигацията е `NavigationStack` с `NavigationPath` (`Destination` enum) — така един и същ
път отговаря на Android `startActivity` веригата, а на macOS порта се сменя коренът.

## Слоят данни

`DataStore` (ObservableObject):

- `state`: `.missing` / `.downloading(Double)` / `.extracting(Double)` / `.ready` / `.failed(String)`
- `downloadAndExtract()` — `URLSession.bytes(for:)` → temp файл, после `ZipExtractor.extract`
- `files`: `DataFiles` enum с URL-и за всяка база/папка
- `dataDirectory` = `Application Support/Probujdane/`
- всички DB файлове се отварят с `sqlite3_open_v2(..., SQLITE_OPEN_READONLY)`

`SQLiteDB`:

```swift
final class SQLiteDB: @unchecked Sendable {
    init(path: String, readOnly: Bool) throws
    func query(_ sql: String, _ params: [Any] = []) -> [SQLiteRow]
    func scalar(_ sql: String, _ params: [Any] = []) -> Int
    func exec(_ sql: String)
}
```

Вътрешен `DispatchQueue(label: "…sqlite", attributes: .concurrent)` с `NSRecursiveLock` —
един handles се ползва и от фоновите заявки, и от главния екран.

## Търсене

`BesediStore.search(query:mode:)`:

1. `mode` = `.everyWord` (нищо), `.exactPhrase` (`"…"`), `.near` (` NEAR/300 `), `.fts` (суров
   низ), `.wholeWord` (всички източници).
2. Заявката е със `offsets(table1)`; резултатите се разгъват:
   ```sql
   SELECT offsets(table1) AS offs, Link, Variant, Name, Day_of_Month, Month_, Year_,
          Number_of_Images, Text1, Image1, Text2, Image2, …
   FROM table1 WHERE table1 MATCH ? ORDER BY CAST(length(offs) AS int) DESC LIMIT 50
   ```
   вторият `SELECT` за пълния текст на беседата при отваряне.
3. `BesediStore` декодира `offsets` до `[Match(column:Int, term:Int, byteOffset:Int, byteLength:Int)]`.
4. `SearchHit` носи: тип (беседа/книга/молитва/формула/песен), заглавие, дата, контекст
   (с `AttributedString` с маркирани диапазони), `scrollColumn`, `scrollCharIndex`,
   `besedaRef` (Link+Variant).
5. `SearchView` показва резултатите; при отваряне `BesedaView` получава `initialMatches`
   (списък `TextMatch(column,start,end)`) и маркира всички попадения, скролва до първото,
   с „напред/назад“.

`AttributedString` маркиране: байтови → `String.Index` конверсия през `utf8.index`.

## Четец на беседи

`BesedaView`:

- `Variant` превключвател (ако има два варианта за `Link` + дата).
- Секции: `Text1`, после за всяка картинка: `ImageN` (чертае се от `besedi_pictures/` с
  преобразуваното име) + `TextN+1`.
- Текстът е `Text(AttributedString)` в `ScrollViewReader`; първият ред с отстъп (в
  SwiftUI — `.textSelection(.enabled)` + `Text` с leading padding на първия параграф или
  просто `.multilineTextAlignment(.leading)` и indent чрез `NSParagraphStyle` в
  `AttributedString` — виж кода за `paragraphStyle`).
- Локално търсене: поле в бутон-меню; `BesediStore.search(inBeseda:…)` връща попадения в
  колоните и маркерите.
- „Линк към beinsa.bg“ → `Link` в `SFSafariViewController`/`UIApplication.open` (по избор).

## Музика

- `AudioPlayer` (ObservableObject): `AVAudioPlayer`, опашка `[Song]`, `currentIndex`,
  `play(song:mode)`, `next()`, `previous()`, `seek`, `isPlaying`.
- `NowPlayingInfoCenter` / remote commands за заключен екран.
- Режими: `vocal` (1), `instrumental` (2), `vocalOnly` (3).
- Песен без вокал: копчето „Слушай вокал“ е неактивно (както в Android).
- Плейлисти: `PlaylistStore` чете `playlists_sqlite.db`; вградени 1/2 са като константни
  плейлисти в кода (генерират се при първо стартиране, както на Android).
- Сваляне на отделна песен не е нужно (файловете са в архива), но UI оставя бутон „Свали…“,
  който става активен само ако файлът липсва (възможност за бъдеще).

## Данни и първи старт

`DownloadView` е корен, докато `DataStore.state != .ready`:

- обяснение (422 MB еднократно), бутон „Свали данните“, прогрес с MB, прогрес на
  разопаковане, грешка + „Опитай пак“.
- след успех — `ContentView`.

Проверка за валидност: `besedi_sqlite.db` съществува и `PRAGMA quick_check` върне `ok`
(не `integrity_check` — 341 MB отнема секунди).

## Разлики iOS vs Android (съзнателни)

| Android | iOS |
|---|---|
| `MediaPlayer` в `MusicService` | `AVAudioPlayer` в `AudioPlayer` + Now Playing |
| `SharedPreferences` | `UserDefaults` (`AppSettings`) |
| `getExternalFilesDir()` | `Application Support/Probujdane/` (excluded from backup) |
| `ZipInputStream` | `ZipExtractor` (Compression framework, streaming) |
| `Spinner` | `Picker` / `Menu` |
| `JustifiedTextView` | `Text` + `NSParagraphStyle` (justification) |
| Play Store update check | изключено (`checkAppUpdate` не се пренася) |
| Notifications = placeholder | също placeholder (еднакво поведение) |

## Тестване и валидация (когато има Mac с Xcode)

1. `./Scripts/generate.sh` → `Probujdane.xcodeproj`.
2. `./Scripts/build-simulator.sh` → билд за iOS Simulator.
3. Ръчни тестове: първи старт без данни; сваляне (в симулатор може да се подаде локален
   файл през `Settings → Import data` — виж `DataStore.importLocalArchive`); отваряне на
   беседа с 0/2 картинки; търсене „всяка дума“ / „точна фраза“ / „в близост“ / „цялото
   слово“; вариант 2; локално търсене; музика вокал/инструментал/плейлист; Завет цветове;
   Наука йерархия; размер на текст.
4. Unit тестове (по избор): `ZipExtractorTests` (малък zip), `OffsetsParseTests`
   (готов `offsets()` низ от реалната база), `PlaylistSongParseTests`.

## Известни рискове

- **Размер**: 691 MB разопаковани + 422 MB zip временно = ~1.1 GB по време на първия старт.
  Затова `ZipExtractor` пише директно и трие zip-а след успех; при ниско място — ясна грешка.
- **FTS4 offsets**: байтови отмествания в UTF-8; грешно боравене дава маркери на грешно
  място при кирилица. Тества се с реални резултати.
- **App Store преглед**: приложението е четец на публично достъпни текстове; данните се
  свалят от Dropbox — за App Store е по-добре да се хостват на собствен домейн/CloudKit
  (виж `PORT-PLAN.md`, фаза 4).
- **SwiftUI текст с 300 KB**: `Text(AttributedString)` за много дълга беседа може да е бавно;
  ако е нужно — `UITextView` (`UIViewRepresentable`) за беседата.
