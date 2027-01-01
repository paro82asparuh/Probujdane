# Пробуждане — сравнение на архива и план за медия (аудио / PDF / картички)

**Дата:** 25.12.2026 · Свързано: `BeinsaBG/MISSING.md`

## 1. Сегашният архив (в приложението) vs новият `BeinsaBG`

| | В приложението (експорт 04.07.2017) | `BeinsaBG` (24.12.2026) |
|---|---|---|
| Беседи | 3 950 уникални (4 934 варианта) | 3 952 (4 955 варианта) |
| Други колекции | Наука и възпитание, Завет, молитви, формули, музика | + Студенти, Цитати, Документи, Списания, Хронология, Библейски цитати, Писма, Изгрев, Окултни упражнения |
| Текст | ~243 MB (беседи) | 257 млн. знака / 437,6 MB |
| Изображения | `besedi_pictures` (2017) | 6 784 (1,11 GB) |
| Аудио | — | 1 900 записа (69,7 GB) |
| PDF | — | 1 109 (13,9 GB) |

**Разлика в беседите:** 3 950 от 3 952 съвпадат по `id`; в НАШИЯ архив има **2 нови**
(`id=1`, `id=3953`) и **21 нов вариант** (2 224 vs 2 203). Няма беседа, която да е само в
приложението.

**Нови колекции (не съществуват в приложението):**
- `students_item` 4 579 (26,95 млн. зн.) · `citati_item` 4 251 (21,79) · `doc_txt_item` 2 331 (13,53)
- `newsletter_item` 2 224 (31,33) · `chronology` 2 258 (13,25) · `bible_b` 1 600 (2,64)
- `izgrev` 251 · `ok_upr` 104 · `pisma` 692 + индексните `students` 203, `newsletter` 157,
  `citati_sub` 109, `doc_txt` 52

## 2. План за текста (P0)

1. Експорт `beinsabg_v1.db` — таблици `items` (collection, source_id, title, subtitle, meta),
   `variants` (item_id, variant_no, heading, text) + FTS5 (`title`, `body`).
2. За да не се дублира: **делтата** (без `beseda` колекцията) ≈ 195 MB текст → файл ~400 MB,
   zip ~120–150 MB; или цялото (~1,05 GB, zip ~300 MB) и старият `besedi_sqlite.db` се маха.
3. Екран/раздел „Архив“: списък по колекции + търсене в 23 767 текста; съществуващият
   `SearchView` може да ползва новия FTS.
4. Версиониране: `beinsabg_v1.db`, `v2`… (има инкрементален sync от сайта).

## 3. Аудио — линкове за слушане (P0)

- В базата: таблица `audio` (item_id, sc_url, sc_id, title, uploader, duration, bytes… —
  вече я има в BeinsaBG; 1 900 записа, 21 грешки).
- **Плюс:** 1 903 от линковете са SoundCloud. Всички са публични тракове (акаунт
  „hristo-vatev / Beinsa Duno“).
- **Вграждане в приложението:** `WKWebView` с официалния **SoundCloud Widget**
  (`https://w.soundcloud.com/player/?url=<track_url>&color=...`) + Widget API
  (`w.soundcloud.com/player/api.js`, `SC.Widget(iframe)` → `play()/pause()/seek()`).
  Това е официалният начин за вграждане — 30–60 реда Swift.
  - Плюс: нула байтове в приложението, винаги актуално, работи на iOS/macOS.
  - Минус: иска интернет; визуалният вид е на SoundCloud (може да е прозрачен/минимален).
- **Алтернатива:** собствен `AVPlayer` със stream URL от SoundCloud API (иска `client_id`
  на наше приложение + токен; линковете са временни). По-сложно, но изглежда „нативно“.
- **Сваляне от потребителя (`download`):** по избор — 1 запис по 20–50 MB (69,7 GB общо).
  - Пазим в `Application Support/audio/`; показваме „свалено“ и размер.
  - За да не сме 70 GB в бъндъла — виж §5.

## 4. PDF (P0/P1)

- 1 109 PDF (13,9 GB) — не влизат в бъндъла; като линкове (оригинален URL на beinsa.bg /
  petardanov + нашия локален архив) или като download-on-demand пакети по колекция.
- Малките (≤2 MB) могат да се свалят веднага (примерно 300–400 файла = ~0,5–1 GB).

## 5. Хостинг на тежките файлове — опции

### A. Apple-Hosted Background Assets (официално, до 200 GB) ⭐
- `BackgroundAssets` framework (iOS 16+/macOS 13+): „Apple-Hosted Background Assets hosts
  up to **200GB** of compressed assets“ за приложения в TestFlight/App Store (Apple
  Developer Program).
- Изисква: downloader extension таргет (Background Download), App Group, info plist ключове
  `BAAppGroupID`, `BAHasManagedAssetPacks=YES` (и `BAAppGroupID` за Apple-hosted).
- Плюс: не плащаме хостинг, Apple поема доставката/компресията/ъпдейтите, сваля се във фон.
- Минус: само за TestFlight/App Store (вътрешни/лични инсталации — не); докато не пуснем в
  App Store, не работи; за 70 GB трябва да качим asset pack-ове в App Store Connect.
- **Заключение: подходящо, ако Пробуждане излезе в App Store; 200 GB стигат за аудиото и PDF.**

### B. Собствен хостинг
- Cloudflare R2 (нула egress), Amazon S3, GitHub Releases (лимит 2 GB/файл), Archive.org.
- Ние качваме `beinsabg_audio.zip` на парчета по 60–100 MB; приложението сваля по Manifest.
- Плюс: работи за TestFlight, Ad Hoc, локални билдове; не иска App Store.
- Минус: трафик/цена (~25 GB/мес безплатно при Cloudflare), поддръжка.

### C. Само SoundCloud стрийм (0 байта хостинг)
- Слушане на живо през Widget; свалянето е през SoundCloud-а (download бутон, само ако
  tраковете го разрешават) или не се предлага.
- Най-просто, стартира се днес.

**Препоръка:** сега — **C + A/B опция за по-късно**: SoundCloud widget за слушане,
`download` бутон, който първо пробва Apple-hosted пакет (когато има App Store билд), иначе
собствен R2/CDN за „изтегли всичко“ (zip по колекция).

## 6. Отворени въпроси
1. Пробуждане ще се качва ли в App Store / TestFlight (за да ползваме Apple-Hosted)?
2. Аудиото да е само стрийм или и „изтегли“ (и колко скоро — по 1, или по колекция)?
3. PDF — включваме ли в download пакетите?
4. Кой колекции влизат първи в „Архив“ (Студенти/Цитати/Документи/Списания…)?

## 7. Решения (25.12.2026, от Георги)

- **App Store:** да, Пробуждане ще ходи в App Store когато е готово → Apple-Hosted
  Background Assets (до 200 GB) е приложим за аудиото и PDF пакетите.
- **Аудио:** онлайн слушане + **сваляне по единична беседа** + **„всички заедно“** +
  **по класове** (напр. „всички беседи от 1924“ / „Окултни упражнения“ / „Изгрев“ и т.н.).
  - Модел: `audio` таблица в експорта (sc_url, sc_id по беседа) → WKWebView SoundCloud
    widget за streaming; бутон „свали“ за 1 запис или за пакет (class) от hosted pack.
  - **Да се сваля и по години** (допълнение 25.12): пакет за всички беседи от дадена
    година (напр. „1924“), освен по класове; групиране по `Year_` от беледите → филтър
    „Година“ в UI-а и бутон „свали всички от годината“.
  - Данните го позволяват: `meta` на всяка беседа има `date` (→ 45 години, 1895–1949) и
    `class` (НБ 972, ООК 938, МОК 829, УС 436, СБ 420, ИБ 288, МС 25, РБ 20); аудио имат
    1 877 от 3 952 беседи.
  - „Всички заедно“ = един голям пакет (или по-скоро по класове, за да не е 70 GB наведнъж).
- **PDF:** като линкове + download пакети по колекция.

### 7.1 Манифест и пакети по години — реализирано (25.12.2026)

`BeinsaBG/scripts/build_audio_manifest.py` (чете `BeinsaBG/data/beinsabg.sqlite`):

```bash
python3 scripts/build_audio_manifest.py                 # само манифеста
python3 scripts/build_audio_manifest.py --zip-year 1897 # + audio-1897.zip
python3 scripts/build_audio_manifest.py --zip-class НБ  # + audio-class-НБ.zip
```

Изход: `BeinsaBG/data/exports/audio-manifest.json` (0,96 MB, schema 1):
- `records[]` — 1 900 записа: `key`, `file` (`audio/<key>.m4a`), `title`, `duration`,
  `year`, `class`, `item_id`, `bytes`, `sha256`
- `packages.years` — 42 пакета `audio-<година>.zip` (1895…1944), всеки с `count`, `bytes`
  и списък `files`; `packages.classes` — 11 пакета `audio-class-<клас>.zip`
  (БР, БС, ИБ, КД, МОК, МС, НБ, ООК, РБ, СБ, УС)
- Общо: 1 900 записа, **74,8 GB**, 42 години; 16 записа без дата/клас (в `records`,
  без year/class — напр. `12092bff1fa31be6` „Zeleni_lachi“).

Проверка: `audio-1897.zip` (1 файл, 12,8 MB) → `unzip -l` показва
`audio/350af5fcab95f845.m4a` (12 776 906 B). Пътищата в манифеста са
**спрямо root на BeinsaBG** (`data/media/audio/<key>/track.m4a`).

Бележки:
- 1 900 от 1 921 `audio` реда са `status='ok'` с `local_path` (останалите 21 са грешки
  от SoundCloud, както е отбелязано в §3).
- Класът идва от `items.meta.class`; годината — от `items.meta.date`
  (fallback: година в заглавието).

## 8. Допълнителни колекции (25.12.2026)

- **Свещени думи на Учителя: Пълна колекция** (EPUB, 2019-08-06) → `collection='svetni_dumi'`
  в `BeinsaBG/data/beinsabg.sqlite`; 46 части, 1 062 258 знака, 19 изображения.
- Експорт `BeinsaBG/scripts/export_extra.py` → `beinsabg_extra.db` (4,3 MB) + `beinsabg_extra_media/`;
  zip `beinsabg_extra.zip` (2,2 MB) е вградена в бънда на двете приложения (`Resources/`).
- Приложението: `DataStore.ensureExtraDataIfNeeded()` разопакова архива при старт;
  `ExtraStore` чете колекциите; „Начало“ → **Библиотека** → колекция → списък части → четец.
- Следващи колекции за същия пакет: стар правопис, Библията на Учителя, Псалми,
  Сила и Живот, Послания от арх. Елохил, ноти към песните.

## 9. Ноти към песните (25.12.2026)

- Източник: bratstvoto.net `vehadi/menu/b2/muzika/` → 180 песни (173 номера + 160a–g).
- `collection='noti'`: заглавие, текст, PDF ноти (168 PDF, 11,5 MB); 5 PDF линка (037, 047,
  058, 065, 133) връщат HTML вместо PDF.
- Приложението: „Библиотека“ → „Ноти към песните“ → песен → PDF (PDFKit) + текст.

## 10. Библията на Учителя (25.12.2026)

- Източник: Scribd document 485252568 („Библията на Учителя“ — фототипно издание на
  Цариградската Библия 1885, личният екземпляр на Учителя; 1112 страници).
- `collection='bible_uchitelya'`: 1112 items („Страница N“), 1103 JPG (237 MB, 762×1133),
  53 страници с текстов слой (декодиран от cp1251), 2 празни (822, 1060).
- Експорт: `beinsabg_extra.db` (5 MB) + `beinsabg_extra_media` (241 MB) → zip 250 MB;
  версия на пакета: `DataStore.extraArchiveVersion = "2026-12-25.3"` (при промяна се
  разопакова наново; маркер `beinsabg_extra.version`).
- Четец: показва `pageImage` (JPG) и/или PDF + текст.

## 11. Стар правопис (25.12.2026)

- Източник: beinsadouno.bg форуми 6…37 (години 1895–1944) през `.xml` RSS фийдовете →
  1869 теми, 53,3 млн. знака → `collection='star_pravopis'` (заглавие = „YYYY_MM_DD Име“).
- В „Библиотека“: „Стар правопис“ → списък по дата → четец (текст).
- `beinsabg_extra.db` ~124 MB (FTS5 contentless), zip ~292 MB.

## 12. Ноти в плейъра на песните (25.12.2026)

- `BeinsaBG/data/song_notes_map.json`: 138 връзки `music_sqlite.db` ID → `noti` source_id
  (нормализирани заглавия + fuzzy; „Новото Битие 1..7“ ↔ 160a..160g).
- В `beinsabg_extra.db` вече има таблица `song_notes(song_id, noti_source_id)`.
- `ExtraStore.notesMediaPath(forSongID:)` → път до PDF; в `SongPlayerView` сегмент
  „Текст | Ноти“ (само ако има ноти) показва PDF чрез PDFKit.
- „Ноти към песните“ е скрита от „Библиотека“ (остава в базата).
- 11 песни без ноти; 48 ноти без песен в музикалната база.

## 13. Песни само с ноти (25.12.2026)

- В „Музика“ → „Песни“ под списъка има секция „Само ноти (без аудио)“ — 42-те noti
  записа без съответна песен в `music_sqlite.db` (`ExtraStore.notesOnlyItems()`),
  филтрират се заедно с търсенето; отварят `ExtraReaderView` (PDF ноти + текст).
- Когато по-късно се добавят mp3, просто се добавя запис в `song_notes_map.json`.

## 14. Кръг 2 — търсене, privacy, плейър (25.12.2026)

- Глобалното търсене (таб „Търсене“) има източник „Книги и архиви“ (SearchSource.extra) —
  търси в `beinsabg_extra.db` (FTS5, bm25), маркира попаденията сам (`ExtraStore.searchHits`),
  отваря `Route.extraItem`.
- `PrivacyInfo.xcprivacy` (UserDefaults CA92.1, DiskSpace E174.1, FileTimestamp C617.1;
  no tracking, no collected data) — вградена в Resources на двете приложения.
- AudioPlayer: AVAudioSession interruption/route change (iOS), Now Playing artwork
  (BeinsaDouno), позицията се нулира след край (play рестартира).
- Версия 1.14 (18).

## 15. Кръг 3 — любими, бележки, iCloud backup, zip-bomb лимити (25.12.2026)

- `Models/UserStore.swift` — SQLite `userdata_sqlite.db` (в `Application Support/ProbujdaneUser`,
  НЕ е excluded от backup): таблици `favorites(kind, ref, title, subtitle, created_at)` и
  `notes(id, kind, ref, title, body, created_at, updated_at)`. Видове: beseda / song / extra / simple.
- Плейлистите вече са в същата backed-up папка (`PlaylistStore(directory: userDirectory)`);
  старият `Probujdane/playlists_sqlite.db` се мести автоматично при първи старт.
- Начало → нови плочки **Любими** (групи по тип; отваря беседа/песен/книга/молитва; swipe изтриване)
  и **Бележки** (списък → редактор `NoteEditorView`).
- Сърце (`FavoriteButton`) и бележка (`NoteButton`) в: BesedaView (toolbar), SimpleItemView (toolbar),
  ExtraReaderView (toolbar), SongPlayerView (горна лента), SongRow (контекстно меню).
- `ZipExtractor`: лимити срещу zip-bomb — ≤8000 записа, ≤2.5 GB общо, коефициент ≤50; `ZipError.tooLarge`.
- Версия 1.15 (19).

## 16. Стар правопис като версия + Книги и библиотека (25.12.2026)

- `beseda_alt(beseda_ref, star_source_id)` в extra db: 1812 беседи имат стар правопис.
- BesedaView: диалог „Коя версия да отворя?“ (ако >1 вариант или стар правопис) + сегмент
  „Нова редакция | Стар правопис“; „Стар правопис“ вече не е отделна колекция.
- BookMenuView обединява „Книги на Учителя“ (Науката, Завета) и „Библиотека“ (extras без
  noti и star_pravopis); плочката „Библиотека“ на Начало е махната.
- Версия 1.16 (20), extra archive 2026-12-25.7.

## 17. PDF fullscreen/print, Библия TOC, маркери (26.12.2026)

- NotesPDFPanel: PDF + цял екран + печат (UIPrintInteractionController / NSPrintOperation).
- bible_toc (66 книги, Стар/Нов завет) от OCR на горната лента (tesseract bul); BibleTOCView + prev/next
  страници в четеца; „Неделни Беседи (Сила и Живот)“.
- Маркери: highlights таблица + HighlightEditorView (избор на думи, цвят, бележка) + context menu
  „Маркирай…“/„Копирай текста“; показват се в Любими („Отметки“) и Бележки („Маркери с бележка“).
