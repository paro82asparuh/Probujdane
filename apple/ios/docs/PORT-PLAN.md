# План за iOS порта (и после macOS)

Статус: **проучването е завършено (2026-12-20)**, скелетът е заложен в `Sources/Probujdane`.
Още не е компилирано — няма Mac с Xcode online (iMac `100.120.81.38` timeout на :22,
MacBook offline).

## Фаза 0 — Проучване ✅ (2026-12-20)

- Android кодът: `paro82asparuh/Probujdane` (Java, 11 130 реда).
- Данните: `Data/besedi_sqlite.zip` свален и проверен (`unzip -tq` → OK), базите
  разопаковани в `Data/extracted/`, схеми и статистики в `docs/DATA-MODEL.md`.
- Функции и екрани: `docs/RESEARCH.md`.

## Фаза 1 — Skelet на iOS приложението ✅ (2026-12-20)

Написани (още не компилирани):

- `project.yml` (XcodeGen, iOS 17+, `Probujdane` target)
- `Sources/Probujdane/ProbujdaneApp.swift`, `Info.plist`, `Assets.xcassets`
- `Models/`: `SQLiteDB`, `ZipExtractor`, `DataStore`, `Records`, `BesediStore`,
  `MusicStore`, `BookStore`, `PlaylistStore`, `Settings`, `AudioPlayer`
- `Views/`: `ContentView`, `HomeView`, `DownloadView`, `BesediMenuView`,
  `BesediListView`, `BesedaView`, `SearchView`, `MusicView`, `PlayerBar`,
  `BookReaderView`, `SimpleReaderView`, `SettingsView`, `NotificationPlaceholderView`
- `Scripts/generate.sh`, `Scripts/build-simulator.sh`

## Фаза 2 — Компилация и корекции на Mac с Xcode (следваща)

1. `brew install xcodegen` (ако липсва)
2. `cd apple/ios && ./Scripts/generate.sh`
3. `./Scripts/build-simulator.sh` → поправи compile грешки (очаквани: дребни API
   разминавания, `Sendable`/`@MainActor` предупреждения)
4. Стартирай в iOS Simulator с данни: в `DownloadView` добави дев бутон „Import local
   archive“ (закачай `besedi_sqlite.zip` в симулатора през drag&drop в Files или
   `xcrun simctl addmedia`) — или временно сложи zip-а в bundle и го копирай.
5. Ръчен smoke тест по списъка в `ARCHITECTURE.md` → „Тестване и валидация“.

Очаквани триене точки:

- `ZipExtractor`: EOCD/central directory парсване, ZIP general purpose bit 11 (UTF-8 имена),
  zip64 (няма в нашия архив), data descriptor (bit 3 — проверява се в централната
  директория `compressedSize`/`uncompressedSize`, не в local header).
- `offsets(table1)` байтове vs Swift String.Index.
- Големи беседи в `Text` — при забавяне, `UITextView` wrapper.

## Фаза 3 — Пълна функционалност и полиране

- Превод на всички низове на български (както Android `strings.xml`).
- Иконки и splash (по подобие на Android `ic_launcher`; да се изтегли от repo-то, ако
  няма възражения за авторски права — приложението е на същия авторски колектив).
- Вариант 2 превключване, „Линк към beinsa.bg“, локално търсене, „напред/назад“.
- Плейлисти CRUD (създаване, изтриване, добавяне/изваждане на песни).
- Завет: точните цветове и полудебел център; Наука: йерархия на нивата.
- Настройки: размер на текста (8–30, стъпка 2; като Android), тъмна тема (System).
- Accessibility: Dynamic Type, VoiceOver етикети, `minimumScaleFactor` при нужда.
- App Store: звучене на музика във фон — `UIBackgroundModes` = `audio`;
  `AVAudioSession` категория `.playback`.

## Фаза 4 — Подобрения след 1:1 паритета

- Хостинг на данните на собствен домейн (Cloudflare R2/S3) вместо Dropbox — по-бързо и
  независимо; или разделяне на архива: `besedi_sqlite.db` (341 MB) + `media.zip` (музика
  330 MB) + `pictures.zip` (15 MB), за да може четецът да тръгне преди музиката.
- Частично сваляне: беседи първо, музика по избор.
- Отметки/любими, история на четене, продължаване от последно място (локално).
- Търсене с по-дълъг лимит от 50 (пагинация) и подредба по релевантност.
- iCloud sync за плейлисти и отметки (по избор).
- Печат/споделяне на беседа (`ShareLink`), нощен режим.
- **macOS порт**: `project.yml` с втори target (`platform: macOS`, `destination: macOS 14+`),
  `ScrollView`/`Text` работят почти без промяна; `AudioPlayer` пак е AVAudioPlayer;
  вместо `TabView` — `NavigationSplitView`; вместо `Assets` иконка — .icns.

## Зависимости и решения

- **Данни**: ползваме оригиналния `besedi_sqlite.zip` от Dropbox (същият, който Android
  сваля) — нулева промяна по данните, 1:1 съдържание.
- **Локация на данните**: `Application Support/Probujdane/`, изключена от iCloud backup.
- **Без SPM зависимости**: `SQLite3`, `Compression`, `AVFoundation`.
- **Минимална iOS версия**: 17 (съвпада с Astrolog-iOSPort; SwiftUI `attributedString`
  подобрения и `Observable` без Combine шаблони).

## Следващи стъпки (по приоритет)

1. Като се появи Mac с Xcode: `generate.sh` → `build-simulator.sh`, поправка на compile
   грешките, smoke тест със заредени данни.
2. Заключване на дизайна на `BesedaView` (маркери + скрол) с реални резултати.
3. Иконка и брандинг на приложението.
4. Решение с Georgi: оставаме ли на Dropbox за данните или местим на собствен хостинг
   преди публикуване в App Store.
