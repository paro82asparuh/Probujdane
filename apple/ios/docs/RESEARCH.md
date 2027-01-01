# Проучване на Android приложението „Пробуждане“

Източник: `/tmp/Probujdane` (git, 54 коммита, `paro82asparuh/Probujdane`), Java.
Последен комит: `a0b2f8f Commit_2026_07_15_1 Updated bulgarian text typos in strings.xml`.
`applicationId` = `com.grigorov.iv.asparuh.probujdane` (преди `com.grigorov.asparuh.probujdane`),
`versionName` 1.10 / `versionCode` 12, minSdk 21, targetSdk 35.
Код: 11 130 реда в `app/src/main/java/com/grigorov/asparuh/probujdane/*.java` (39 файла).

## Какво е приложението

Офлайн четец на **Беинса Дуно (Учителя)**:

- **Книги** — „Науката и възпитанието“ и „Завета на цветните лъчи на светлината“
- **Беседи** — 12 типа, ~3 950 беседи (вариант 1), с картинки
- **Молитви** — 68
- **Формули** — 88
- **Музика** — 170 записа: 149 песни + 21 паневритмични; вокал/инструментал/и двата; mp3
- **Плейлисти** — потребителски списъци от песни, + два вградени („Паневритмия“, „Паневритмия Инструментал“)
- **Търсене** — FTS4 през всички източници, „търси навсякъде“ / „в тази беседа/книга“
- **Настройки** — размер на текста на беседите (SharedPreferences ключ `com.grigorov.asparuh.probujdane.textsize`, default `14`)
- **Notifications** — екран-заготовка: показва `@string/not_ready_string` (в Android също не е готов)

## Данни

Всичко идва от **един архив** `besedi_sqlite.zip` (422 MB, 2 797 файла, 691 MB разопакован),
свалян от Dropbox:
`https://dl.dropboxusercontent.com/s/qfaxecicfvf1y34/besedi_sqlite.zip?dl=0`
(в `MainActivity.java`, константа `BesediDatbaseURL`). Няколко стари URL-а са коментирани
(Google Drive, 1fichier, Facebook — всички мъртви).

Архивът съдържа:

| Файл/папка | Размер | Съдържание |
|---|---|---|
| `besedi_sqlite.db` | 357 576 704 B | 1 FTS4 таблица `table1`, **149 колони**, **4 934 реда** (3 950 с `Variant='1'`) |
| `besedi_pictures/` | 2 699 файла | картинки към беседите, имена `img_probuj_*.jpg` |
| `Pesni/` | 43 mp3 | песни — вокал и инструментал |
| `Panevritmia/` | 46 mp3 | паневритмия — вокал (`NN_*.mp3`) и инструментал (`Panevritmia_NN_*.mp3`) |
| `formuli_sqlite.db` | 90 112 B | `ID, Title, Text` — 88 реда |
| `molitvi_sqlite.db` | 237 568 B | `ID, Title, Text` — 68 реда |
| `music_sqlite.db` | 335 872 B | 170 реда: `ID, Title, Text, Type_, Vocal_File_Name, Instrumental_File_Name, Vocal_File_Link, Instrumental_File_Link, Files_Downloaded` |
| `nauka_vyzpitanie_sqlite.db` | 643 072 B | 68 реда: `ID, Chapter_Level, Chapter_Title, Chapter_Content, Chapter_Indentation` |
| `zavet_sqlite.db` | 286 720 B | 615 реда: `ID, Chapter, Level, Color, Left_Text, Center_Text, Right_Text, Center_Bold` |
| `readme.txt` | 5 695 B | описание на формата (от автора) |

Източник на текстовете: `beinsa.bg`, извлечени на 04.07.2017. Колоната `Link` сочи към
оригиналната беседа в beinsa.bg.

> Забележка: в `music_sqlite.db` 126 реда имат `Vocal_File_Link`/`Instrumental_File_Link`
> (Dropbox линкове от 2017–2018); **всички файлове вече са вътре в `besedi_sqlite.zip`**, така че
> iOS портът не се нуждае от тези линкове. `Files_Downloaded` е Android-специфичен флаг (0/1).

Пълни схеми и семантика на колоните: `docs/DATA-MODEL.md`.

## Екрани и функции (Android)

Главно меню (`activity_main.xml`), бутони:

| Бутон | Handler | Екран |
|---|---|---|
| Книги | `startKnigiMenuTask` | `KnigiMenuActivity` → „Науката и възпитанието“ / „Завета…“ |
| Беседи | `startBesediMenuTask` | `BesediMenuActivity` (типове) |
| Молитви | `startMolitviTask` | `MolitviMenuActivity` (списък 68) |
| Формули | `startFormuliTask` | `FormuliMenuActivity` (списък 88) |
| Музика | `startMusicTask` | `MusicMenuActivity` → Песни / Паневритмия / Инструментал / Плейлисти / Търсене |
| Notifications | `startNotificationsTask` | `NotificationsMenuActivity` — заготовка („още не е готово“) |
| Options | `startOptionsMenuTask` | `OptionsMenuActivity` — размер на текста (Spinner) |
| Search | `startSearchMenuTask` | `SearchMenuActivity` |

### Беседи

- `BesediMenuActivity` изброява типовете (`SelectedBesediType` 1..12):
  Неделни Беседи, Общ окултен клас, Младежки окултен клас, Утринни Слова, Съборни Беседи,
  Други беседи → `DrugiBesediMenuActivity`: Извънредни, Клас на Добродетелите, Младежки събори,
  Рилски беседи, Беседи пред сестрите, Беседи пред ръководителите, Последното слово.
- `BesediListActivity`: списък по дата (Day, Month, Year), филтри по години/месец/ден
  (`getbesediInfoFiltered`, `getbesediInfoFromYears…`), заглавен ред с типа.
  Заявката: `Variant='1' AND (Type_1=? OR Type_2=? OR Type_3=? OR Type_4=?) ORDER BY Year, Month, Day`.
- `BesedaActivity`: зарежда `SELECT * … WHERE Link=? AND Year_=? AND Month_=? AND Day_of_Month=?`
  (вариант 1 и вариант 2; бутони „Вариант 1/2“ ако има втори вариант).
  Рендерира последователно `Text1, Image1, Text2, Image2, … Text(N+1)` по `Number_of_Images`.
  Ако беседата е отворена от търсене — маркира попаденията (курсив, червен цвят, `colorSearchResultMarker`)
  и скролва до първото; локално търсене в беседата с „напред/назад“.
  Бутон „Линк към beinsa.bg“.
  Текстът е plain text; първият ред е с отстъп (`LeadingMarginSpan` 100px), останалите 0.
- `BesediUpdateDialogFragment`: при първо стартиране/липсваща база — диалог за сваляне.

### Търсене (`SearchMenuActivity`)

- Поле за текст + два Spinner-а:
  - **как**: „Търси всяка дума“ (по подразбиране, FTS4 implicit AND),
    „Търси точна фраза“ (загражда в `"…"`),
    „Търси всички думи в близост“ (`дума1 NEAR/300 дума2 …`),
    „FTS търсене, както в google.com“ (суров FTS4 синтаксис),
    „Търси в цялото слово“ (изпълнява всички източници и сортира по брой попадения)
  - **къде**: всички книги / всички беседи / молитви / формули / музикални текстове / (цялото слово)
- `besediDBHelper.searchInBesedi(query)`:
  `SELECT offsets(table1) AS offs, Link, Variant, Name, Day_of_Month, Month_, Year_, Text1…Text68
   FROM table1 WHERE table1 MATCH '…' ORDER BY CAST(length(offs) AS int) DESC LIMIT 50`
- `offsets(table1)` дава колона + позиция на всяко попадение; `SearchMenuActivity` филтрира
  до колона 6 (`Name`) и `Text1..Text68` (колони ≥14 и четни), после строи маркери
  (заглавие, фрагмент, отместване за скрол) и списък резултати с отмествания.
- `searchResult` типове: `SEARCH_RESULT_BESEDI`, книги (Наука, Завет), молитви, формули, музика.
- Малките бази ползват собствени FTS4 заявки в своите DBHelper-и (само таблица `table1`).

### Музика

- `MusicEntireActivity` (2422 реда — най-големият екран): списък песни, филтри
  „Всички/Вокал/Инструментал/…“ (плейлист, сваляне, изтриване), плейлисти, възпроизвеждане,
  търсене в текстовете.
- `MusicService` — `MediaPlayer` в foreground service, играе **локални** файлове
  (`getExternalFilesDir()/Pesni/…` или `Panevritmia/…`), уведомление с контроли.
- Сваляне на отделни песни от `Vocal_File_Link`/`Instrumental_File_Link` (Dropbox);
  „Свали всички“ — диалог с общ размер.
- Плейлисти: `playlistsDBhelperWriter` създава локална база `table1 (ID, Name, Songs, PlayType)`
  с вградени `1 = Паневритмия` (`Songs = "150 151 … 170"`, `PlayType = 1`) и
  `2 = Паневритмия Инструментал` (същите ID-та, `PlayType = 2`).
- Заглушени текстове в `strings.xml`: „Слушай!“, „Слушай Вокал!“, „Слушай Инструментал!“,
  „Свали Вокал!“, „Свали Инструментал!“, „Добави към плейлист!“, „Създай нов плейлист!“,
  „Изтрий песни!“ и т.н.

### Книги

- `NaukaVyzpitanieActivity`: глави от `nauka_vyzpitanie_sqlite.db`; `Chapter_Level` (1..5) дава
  йерархия, `Chapter_Indentation` = Center / Left / Right. Търсене в книгата, „напред/назад“.
- `ZavetActivity`: редове от `zavet_sqlite.db` в три колони (ляво/център/дясно).
  `Color` дава фонов цвят (Red, Pink, Orange, Yellow, Green, Blue, Purple, Amethyst, Diamant,
  Bright, White) — точните стойности са в `res/values/colors.xml` (`colorZavet*`).
  `Center_Bold='1'` → bold italic център. `Level` 0/1/2 — ниво на заглавен ред.
  Търсене в книгата.
- `MolitvaActivity`, `FormulaActivity`: заглавие + текст, търсене вътре, размер на текста.

### Настройки

`OptionsMenuActivity`: Spinner „Размер на текст“ (стойности 14..40, стъпка 2 — виж
`besedaTextSizes`), пази се в SharedPreferences; `BesedaActivity`/книгите го четат при `onResume`.

## Ограничения на Android версията (важно за порта)

- Всичко е **офлайн**, базата се сваля като един zip в `getExternalFilesDir()`.
- Търсенето има твърд лимит `LIMIT 50` за беседи.
- Няма sync между устройства, няма акаунти, няма отметки/любими.
- `Notifications` е празен екран.
- `checkAppUpdate()` проверява за нова версия на приложението (Android-специфично).
- Паневритмия файловете се различават по име между вокал и инструментал (виж DATA-MODEL).
