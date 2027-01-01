# Пробуждане (Probujdane)

Приложение за четене и търсене на беседите на Учителя, молитви и формули, книгите
„Науката и възпитанието“ и „Завета на цветните лъчи на светлината“, както и за
слушане на песни и паневритмия.

> Този клон (`dev/multiplatform-1.26`) съдържа новите версии на всички платформи.
> Какво е променено спрямо оригинала: вж. [`CHANGELOG.md`](CHANGELOG.md).
> Оригиналното Android приложение (`android/`) е непроменено.

## Платформи

| Платформа | Изходен код | Версия | Инструменти |
| --- | --- | --- | --- |
| Android (Java, оригинал) | [android/](android/) | 1.10 (12) | Android Studio, Gradle |
| Android (Kotlin/Compose) | [android-kotlin/](android-kotlin/) | 2.0-kotlin-9 | Android Studio, Gradle, JDK 21 |
| iOS / iPadOS 17+ | [apple/ios/](apple/ios/) | 1.26 (30) | Xcode, XcodeGen, SwiftUI |
| macOS 14+ | [apple/macos/](apple/macos/) | 1.26 (30) | Xcode, XcodeGen, SwiftUI |
| Linux | [linux/](linux/) | 1.26 | .NET 8, Avalonia |
| Windows | [windows/](windows/) | 1.26 | .NET 8, Avalonia |

## Компилиране

### Android (Kotlin)

```bash
cd android-kotlin
./gradlew assembleDebug
```

APK-ът е с вградените данни (≈1.3 GB) и работи офлайн. Данните се вграждат от
`app/src/main/assets/*.zip` (не са в git — вж. по-долу).

### Android (Java, оригинал)

Отворете директорията `android/` в Android Studio и стартирайте приложението.
От командния ред: `cd android && ./gradlew assembleDebug`.

### iOS и macOS

Необходими са Mac, Xcode и XcodeGen (`brew install xcodegen`):

```bash
cd apple/ios && ./Scripts/generate.sh && ./Scripts/build-simulator.sh
cd apple/macos && ./Scripts/generate.sh && ./Scripts/build-mac.sh
```

### Linux и Windows

```bash
cd linux && dotnet build Probujdane.sln -c Release
```

## Данни (не са в git)

Големите архиви с данни се вграждат при билд и **не се пазят в git** (над 1 GB):

- `besedi_sqlite.zip` (1.06 GB) — 6 SQLite бази (беседи, музика, молитви, формули,
  Науката, Завета), картини и песни/паневритмия
- `beinsabg_extra.zip` (290 MB) — допълнителни колекции (Библията със съдържание,
  Свещени думи, ноти, стар правопис, аудио връзки за беседите)

Качени са като асети на GitHub Release **`data-2026-12-31.2`**:
<https://github.com/paro82asparuh/Probujdane/releases/tag/data-2026-12-31.2>

Списъкът (име, размер, sha256, адрес, къде се поставят) е в
[`data/manifest.json`](data/manifest.json).

Сваляне с една команда от корена на репото (изисква `curl` и `python3`):

```bash
./scripts/fetch-data.sh            # липсващите архиви → apple/*/Resources, android-kotlin/assets
./scripts/fetch-data.sh --force    # сваля наново
./scripts/fetch-data.sh --to DIR   # слага копие и в DIR
```

Windows: `.\scripts\fetch-data.ps1` (същите опции: `-Force`, `-To`, `-Only`).

Скриптовете проверяват **sha256** на всеки файл и продължават прекъснато сваляне.
`apple/*/Scripts/generate.sh` и Gradle (`checkDataAssets`) викат/проверяват данните
автоматично, така че `./Scripts/generate.sh` и `./gradlew assembleDebug` работят и на
чисто клониране.

За Linux/Windows данните се разопаковат при първо стартиране в потребителската папка
(`~/.local/share/Probujdane/data`, `%LOCALAPPDATA%\Probujdane\data`) — виж
[`linux/README.md`](linux/README.md) и [`windows/README.md`](windows/README.md).

## Лиценз и авторство

Оригинално Android приложение: Аспарух Григоров. Мултиплатформените версии (Kotlin
Android, iOS/macOS, Linux/Windows): Георги Узунов.
