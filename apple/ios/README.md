# Пробуждане — iOS порт

Нативно SwiftUI приложение за iPhone/iPad, което възпроизвежда Android приложението
„Пробуждане“ (`com.grigorov.iv.asparuh.probujdane`, v1.10 / versionCode 12):
беседи на Учителя, паневритмия и песни, молитви, формули, „Науката и възпитанието“,
„Завета на цветните лъчи на светлината“, FTS търсене с маркирани попадения.

Оригиналният Android код: `/tmp/Probujdane` (git `paro82asparuh/Probujdane`, комит `a0b2f8f`).

## Състояние

- ✅ Модели и stores: `SQLiteDB`, `ZipExtractor`, `DataStore`, `BesediStore`, `MusicStore`,
  `BookStore`, `PlaylistStore`, `AppSettings`, `AudioPlayer`, `TextMarkup`, `Records`
- ✅ Всички екрани: `DownloadView`, `HomeView`, `BesediMenuView`, `BesediListView`,
  `BesedaView`, `SearchView`, `MusicView` (+ плейлисти), `PlayerBar`, `BookMenuView`,
  `NaukaView`, `ZavetView`, `SimpleReaderView`, `SimpleItemView`, `SettingsView`,
  `NotificationPlaceholderView`
- ✅ Скриптове: `Scripts/generate.sh`, `Scripts/build-simulator.sh`
- ✅ **Версия 1.12 (build 16)**: ЦЯЛАТА база е вградена в бънда — `besedi_sqlite.zip` (~1.06 GB) с 6-те бази, картините и **всички песни/паневритмия**; при първи старт се разопакова автоматично офлайн.
- ✅ **Компилира се и стартира** на iPhone 17 Pro симулатор (iOS 26.3, Xcode 26.3, 21.12.2026): `BUILD SUCCEEDED`, главният екран и данните се зареждат.
- ✅ **Сваляне и разопаковане от приложението**: тествано на симулатора — 422 MB от Dropbox за ~25 s, 2794 файла / 665 MB; `ZipExtractor` дава идентичен резултат с `unzip` (`diff -rq`).
- ✅ **Визуален преглед** на всички екрани — вж. `docs/screenshots/`.
- ✅ **Оригиналната иконка** (`res/drawable-xxxhdpi/probujdane_icon.png` — портретът на Учителя, уголемен до 1024×1024) и **образът на Учителя** (`beinsadouno.jpg`) на началния екран.
- ✅ **Избор вокал/инструментал** при пускане на песен, която има и двете (диалог при натискане; в PlayerBar има и бърз превключвател).
- ✅ **Плейър на голям екран с текст на песента**: при натискане на песен (или на мини плейъра) се отваря full-screen четец с центриран текст, прогрес, назад/пауза/напред и превключвател Вокал/Инструментал; текстът се сменя с песента.
- ✅ **„Свали всички песни“** (Настройки → Музика): последователно сваля всички липсващи mp3 (песни + паневритмия) с прогрес, брой качени/грешки и бутон „Отказ“.
- ✅ **Плейър и сваляне на песни при поискване** (като Android): в `besedi_sqlite.zip` са само ~43 от 149-те песни; при пускане на липсваща песен mp3-ката се сваля от Dropbox линка в `music_sqlite.db` (`Vocal_File_Link`/`Instrumental_File_Link`) в `Pesni/` и тръгва. Мини плейърът е над таб бара; показва „Сваляне… x%“; в списъка липсващите песни са с иконка ↓.
- ⏳ Нотификациите са плейсхолдер (фаза 4); плочката им е премахната от началото.

## Документация

| Файл | Съдържание |
|---|---|
| `docs/RESEARCH.md` | Проучване на Android приложението: екрани, заявки, особености |
| `docs/DATA-MODEL.md` | Схеми на 6-те SQLite бази, FTS, файлове с картини/музика |
| `docs/ARCHITECTURE.md` | Слоеве, файлове, екранна карта, решения |
| `docs/PORT-PLAN.md` | Фази 0–4, рискове, следващи стъпки |

## Данни

Приложението при първи старт сваля `besedi_sqlite.zip` (~422 MB) от Dropbox
(`https://dl.dropboxusercontent.com/s/qfaxecicfvf1y34/besedi_sqlite.zip?dl=0`) и го
разопакова в `Application Support/Probujdane/` (изключена от iCloud backup):

- `besedi_sqlite.db` — 4934 беседи (`table1` + FTS4)
- `music_sqlite.db` — песни (`Type_='Songs'`) и паневритмия (`Type_='Panevrtimia'`)
- `molitvi_sqlite.db`, `formuli_sqlite.db`
- `nauka_vyzpitanie_sqlite.db`, `zavet_sqlite.db`
- `besedi_pictures/` — 2699 картини
- `Pesni/`, `Panevritmia/` — mp3 файлове

Ръчно копие на архива за тестове/офлайн: `Data/besedi_sqlite.zip`; разопакованите бази
(без картините и музиката) са в `Data/extracted/`. И двете **не се качват** в Drive.

## Билд (на Mac с Xcode)

```bash
brew install xcodegen
cd ~/Documents/Code/Probujdane-iOSPort
./Scripts/generate.sh          # → Probujdane.xcodeproj
./Scripts/build-simulator.sh   # билд за симулатор, без подпис
```

Скриптът ползва `SIMULATOR_NAME` (по подразбиране „iPhone 15“); ако имате по-нови симулатори
(напр. iPhone 17 / 17 Pro), задайте ги така:
`SIMULATOR_NAME="iPhone 17 Pro" ./Scripts/build-simulator.sh`.

Ако няма инсталиран iOS симулатор: `xcodebuild -downloadPlatform iOS` (8.4 GB).

### На iPhone (реално устройство)

За билд на устройство задайте своя Development Team (не се пази в git): в Xcode
(Signing & Capabilities → Team) или с `xcodebuild ... DEVELOPMENT_TEAM=XXXXXXXXXX`.
Устройството трябва да е с включен **Developer Mode** (Settings → Privacy & Security →
Developer Mode → On, рестарт) и да е отключено при първия билд. След това:

```bash
xcrun devicectl list devices           # виж UDID-а
xcodebuild -project Probujdane.xcodeproj -scheme Probujdane -configuration Debug \
  -destination "id=<UDID>" -allowProvisioningUpdates -derivedDataPath build build
xcrun devicectl device install app --device <coredevice-id> build/Build/Products/Debug-iphoneos/Probujdane.app
```

Или просто отвори `Probujdane.xcodeproj` в Xcode → избери iPhone → Run (⌘R).
С безплатен Personal Team приложението важи 7 дни и трябва да се преподписва.

## Ключови решения

- **iOS 17.0**, SwiftUI, без SPM зависимости (само системни frameworks).
- **Bundle id (iOS)**: `bg.uzunov.probujdane.ios` (нов, под името на Георги Узунов; Android пакетът на първоначалния автор е `com.grigorov.iv.asparuh.probujdane` и не се пипа). `UserDefaults` ключовете са `bg.uzunov.probujdane.*` (миграция от старите `com.grigorov...` в `AppSettings.init`).
- **Ключове** в `UserDefaults`: `bg.uzunov.probujdane.textsize` (стойности
  `"8"…"30"`, стъпка 2, по подразбиране 14).
- **Папки с музика**: `Pesni/` и `Panevritmia/` под `Application Support/Probujdane/`.
- **Имена на картини**: `img_probuj_` + име от `ImageN` с екраниране (`-`→`_dash_`,
  `.`→`_dot_`, ` `→`_s0p_`, `(`→`_obrack_`, `)`→`_cbrack_`, `+`→`_plus_`, `,`→`_comma_`).
- **Търсене**: FTS4 `offsets(table1)` → групи от 4 числа (колона, термин, байт, дължина);
  показват се само колона 6 (`Name`) и четните ≥14 (`TextN`).
- **Плейлисти**: `playlists_sqlite.db` в `Application Support/Probujdane/`; вградени
  плейлисти 1 (Паневритмия) и 2 (Паневритмия Инструментал) със песни 150–170.

## Известни TODO

- Ръчно (с пръст) в симулатора: възпроизвеждане на музика/паневритмия, добавени
  плейлисти, локално търсене в беседа, жестове.
- Импорт на локален архив през `.fileImporter` (пътят е същият като при свалянето, но
  самият избор на файл не е тестван).
- Реален билд за устройство (изисква signing team / Apple ID).

## Дебъг QA кукички (само Debug)

`SIMCTL_CHILD_PD_QA_ROUTE=<маршрут> xcrun simctl launch <device> bg.uzunov.probujdane.ios`
отваря директно екран: `besediMenu`, `besediList`, `beseda`, `bookMenu`, `nauka`,
`naukaReader`, `zavet`, `zavetReader`, `molitvi`, `formuli`, `notifications`,
`search:Бог`, `music`, `settings`, `download` (стартира свалянето на данните).
