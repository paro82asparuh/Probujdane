# Пробуждане — macOS порт

Нативно SwiftUI приложение за macOS — порт на Android приложението „Пробуждане“
(създадено от брат Аспарух Григоров) и неговия iOS порт. Същото съдържание: беседи на
Учителя, паневритмия и песни, молитви, формули, „Науката и възпитанието“, „Завета на
цветните лъчи на светлината“, FTS търсене с маркирани попадения.

Произход: Android код `/tmp/Probujdane` (git `paro82asparuh/Probujdane`, комит `a0b2f8f`);
iOS портът е в `Probujdane-iOSPort/` — този проект е неговият macOS близнак (същите
модели/store-ове, адаптирани изгледи).

## Състояние

- ✅ **Версия 1.12 (build 16)**: ЦЯЛАТА база е вградена в бънда — `besedi_sqlite.zip` (~1.06 GB) съдържа 6-те бази, 2698 картини и **всички 302 песни/паневритмия**; при първи старт се разопакова автоматично офлайн (~12–20 сек, ~1.3 GB).
- ✅ Всички екрани: Начало, Беседи (меню/списък/четец), Търсене, Музика (песни,
  паневритмия, плейлисти), Книги (Наука, Завет, Молитви, Формули), Настройки
- ✅ Плейър: AVAudioPlayer, мини плейър, голям екран с текст на песента (sheet), вокал/инструментал избор
- ✅ Сваляне на данните (`besedi_sqlite.zip`, 422 MB), на липсващи песни при поискване и „Свали всички песни“ наведнъж (Настройки → Музика)
  (Dropbox линковете от `music_sqlite.db`), `ZipExtractor` (deflate)
- ✅ Иконка в macOS стил: портретът на Учителя в squircle карта 824×824 върху 1024 платно (прозрачни полета, мека сянка) — `Assets-macOS-icon-1024.png` + AppIcon.appiconset (16…1024)
- ✅ Кодът се компилира: `BUILD SUCCEEDED` (Xcode 26.3; universal arm64+x86_64, Release 1.11, adhoc подпис)

## Билд (на Mac с Xcode)

```bash
brew install xcodegen          # вече е инсталиран (2.49.1)
cd ~/Documents/Code/Probujdane-macOSPort
./Scripts/generate.sh          # → Probujdane.xcodeproj
./Scripts/build-mac.sh         # Debug, adhoc подпис (без team/keychain)
open build/Build/Products/Debug/Probujdane.app
```

Или отвори `Probujdane.xcodeproj` в Xcode и натисни ⌘R.

- Deployment target: macOS 14.0
- Bundle id: `bg.uzunov.probujdane.macos`
- Данни: `~/Library/Application Support/Probujdane/` (същият формат като iOS)

## Разлики спрямо iOS версията

- Няма `AVAudioSession` (само iOS) — `#if os(iOS)` в `AudioPlayer`.
- Няма navigation bar/searchable placeholders, `UIImage` → `NSImage`, системни цветове →
  `NSColor` еквиваленти (`controlBackgroundColor` и т.н.).
- TabView остава засега (на macOS се показва като лента с табове) — може да се смени със
  `NavigationSplitView` sidebar, ако се иска по-нативен вид.
- Прозорецът е с размер по съдържанието (около 1100×1114 pt на 2560×1440 дисплей).

## QA кукички (Debug)

Същите като iOS: `PD_QA_ROUTE=<маршрут>` (напр. `open --env PD_QA_ROUTE=zavet ...` или през
`launchctl setenv`). Маршрути: `besediMenu`, `besediList`, `beseda`, `bookMenu`, `nauka`,
`naukaReader`, `zavet`, `zavetReader`, `molitvi`, `formuli`, `search:Бог`, `music`,
`settings`, `download`, `play:<id>`, `playinst:<id>`.

## TODO

- Визуален преглед на прозореца на Mac (SSH `screencapture` е блокиран от Screen Recording
  permission — снимките се правят на iOS симулатора).
- По избор: sidebar навигация (NavigationSplitView), меню команди (Play/Pause, размер на
  текста), прозорец с памет на размера, Release .app архив.
