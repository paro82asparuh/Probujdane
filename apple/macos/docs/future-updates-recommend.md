# Пробуждане — ревизия на кода и препоръки за бъдещи версии

**Дата:** 2026-12-22 · **Обхват:** `Probujdane-iOSPort` + `Probujdane-macOSPort` (v1.12, build 16)
**Статус:** анализ и препоръки — по кода на приложенията нищо не е променяно.

---

## 0. Обхват и цифри

- 31 Swift файла / ~5 470 реда на проект (~10 930 реда общо); двата проекта са почти идентични (разлика ~13 реда).
- Вградена база: `besedi_sqlite.zip` 1.06 GB (1.30 GB разопаковани; 3011 файла: 6 SQLite бази, 2698 картини, 303 mp3).
- Заета площ на устройство: app ~1.0 GB (zip) + разопаковани ~1.3 GB в `Application Support` ≈ **2.3–2.4 GB**.
- Минимум: iOS 17.0 / macOS 14.0; bundle id: `bg.uzunov.probujdane.ios` / `.macos`.
- Прегледани: модели (SQLiteDB, ZipExtractor, DataStore, BesediStore, BookStore, MusicStore, PlaylistStore, AudioPlayer, MusicDownloadManager, Settings, Records, TextMarkup, AppEnvironment), всички изгледи, `Info.plist`, `project.yml`, скриптове, QARoute.

Оценки: **S** ≈ до 1 ден · **M** ≈ 2–5 дни · **L** ≈ 1–3 седмици. Приоритет: **P0** (трябва скоро) · **P1** (важно) · **P2** (пожелателно).

---

## 1. Топ приоритети (ако се прави малко)

| # | Тема | Защо | Приоритет / усилие |
|---|------|------|--------------------|
| 1 | Четене директно от bundle вместо разопаковане | спестява ~1.3 GB на устройство и първия старт (12–20 s) | P1 · M |
| 2 | Privacy manifest (`PrivacyInfo.xcprivacy`) | изискване на App Store за UserDefaults/disk space/file timestamp API | P0 · S |
| 3 | Дребни поправки (хардкодната версия, debounce race, PlaylistStore след reset, zip-bomb лимити) | коректност/сигурност | P0 · S |
| 4 | Тестове + CI + общ core package | два copy-paste проекта = риск от дрифт | P1 · M |
| 5 | VoiceOver/Dynamic Type + подобрени грешки при плейър | достъпност и по-малко „нищо не става“ | P1 · M |
| 6 | Developer ID + notarization (macOS) и Apple Developer Program/TestFlight (iOS) | за да го ползват хора извън твоите устройства | P1 · M |

---

## 2. Сигурност и поверителност

### 2.1 Какво вече е направено добре

- **SQL инжекции няма:** всички заявки минават през `sqlite3_bind_*` (`SQLiteDB.bind`); в SQL се вмъква само числов `limit`.
- **Read-only бази** за съдържанието (`SQLITE_OPEN_READONLY`); отделна writable база само за плейлисти.
- **Нишковост:** `SQLiteDB` е с `NSRecursiveLock` + `sqlite3_busy_timeout(5000)` — единична връзка, сериализирана.
- **ZipExtractor:** проверка за path traversal (абсолютни пътища, `..`, нормализиране на `\`), пропуска `__MACOSX`, валидира local header, граници на данните и `written == uncompressedSize`.
- **Мрежа:** ATS с `NSAllowsArbitraryLoads=false`; всички линкове са https (Dropbox).
- **QA кукичките** (`PD_QA_ROUTE`) са под `#if DEBUG` — в Release ги няма.
- **Без аналитика/тракери**; данните са само локални; `Application Support/Probujdane` е изключена от iCloud backup.
- **Оценка:** за офлайн приложение с публично съдържание базовата хигиена е добра.

### 2.2 Рискове и препоръки

- **S1 · P0 · S — Липсва `PrivacyInfo.xcprivacy`.** Приложението ползва „required reason“ API: `UserDefaults` (настройки), disk space (`volumeAvailableCapacityForImportantUsage`), file timestamp/attributes (`attributesOfItem`). Без манифест App Store може да върне submission. Добави:
  - `NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`
  - `NSPrivacyAccessedAPITypes`: `NSPrivacyAccessedAPICategoryUserDefaults` (CA92.1), `…DiskSpace` (CA92.1 / 85F4.1), `…FileTimestamp` (C617.1) — подбери точния reason код по документацията за всеки API.
- **S2 · P1 · S — `importLocalArchive` приема произволен zip → zip bomb / запълване на диска.** Сега единственият лимит е `checkDiskSpace` (1.8 GB). Добави: макс. брой entries (напр. 6000), макс. общ uncompressed (~2 GB), ratio guard (uncompressed/compressed ≤ ~20), изискване на очаквани имена/структура (6 бази + папки) **преди** запис, и изтриване на temp файла при грешка.
- **S3 · P1 · S — Няма проверка на целостта на свалените файлове.** Препоръка: `manifest.json` в bundle със sha256 за всички вградени/сваляни файлове; при импорт/сваляне — проверка. За линковете от базата: allowlist на хостове (`dl.dropboxusercontent.com`, `www.dropbox.com`) преди download, за да не може подменена база да накара приложението да тегли от произволен адрес.
- **S4 · P1 · S — `isDataPresent()` проверява само съществуване.** При прекъснато разопаковане/повреден файл може да приеме данните за готови. Добави маркер `.ready` (с версия/размер/хеш) след успешен extract и `PRAGMA quick_check` на базите при първо отваряне.
- **S5 · P1 · S — Плейлистите се губят при backup/смяна на телефон.** `playlists_sqlite.db` е в `Application Support/Probujdane`, която е excluded from backup. Мести потребителските данни (плейлисти, настройки за четене) в отделна backed-up папка или направи експорт/импорт (JSON) + iCloud sync.
- **S6 · P2 · S — `UIFileSharingEnabled` + `LSSupportsOpeningDocumentsInPlace` в iOS Info.plist**, но приложението не пише в `Documents`. Ако не се ползва за импорт от Files — махни ги; ако се ползва — остави и документирай.
- **S7 · P2 · S — `DEVELOPMENT_TEAM: "885U25PFXX"` в `project.yml`** (личен team). За публичен git repo: остави полето празно и опиши в README как се задава (или го извади в `Local.xcconfig`, който е gitignored).
- **S8 · P1 · S — `SQLiteDB.query/exec` гълтат грешки** (връщат `[]`/`false`). Добави `os.Logger` и брояч на грешки към `DataStore`/UI, за да не се диагностицира „нищо не се показва“ на сляпо.
- **S9 · P2 · S — FTS заявката отива сурова в `MATCH`** (`ftsExpression`: режими everyWord/wholeWord връщат `q` директно). Специални знаци (`"`, `*`, `-`, `OR`, `:`) дават FTS syntax error → тихо `[]`. За тези режими екранирай всеки термин (загради го с кавички); за режим `.fts` остави напредналия синтаксис (с подсказка в UI).
- **S10 · P1 · M — Personal Team подпис (7 дни).** За реален App Store/TestFlight: Apple Developer Program (99 USD/год.), App Store Connect, privacy manifest, App Privacy „Data Not Collected“ (ако няма аналитика), ревю на съдържанието/права.

---

## 3. Коректност — открити дребни бъгове

1. **`SettingsView.swift:201`** — `LabeledContent("Данни", value: "1.10 (12) формат")` е хардкоднато и вече не е вярно. Дръж константа във `DataStore` или показвай версията на вградения архив (manifest).
2. **`BesedaView.swift:199–209`** — debounce Task при писане в локалното търсене не проверява дали заявката е още актуална (за разлика от `SearchView`, който прави `query == q`). При бързо писане по-стар резултат може да презапише новия. Отмени предишния task или сравни q преди присвояване.
3. **`DataStore.removeAllData()` + `PlaylistStore`** — след изтриване на данните `PlaylistStore` държи отворен handle към изтрития файл и стария масив; запис може да „успее“ в unlinked файл. Преинициализирай store-а след reset (или премести плейлистите извън папката на данните — вж. S5).
4. **`PlaylistStore`** — резултатът от `exec` не се проверява; `seedDefaultsIfNeeded` не е в транзакция. Добави проверка на `exec` и `BEGIN/COMMIT`; реши дали `addSong` да пази дубликати (сега позволява).
5. **`DataStore.extract` / `importLocalArchive`** — при грешка temp zip и частични файлове остават; почисти в `catch`. Също `extract` презаписва файлове един по един — при прекъсване може да остане смес от стари/нови; маркерът от S4 решава това.
6. **`AudioPlayer`**:
   - Няма `AVAudioSession` interruption/route change наблюдение (обаждане, слушалки) → след прекъсване не се възстановява коректно. Добави `interruptionNotification` / `routeChangeNotification`.
   - `loadError` не се показва никъде в UI (нито PlayerBar, нито SongPlayerView) — при липсващ файл/неуспешно сваляне потребителят вижда само „нищо“. Покажи кратка грешка/тост.
   - `p.play()` връща Bool и се игнорира; `audioPlayerDidFinishPlaying` оставя `currentSong` зададен — при натискане на play след край може да не рестартира от нулата. Направи явно състояние „приключила“ (текущо време = 0, бутон play).
   - Липсва Now Playing artwork (портретът на Учителя) — лесна придобивка за lock screen/Control Center.
7. **`MusicDownloadManager`** — при вече вградена база е неизползван (0 липсващи); ако остане за бъдещи нови песни: retry/backoff при мрежова грешка, показване на грешката и извън Настройки; при фон iOS downloads на URLSession default спират — ползвай background session.
8. **`NaukaReaderView` / `ZavetReaderView`** — зареждат цялата колекция (68 / 615 реда) при всяко отваряне; ок за размера, но може да се кешира в `BookStore`.
9. **`SettingsView`** — низовете„1.10 (12) формат“ и fallback „1.10“ в `versionText` да са динамични (bundle info).

---

## 4. Оптимизации

### 4.1 Размер и първи старт (най-голям ефект)

- **Сега:** app 1.0 GB (zip) + разопаковани 1.3 GB в `Application Support` = ~2.3–2.4 GB, плюс 12–20 s при първи старт.
- **Вариант A (препоръчан) · P1 · M — четене директно от bundle.** SQLite базите са read-only → отварят се от `Bundle.main`; картините и mp3 се четат от bundle; в `Application Support` остават само плейлисти и бъдещи свалени файлове. Печелиш ~1.3 GB на устройство и изчезва разопаковането. Трейд-оф: при App Store ъпдейт се тегли целият app (виж 4.2).
- **Вариант B · P2 · L — Apple-hosted asset packs / ODR** (виж доклада за разпространение): по-малък bundle и по-бърз ъпдейт, но изисква App Store и (за Apple-hosted) iOS 26+/macOS 26+.
- **Вариант C · P2 · S — ако остане zip:** не дръж едновременно zip и разопаковано; при първи старт може да се премести/извлече и ползва само разопакованото (bundle-ът обаче пак тежи 1 GB).
- **P2 · S — компресия на изображенията** (19 MB, малък ефект) или на DB текста (вече се компресира добре в zip: 359→121 MB).

### 4.2 Производителност

- **`SongRow.hasLocalFile`** прави `FileManager.fileExists` при всеки render (×257 реда). Кеширай `Set<String>` с наличните файлове в `AppEnvironment`/`MusicDownloadManager` и обновявай при download.
- **Search ranking:** `ORDER BY length(offs) DESC` не е релевантност. Подреди по брой попадения, после по дата; дългосрочно миграция към FTS5 (bm25, snippet) при нов формат на базата.
- **Кеширай списъците:** `BesediStore.list(type:)` се вика при всяко отваряне на списък; типовете са 12 — можеш да пазиш резултата в памет или в `@State` нагоре.
- **`SettingsView.refreshSize()`** обхожда 3000 файла при всяко отваряне; кеширай (или обновявай само след download/extract).
- **Таймерът на плейъра** е 0.5 s — достатъчен; ако слайдерът изглежда накъсан, 0.25 s или CADisplayLink.
- **`ZipExtractor`** — ако остане разопаковане: паралелизиране по entry (сега 1.3 GB за ~12 s на M-серия — приемливо; на Intel повече).
- **FTS заявки:** за тежки заявки обмисли втори read-only connection или `sqlite3_prepare` кеш; сега е един connection с lock (FTS върху 357 MB може да блокира други заявки за стотици ms).

### 4.3 Батерия и мрежа

- С вградената база трафикът е нула (освен ако потребителят не ползва „Свали всички песни“ — вече 0 липсващи). Добави явна настройка „офлайн режим“ (никога мрежа), ако решиш да оставиш download функции.
- Бъдещи download-и: `URLSessionConfiguration.background` + resume; сега `FileDownloader` е с default session.

---

## 5. Архитектура и качество на кода

- **Два почти еднакви проекта (~11k реда).** Рискът от дрифт е реален (пример: `SearchView.performSearch` се наложи да се поправя за CLT компилатора в двата). Препоръка: общ **Swift Package `ProbujdaneCore`** (Models + Store-ове) и тънки app targets; или един multiplatform Xcode проект с два targets. Печелиш: едно място за поправки, по-лесни тестове.
- **Няма автоматизирани тестове.** Добави test target (Swift Testing / XCTest):
  - `ZipExtractor`: малък фикстур (stored+deflate), path traversal (`../`, `/abs`, `\`), непълен архив, лимити от S2;
  - `BesediStore.ftsExpression` / `parseOffsets` / `TextMarkup.charIndex`;
  - `PlaylistStore.encode/decode`, `MusicDownloadManager.pendingItems`;
  - `DataStore` state машина (с темп. директория).
- **CI:** GitHub Actions `macos-15` (xcodegen → build iOS Simulator + macOS → tests); release job със секрети (не в repo).
- **Swift 6 готовност:** `SQLiteDB` е `@unchecked Sendable`, но `BesediStore/BookStore/MusicStore` се подават в `Task.detached` closures. При `SWIFT_VERSION 6` това ще е грешка. План: моделите `Sendable`, stores `@unchecked Sendable` (защитени от lock) или actor; постепенно включване на strict concurrency.
- **Локализация:** низовете са твърдо в код на български. Поне централизирай в `String Catalog` (`Localizable.xcstrings`) — по-лесно за поддръжка и бъдещи езици; заглавията на UI икони в `Label` вече са ОК.
- **Логване:** `os.Logger` с категории (`db`, `zip`, `audio`, `net`, `ui`) — вместо `try?` тишина. Помага и за диагностика от потребители.
- **CHANGELOG.md** + `dataVersion` (напр. „1.12.0/1.10-data“) в „За приложението“; пазиш 1.10/1.11 артефакти в Drive (вече го правиш).
- **Дребно:** `QARoute` остава само Debug (добре); добави коментар в README как се ползва.

---

## 6. Достъпност и UX

- **VoiceOver:** липсват `accessibilityLabel` на повечето икони-бутони (PlayerBar: назад/напред/стоп; SongRow; navigation икони). Групирай триколонните редове на Завета в един елемент с подходящо описание, иначе се чете без структура. Home плочките — един `accessibilityElement(children: .combine)`.
- **Dynamic Type:** текстът за четене има собствен размер 8–30 (добре), но UI chrome не следва системния; добави `.dynamicTypeSize`/scaled fonts за менютата.
- **Контраст:** цветните редове на Завета (жълто, бяло, светло) — провери WCAG; добави опция „висок контраст“.
- **Тъмна тема:** сега следва системата; цветните фонове на Завета в тъмна тема може да са резки — опция „тъмни цветове на Завета“.
- **Четене:** запази позиция/„продължи оттук“, история, отметки/highlights, експорт на цитат.
- **Грешки:** toast/banner при липсващ файл, неуспешно сваляне, повреден архив — сега част от грешките са неми.
- **Клавиатура (macOS):** ⌘F (търсене), Space (play/pause), ⌘→/⌘← (следна/предишна), ⌘+/− (размер на текста), ⌘, (Настройки).

---

## 7. Нови функции — по платформи

### 7.1 Споделени (iOS + macOS)

1. **Нотификации (фаза 4)** · M — ежедневно напомняне (избор на час) с беседа/стих на деня; локални `UNUserNotificationCenter` нотификации; отваряне на беседата през `Route`. Замества плейсхолдъра.
2. **Любими и история** · S/M — отметки за беседи/песни, „последно четено“, продължаване.
3. **Експорт/импорт и iCloud sync** · M — плейлисти/настройки/отметки като JSON; CloudKit private sync между iPhone и Mac.
4. **Търсене 2.0** · M — по-добро ранжиране, филтри по тип/година, история на търсенията, предложения; (вече има „в беседа“ и маркиране).
5. **Теми и типография** · S — светла/тъмна/сепия, serif/sans, междуредие, размер; (размерът вече го има).
6. **Споделяне** · S — ShareLink за цитат/беседа, копиране, „изпрати на…“; PDF/принт на беседа (M).
7. **Плейър 2.0** · M — скорост 0.75×–1.5×, таймер за заспиване, shuffle/repeat, ръчна опашка, запазване на позиция в дълги файлове, artwork в Now Playing, възстановяване след прекъсване.
8. **Проверка за обновяване на съдържанието** · S — manifest с версия/дата; бутон „провери“; (след като решиш дали да остане 1 GB bundle или asset packs).

### 7.2 iOS

- **Widget** „Беседа/стих на деня“ · M.
- **App Intents / Shortcuts** („Пусни паневритмия“, „Беседа на деня“, „Търси в Словото“) · M.
- **Core Spotlight** индексиране на беседите → търсене от Spotlight · M.
- **iPad layout:** адаптивен `NavigationSplitView` (sidebar) + Stage Manager · M.
- **CarPlay** (аудио) · L (изисква entitlement).
- **iCloud backup на плейлистите** (S5) — задължително преди App Store.

### 7.3 macOS

- **Sidebar навигация** (`NavigationSplitView`: Начало, Търсене, Музика, Книги, Настройки) вместо TabView — по-нативен вид · M.
- **Меню бар команди** (`Commands`): Play/Pause, Next/Prev, Search, Zoom, Settings (⌘,) · S.
- **Прозорец:** памет на размер/позиция (вече SwiftUI пази), min размер, full screen, опция multiple windows · S.
- **Developer ID подпис + notarization + staple** + `.dmg` с Applications връзка · M (задължително за разпространение извън твоите машини; adhoc → Gatekeeper блокира).
- **Sparkle** авто-обновявания · M (опция).
- **Services/Share, Spotlight индексиране** · M.

---

## 8. Пакетиране и разпространение

- **App Store лимити (проверени):** iOS max 4 GB разопакован app, executable 500 MB (__TEXT); macOS 200 GB. 1.3 GB се събира. При 1.0 GB download iOS пита при мобилни данни (праг 200 MB) — отбележи в описанието.
- **Privacy manifest** (S1) — задължителен; App Privacy: „Data Not Collected“ (ако няма аналитика).
- **App Store metadata:** описание, ключови думи, скрийншоти, възрастова категория, support/privacy URL, credit към брат Аспарух Григоров и оригиналното Android приложение. Потвърди с автора правата върху съдържанието за публикация.
- **Export compliance:** вече `ITSAppUsesNonExemptEncryption=false`.
- **TestFlight** за тестване с близки → после App Store review.
- **macOS:** notarized Developer ID (не adhoc) + staple; DMG; опция Mac App Store със sandbox entitlements (user-selected files за импорт).
- **CI/CD:** build+test+release със секрети извън repo; версиониране по схемата, която вече ползваш в Drive.
- **Размер на ъпдейтите:** при 1 GB bundle всеки App Store ъпдейт тегли голям пакет — обмисли asset packs/ODR (виж 4.1B).

---

## 9. Приоритетна пътна карта

### 1.13 — бързи поправки (≈1–2 дни)
- [ ] SettingsView: динамична версия на данните (махане на „1.10 (12) формат“)
- [ ] BesedaView: debounce race (отмяна/проверка на заявка)
- [ ] PlaylistStore: reset при `removeAllData`, транзакции, проверка на `exec`
- [ ] `SQLiteDB`: `os.Logger` за грешките
- [ ] `ZipExtractor`/`importLocalArchive`: лимити (брой, общ размер, ratio) + почистване на temp при грешка
- [ ] `isDataPresent` → `.ready` маркер + `quick_check`
- [ ] `PrivacyInfo.xcprivacy`
- [ ] iOS Info.plist: махни/документирай FileSharing; `project.yml`: team placeholder
- [ ] AudioPlayer: показване на `loadError`, interruption observers, Now Playing artwork
- [ ] FTS: екраниране на термини в everyWord/wholeWord

### 1.14 — достъпност и UX (≈1 седмица)
- [ ] VoiceOver labels/групиране, Dynamic Type за chrome, контраст
- [ ] Теми (сепия/тъмна), шрифт serif/sans, междуредие
- [ ] Отметки/любими/продължи четене; експорт/импорт на плейлисти и настройки
- [ ] ShareLink за цитати; грешки като banner/toast
- [ ] Плейър: скорост, sleep timer, shuffle/repeat, позиция
- [ ] macOS: sidebar, меню команди, ⌘F/⌘,

### 1.15 — архитектура и данни (≈2 седмици)
- [ ] Общ `ProbujdaneCore` package или един multiplatform проект
- [ ] Тестове + CI
- [ ] Четене директно от bundle (маха 1.3 GB дублиране и първия extract) — или asset packs
- [ ] Swift 6 concurrency подготовка
- [ ] Privacy: backup на плейлистите / CloudKit sync

### 2.0 — големи
- [ ] Нотификации (фаза 4), Widget, App Intents, Spotlight
- [ ] Apple-hosted asset packs (iOS 26+/macOS 26+) / ODR
- [ ] App Store / TestFlight; Developer ID + notarized macOS + DMG
- [ ] евентуално FTS5 миграция за по-добро търсене

---

## 10. Бързи победи (под един ден всяка)

1. `SettingsView.swift:201` — динамична версия на данните.
2. `BesedaView.swift:199–209` — проверка за актуалност на заявката.
3. `AudioPlayer` — `accessibilityLabel`-и в PlayerBar + показване на `loadError` в PlayerBar/SongPlayerView.
4. `PrivacyInfo.xcprivacy` с 3-те reason категории.
5. `ZipExtractor` лимити за импорт (entry count/total size/ratio).
6. `.ready` маркер + `quick_check` в `DataStore`.
7. FTS екраниране в everyWord/wholeWord.
8. `SongRow`: кеш на наличните файлове (Set в env) вместо `fileExists` на всеки render.
9. `NaukaReaderView`/`ZavetReaderView`: кеширай заредените колекции.
10. Now Playing artwork = портретът на Учителя (от Assets.xcassets).

---

## 11. Известни ограничения на текущата версия (за прозрачност)

- Нотификациите са плейсхолдър екран и не са в менюто.
- Плейлистите не влизат в iCloud backup (S5).
- macOS билдът е adhoc подписан — на чужд Mac ще иска десен клик → Open (или notarized Developer ID).
- iOS подписът е Personal Team — важи 7 дни.
- Проверката на съдържанието при старт е само по наличие на файлове (S4).
- Файлов формат/данни: 1.10/1.11/1.12 са с една и съща база; при бъдещи промени в схемата — нов `dataVersion`.

---

*Изготвено след преглед на целия код (v1.12 build 16) — без промени по приложенията.*
