# Стратегия за платформите — Пробуждане

Дата: 26.12.2026 · решение на Георги: Android се строи през SSH на iMac; Windows —
нативен **WinUI 3** порт; Linux — по предложение (по-долу).

## 1. Работна среда и билдове

ClawBox е ARM64 Linux машина без Android SDK, без Xcode и без Windows SDK. Всичко,
което иска платформен инструментариум, се строи на iMac
(`sculpt@100.120.81.38`, macOS 15.8.3, x86_64) и се връща по SSH.

Какво има на iMac:

- Xcode 26.3 + XcodeGen (`/usr/local/bin`, `/opt/homebrew/bin`)
- Android SDK: `~/Library/Android/sdk` (build-tools 36.0.0, platforms android-37.0)
- Temurin **JDK 21**: `~/jdk/jdk-21.0.13.1+2/Contents/Home`
  (Android Studio има само JBR 25, който Gradle 8.11 не приема — грешка
  `Unsupported class file major version 69`)
- Android проектът е в `~/Documents/#Data/Code/Probujdane-androidBG` с
  `local.properties` → `sdk.dir=/Users/sculpt/Library/Android/sdk`
- Apple портовете: `~/Documents/#Data/Code/Probujdane-iOSPort` и `Probujdane-macOSPort`
  (там са и вградените архиви с данни; при `ditto` в `/Applications` се копира целият `.app`)

Команди:

```bash
# macOS билд + инсталиране в /Applications
ssh sculpt@100.120.81.38 'cd ~/Documents/#Data/Code/Probujdane-macOSPort && ./Scripts/generate.sh && ./Scripts/build-mac.sh'
# iOS симулатор
ssh sculpt@100.120.81.38 'cd ~/Documents/#Data/Code/Probujdane-iOSPort && ./Scripts/generate.sh && SIMULATOR_NAME="iPhone 17" ./Scripts/build-simulator.sh'
# Android APK
ssh sculpt@100.120.81.38 'cd ~/Documents/#Data/Code/Probujdane-androidBG && JAVA_HOME=~/jdk/jdk-21.0.13.1+2/Contents/Home ./gradlew --no-daemon assembleDebug'
scp sculpt@100.120.81.38:'~/Documents/#Data/Code/Probujdane-androidBG/app/build/outputs/apk/debug/app-debug.apk' android/dist/
```

Защо НЕ инсталираме Android SDK на ClawBox: Google-ските build-tools (`aapt2`) са
x86_64, а ClawBox е aarch64 (Tegra) → изисква qemu-user емулация, бавна и чуплива.
SSH към iMac е по-бърз и вече работи.

## 2. Android

- Изходен код: `android/` — оригиналното Java приложение на Аспарух (1.10, build 12).
- Пакет: `com.grigorov.iv.asparuh.probujdane` — **не се пипа** (нито име, нито подпис).
- Стъпка 1: Android паритет с текущите Apple версии 1.17 — любими/бележки/маркери,
  Библията на Учителя със съдържание Стар/Нов завет, допълнителни колекции
  (`beinsabg_extra.zip`), ноти PDF, стар правопис като вариант на беседата,
  „Други беседи“ — всички 12 типа в менюто, „Неделни Беседи (Сила и Живот)“.
- Стъпка 2 (по избор): Room/работа с SQLite за любими и бележки — да ползва същия
  формат като Apple (`highlights`, `favorites`, `notes`), за да може пренасяне.
- Билд и инсталиране: iMac по SSH (виж по-горе). За Release — подпис с keystore,
  който не се пази в git.

## 3. Windows — нативен WinUI 3 порт

Цел: истинско нативно Windows приложение, не electron/web обвивка.

- Език/стек: C# + .NET 9, **Windows App SDK (WinUI 3)**, packaged MSIX (и опция
  unpackaged за лесно разпространение).
- Обща логика: отделен `Probujdane.Core` (net9.0) — модели, SQLite (`Microsoft.Data.Sqlite`),
  FTS търсене, правила за вокал/инструментал, съдържание на Библията, ноти, екстри,
  любими/бележки. Този Core се ползва и от Linux клиента (виж т. 4).
- Четец на беседи: `RichTextBlock`/`WebView2` (за маркиране, цвят, бележка,
  копиране), ноти: `Windows.Data.Pdf` или WebView2 PDF, музика: `MediaPlayer`.
- Данни: същите файлове — `besedi_sqlite.zip`, `beinsabg_extra.zip`; локални в
  `%LOCALAPPDATA%\Probujdane\` (любими/бележки на потребителя).
- Синхронизация: Windows няма iCloud — вариант е папка в OneDrive или експорт/импорт
  на `ProbujdaneUser` архив (JSON/SQLite).
- **Билд: не на ClawBox.** WinUI 3/WinAppSDK не се компилира на macOS/Linux.
  Пътища:
  1. GitHub Actions `windows-latest` — `dotnet build -p:Platform=x64`,
     `msbuild /p:GenerateAppxPackageOnBuild=true` → артефакт .msix;
  2. физическа Windows машина (RDP) — за подписване, магазин и локално тестване.
- Етапи:
  1. скелет на решение (Core + WinUI 3), навигация, тема;
  2. данни и търсене (беседи, FTS с подсветка);
  3. четец на беседи + варианти + стар правопис;
  4. музика (вокал/инструментал, плейлист, ноти);
  5. книги (Науката, Завета), молитви/формули, екстри (Библия + съдържание, ноти,
     Свещени думи);
  6. любими, бележки, маркери (цвят + бележка), експорт/импорт;
  7. MSIX пакет, икони, подпис.

## 4. Linux — предложение

След като Windows е WinUI 3 (C#/.NET), най-изгодният избор за Linux е **Avalonia UI**
(C#/.NET) — същият език и **същият `Probujdane.Core`**, отделен само UI слой:

- работи на X11 и Wayland, също и на ARM64 (Raspberry Pi);
- пакетиране: `.deb`, `.rpm`, AppImage, Flatpak;
- компилира се **директно на ClawBox** (`dotnet publish -r linux-arm64/x64`) —
  без външна машина;
- UI контроли: `Avalonia.Controls`, PDF чрез `PdfPig`/WebView, музика чрез LibVLC/MPV
  или `ManagedBass`, SQLite чрез `Microsoft.Data.Sqlite` (същия код като Windows).

Алтернативи:

| Опция | Плюс | Минус |
| --- | --- | --- |
| **Avalonia** (препоръка) | общ C# Core с Windows, ARM64, много пакети | не изглежда точно като GNOME |
| GTK4 + libadwaita (C#/GirCore) | най-нативен GNOME вид | по-малко общ код, по-труден билд |
| Qt 6 (C++/PySide) | мощен, KDE-нативен | втори език/стек |
| Tauri/Electron | бързо | не е нативно, тежко |

Препоръка: **Avalonia Linux клиент върху общия C# Core**; ако по-късно потрeбва
GNOME-нативен вид — GTK4 слой върху същия Core.

## 5. Ред на работа

1. Android паритет с 1.17 (Java, iMac).
2. `Probujdane.Core` (C#) — данни, търсене, бележки/маркери, настройки.
3. WinUI 3 порт (Windows) + CI `windows-latest` за .msix.
4. Avalonia порт (Linux) + `.deb`/AppImage билд на ClawBox.
5. Общи данни и формат за любими/бележки между трите свята (експорт/импорт).

## 6. Правила

- Bundle ID: `bg.uzunov.probujdane.*` за всички нови платформи; Android пакетът на
  Аспарух остава непокътнат.
- Големите архиви с данни и keystore/сертификати не влизат в git.
- Всичко по BeinsaBG/данните остава локално (без публични качвания).
