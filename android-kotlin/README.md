# Пробуждане за Android (Kotlin + Jetpack Compose)

Новата Android версия. Старата (Java, `android-java/`) остава непокътната — тя е
референтната реализация за функционалност.

- **Package / applicationId:** `bg.uzunov.probujdane`
- **minSdk 26**, targetSdk 35, compileSdk 35
- **Kotlin 2.1.20**, AGP 8.9.1, Gradle 8.11.1, JDK 17 (toolchain)

Предложения и пътна карта: [`PROPOSALS.md`](PROPOSALS.md).

## Стек

| Слой | Избор |
| --- | --- |
| UI | Jetpack Compose + Material 3 (dynamic color / Material You, edge-to-edge) |
| Архитектура | MVVM: `ViewModel` + `StateFlow` + `UiState` data класове |
| DI | Hilt |
| Навигация | Navigation Compose с type-safe routes (`@Serializable`) |
| Потребителски данни | Room (`favorites`, `notes`, `highlights` — същите колони като Apple/Linux) |
| Стари бази | четци върху `besedi_sqlite.db` (FTS4), `music_sqlite.db`, `molitvi/formuli/nauka/zavet`, `beinsabg_extra.db` |
| Списъци | Paging 3 (`PagingSource` върху SQLite, `LIMIT/OFFSET`) |
| Настройки | DataStore Preferences (размер на текста) |
| Импорт на данни | SAF (`OpenDocumentTree`) + `DocumentFile` — копира `.db` файловете в папката на приложението |

## Структура

```
app/src/main/java/bg/uzunov/probujdane/
  ProbujdaneApp.kt            @HiltAndroidApp
  MainActivity.kt             enableEdgeToEdge + Compose
  di/AppModule.kt             Room database + DAO
  data/
    DataFiles.kt              къде са базите (Android/data/bg.uzunov.probujdane/files)
    db/LegacyDb.kt            отваря старите SQLite бази само за четене
    db/UserDatabase.kt        Room: FavoriteEntity, NoteEntity, HighlightEntity + DAO
    Fts.kt                    FTS4 изрази, offsets(), откъс около попадение
    BesediRepository.kt       списък/страници, беседа, търсене
    ExtraRepository.kt        стар правопис (beseda_alt), SoundCloud записи
    UserRepository.kt         любими
    SettingsRepository.kt     DataStore
    model/Models.kt           BesediType (12), BesedaSummary, BesedaBlock, SearchMode, …
  ui/
    Routes.kt                 @Serializable маршрути
    AppNav.kt                 NavHost
    common/Components.kt      ScreenScaffold, HomeTile
    home/HomeScreen.kt        начало
    besedi/                   меню, списък (Paging 3), четец (SelectionContainer, стар правопис)
    search/                   търсене с 5 режима (всяка дума, точна фраза, близост, цялото слово, FTS)
    favorites/                любими
    settings/                 размер на текста
    import/                   импорт на .db файлове през SAF
```

## Данни на устройството

Базите живеят в `Android/data/bg.uzunov.probujdane/files/` (външната папка на приложението):

`besedi_sqlite.db`, `music_sqlite.db`, `molitvi_sqlite.db`, `formuli_sqlite.db`,
`nauka_vyzpitanie_sqlite.db`, `zavet_sqlite.db`, `beinsabg_extra.db`
(+ `beinsabg_extra_media/` за PDF нотите и картинките — следваща стъпка).

Потребителските данни (любими/бележки/маркери) са в `userdata_sqlite.db`, управлявана от Room.

Ако няма бази, началният екран показва съобщение и бутон „Импорт на данни“ (избираш папка с
`.db` файловете и приложението ги копира).

## Билд

```bash
export JAVA_HOME=~/jdk/jdk-21.0.13.1+2/Contents/Home
export ANDROID_HOME=~/Library/Android/sdk
cd android-kotlin
./gradlew --no-daemon assembleDebug
# APK: android-kotlin/app/build/outputs/apk/debug/app-debug.apk
```

## Направено (първи срез)

- Начало, „Беседи“ (12 типа), списък с Paging 3, четец с избираем текст
- Любими (Room), търсене с 5 режима, настройки за размер на текста
- Стар правопис като версия на беседата (`beseda_alt`, търсене и по линк — датите са по стар стил)
- SoundCloud записи към беседата (линкове)
- Импорт на базите през SAF

## Следва

- Картинки към беседите (`besedi_pictures/` / zip) + Coil
- Музика: `music_sqlite.db`, Media3 (ExoPlayer) + `MediaSessionService` (фон, слушалки),
  SoundCloud widget в lifecycle-aware WebView
- Книги: Науката, Завета, Библията на Учителя (съдържание)
- Библиотека (4 колекции от `beinsabg_extra.db`) + PDF ноти
- Бележки и маркери (схемата е готова в Room)
- Widget „беседа на деня“ (Glance), predictive back, adaptive layouts за таблети
- Тестове: Compose UI тестове + Gradle Managed Devices


## Състояние

Вж. [PROGRESS.md](PROGRESS.md) — какво е портнато от iOS/macOS и какво остава.

## Данни (не са в git)

`app/src/main/assets/besedi_sqlite.zip` и `beinsabg_extra.zip` не се пазят в git (над
1 GB). Свалят се от GitHub Release `data-2026-12-31.2` с `scripts/fetch-data.sh` от
корена на репото (вж. `data/manifest.json`); при билд задачата `checkDataAssets`
проверява, че са налице.

## Release билд

`./gradlew :app:assembleRelease` — APK-то се подписва с ключ, описан в
`android-kotlin/keystore.properties` (не е в git):

```properties
storeFile=/път/до/probujdane-release.jks
storePassword=…
keyAlias=probujdane
keyPassword=…
```

Ако файлът липсва, Gradle прави неподписан release APK (`app-release-unsigned.apk`).
