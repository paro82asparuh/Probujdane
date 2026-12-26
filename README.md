# Пробуждане (Probujdane)

Приложение за четене и търсене на беседите на Учителя, молитви и формули, книгите „Науката и възпитанието“ и „Завета на цветните лъчи на светлината“, както и за слушане на песни и паневритмия.

## Платформи

| Платформа | Изходен код | Инструменти |
| --- | --- | --- |
| Android | [android/](android/) | Android Studio, Gradle |
| iOS / iPadOS 17.0+ | [apple/ios/](apple/ios/) | Xcode, XcodeGen, SwiftUI |
| macOS 14.0+ | [apple/macos/](apple/macos/) | Xcode, XcodeGen, SwiftUI |

## Компилиране

### Android

Отворете директорията `android/` в Android Studio, изчакайте Gradle Sync и стартирайте приложението на емулатор или устройство. От командния ред:

```powershell
cd android
.\gradlew.bat assembleDebug
```

### iOS и macOS

Необходими са Mac, Xcode и XcodeGen. За инсталиране на XcodeGen с Homebrew:

```bash
brew install xcodegen
```

От корена на репозитория:

```bash
cd apple/ios
./Scripts/generate.sh
./Scripts/build-simulator.sh
```

Или за macOS:

```bash
cd apple/macos
./Scripts/generate.sh
./Scripts/build-mac.sh
```

Вижте [общата документация за портовете](apple/README.md), както и указанията за [iOS](apple/ios/README.md) и [macOS](apple/macos/README.md). Портовете са версия 1.10 (build 14). За инсталиране на реално Apple устройство е необходимо отделно конфигуриране на подписването.

## Данни и ресурси

Приложенията изтеглят бази данни и ресурси при първоначално стартиране. Големите архиви, локалните данни, генерираните Xcode проекти, временните файлове и частните материали за подписване не се съхраняват в Git.

Приложенията свалят `besedi_sqlite.zip` (~422 MB) при първи старт от:
https://dl.dropboxusercontent.com/s/qfaxecicfvf1y34/besedi_sqlite.zip?dl=0
В архива са 6 SQLite бази, 2698 картини и част от музиката. 
Липсващите mp3 файлове се свалят при поискване от Dropbox линковете в `music_sqlite.db` (`Vocal_File_Link` / `Instrumental_File_Link`)

[Декларация за поверителност](privacy_policy.txt)

## Автори

- Оригинално Android приложение: Аспарух Григоров.
- iOS и macOS портове: Георги Узунов.

