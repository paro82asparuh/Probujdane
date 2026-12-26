# Пробуждане — iOS и macOS порт (изходен код)

Тази директория съдържа изходния код на двата порта на Android приложението
**„Пробуждане“**, създадено от брат Аспарух Григоров:
https://github.com/paro82asparuh/Probujdane

- [`ios/`](ios/) — нативно SwiftUI приложение за iPhone/iPad (iOS 17.0+)
- [`macos/`](macos/) — нативно SwiftUI приложение за Mac (macOS 14.0+)

Всяко от двете съдържа `README.md` с подробности за структурата, данните и решенията.
Папките `Data/`, `build/`, `dist/` и генерираните `*.xcodeproj` са изключени (вж. `.gitignore`).

## Съдържание

- Беседи на Учителя (4934 беседи, FTS търсене с маркиране, варианти, картини)
- Музика: песни и паневритмия (вокал/инструментал, плейър с текста на песента,
  плейлисти, сваляне на песни при поискване и „Свали всички песни“)
- Молитви и формули
- „Науката и възпитанието“ (йерархичен четец)
- „Завета на цветните лъчи на светлината“ (цветни глави, три колони)
- Настройки: размер на текста (8–30), обновяване/изтриване на данните
- Оригиналната иконка (портретът на Учителя) и образът от началния екран на Android

## Данни (не са в git)

Приложението сваля `besedi_sqlite.zip` (~422 MB) при първи старт от:
https://dl.dropboxusercontent.com/s/qfaxecicfvf1y34/besedi_sqlite.zip?dl=0

В архива са 6 SQLite бази, 2698 картини и част от музиката. Липсващите mp3 файлове
се свалят при поискване от Dropbox линковете в `music_sqlite.db`
(`Vocal_File_Link` / `Instrumental_File_Link`) — също като в Android приложението.

## Билд

Изисквания: Mac с Xcode (тествано с Xcode 26.3), [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`).

От корена на клонирания репозиторий:

```bash
# iOS (симулатор)
cd apple/ios
./Scripts/generate.sh
./Scripts/build-simulator.sh

# macOS
cd ../macos
./Scripts/generate.sh
./Scripts/build-mac.sh
open build/Build/Products/Debug/Probujdane.app
```

За устройство/App Store: отвори генерирания `*.xcodeproj` в Xcode, задай свой
Development Team в Signing & Capabilities и пусни от Xcode. Не записвай личния
Team ID и удостоверенията за подписване в общия репозиторий.
В `ios/` bundle id-то е `com.grigorov.asparuh.probujdane.ios`
(в macOS: `com.grigorov.asparuh.probujdane.macos`) — потвърдете ги преди публикуване.

## Бележки

- iOS портът е 1:1 по логиката на Android кода (заявки, FTS offsets, цветове на Завета,
  правила за избор на вокал/инструментал, линкове за сваляне); виж `docs/RESEARCH.md`,
  `docs/DATA-MODEL.md`, `docs/ARCHITECTURE.md` в [`ios/`](ios/).
- Нотификациите са плейсхолдър екран и не са включени в менюто.
- Debug билдовете имат QA кукичка `PD_QA_ROUTE` (виж README-тата); в Release тя е изключена.
- Благодарности на брат Аспарух Григоров за оригиналното Android приложение и
  съдържанието. Всички права върху съдържанието и оригиналното приложение са негови.

Дата: 2026-12-21 · версия 1.10 (build 14)
