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

Големите архиви се вграждат при билд и не се пазят в хранилището:

- `apple/*/Sources/Probujdane/Resources/besedi_sqlite.zip` (~1 GB: 6 бази, картини, песни)
- `apple/*/Sources/Probujdane/Resources/beinsabg_extra.zip` (~280 MB: допълнителни колекции)
- `android-kotlin/app/src/main/assets/*.zip` (същите архиви)
- `linux/` и `windows/` четат разопакованите файлове от потребителската папка

## Лиценз и авторство

Оригинално Android приложение: Аспарух Григоров. Мултиплатформените версии (Kotlin
Android, iOS/macOS, Linux/Windows): Георги Узунов.
