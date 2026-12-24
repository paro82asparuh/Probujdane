# Модел на данните

Всички бази са в `Probujdane/Data/` на устройството (Application Support), разопаковани от
`besedi_sqlite.zip` (422 MB → 691 MB). Всяка база е **една таблица `table1`**.
`besedi_sqlite.db`, `formuli_sqlite.db`, `molitvi_sqlite.db`, `music_sqlite.db`,
`nauka_vyzpitanie_sqlite.db`, `zavet_sqlite.db` са FTS4 виртуални таблици
(`CREATE VIRTUAL TABLE table1 USING fts4 (...)`), т.е. поддържат `MATCH` и `offsets(table1)`.

## 1. `besedi_sqlite.db` — беседи

149 колони, 4 934 реда (3 950 `Variant='1'`; 984 втори варианти `Variant='2'`).

Порядък на колоните:

| Индекс | Колона | Стойност |
|---|---|---|
| 0 | `Link` | `http://beinsa.bg/beseda.php?id=N` — оригинал |
| 1 | `Variant` | `'1'` или `'2'` — вариант на беседата (една и съща дата, различен текст) |
| 2–5 | `Type_1` … `Type_4` | тип; беседата може да е в няколко типа; празно = няма |
| 6 | `Name` | заглавие |
| 7 | `Location` | място („София“, „Варна“…) |
| 8 | `Day_of_Month` | ден `1`–`31` (string) |
| 9 | `Month_` | месец `1`–`12` (string) |
| 10 | `Year_` | година `1897`–`1944` (string) |
| 11 | `Day_in_Week` | 0–6 (string, празно често) |
| 12 | `Hour_` | час (string, може празно) |
| 13 | `Number_of_Images` | `0`–`68` |
| 14,16,…,148 | `Text1`, `Text2`, … `Text68` | текстови секции (plain text) |
| 15,17,…,149 | `Image1`, `Image2`, … `Image67` | оригинално име на картинка (напр. `Pages%20from%20Verigata-4.jpg`) |

Ред на показване: `Text1, Image1, Text2, Image2, … Text(N+1)` където `N = Number_of_Images`.
Ако `N = 0` → само `Text1`. Ако `N = 2` → Text1, Image1, Text2, Image2, Text3.

Име на файла с картинката: оригиналното име се преобразува (виж `readme.txt` и
`BesedaActivity`) — `-` → `_dash_`, `.` (средно) → `_dot_`, интервал/`%20` → `_s0p_`,
`(` → `_obrack_`, `)` → `_cbrack_`, `+` → `_plus_`, `,` → `_comma_`, префикс `img_probuj_`,
разширение `.jpg`; файлът е в `besedi_pictures/`. Пример: `Pages%20from%20Verigata-4.jpg` →
`img_probuj_Pages_s0p_from_s0p_Verigata_dash_4.jpg`.

Типове (`Type_1..4`) и брой беседи с `Variant='1'`:

| Тип | Брой |
|---|---|
| Неделни беседи | 1 025 |
| Общ Окултен клас | 924 |
| Младежки окултен клас | 828 |
| Утрини Слова | 450 |
| Съборни беседи | 433 |
| Извънредни беседи | 312 |
| Рилски беседи | 233 |
| Беседи пред сестрите | 37 |
| Последното Слово | 31 |
| Младежки събори | 25 |
| Клас на Добродетелите | 19 |
| Беседи пред ръководителите | 17 |

(+ 4 реда с празен `Type_1`.)

Заявки (използвани в приложението):

```sql
-- списък по тип
SELECT Link, Name, Day_of_Month, Month_, Year_
FROM table1 WHERE Variant='1'
  AND (Type_1=? OR Type_2=? OR Type_3=? OR Type_4=?)
ORDER BY CAST(Year_ AS int), CAST(Month_ AS int), CAST(Day_of_Month AS int);

-- една беседа (всички варианти)
SELECT * FROM table1
WHERE Link=? AND Year_=? AND Month_=? AND Day_of_Month=?
ORDER BY CAST(Variant AS int);

-- пълнотекстово търсене с отмествания
SELECT offsets(table1) AS offs, Link, Variant, Name, Day_of_Month, Month_, Year_,
       Text1, Text2, … Text68
FROM table1 WHERE table1 MATCH ?
ORDER BY CAST(length(offs) AS int) DESC LIMIT 50;

-- търсене в една беседа
SELECT offsets(table1) AS offs, …
FROM table1
WHERE Link=? AND Year_=? AND Month_=? AND Day_of_Month=? AND Variant=?
  AND table1 MATCH ?
ORDER BY CAST(length(offs) AS int) DESC LIMIT 50;
```

`offsets(table1)` връща низ от групи от 4 числа: `колона брой_термини позиция_байт дължина_байт`
(байтове в UTF-8!). Колона 6 = `Name`; колони ≥ 14 и четни = `TextN` (Text1 = 14, Text2 = 16 …).

При `MATCH` текстът е UTF-8; в Swift трябва да преобразуваш байтовите отмествания към
`String.Index` през UTF-8 view, не към `Character` отместване.

## 2. `formuli_sqlite.db` — формули

`table1` (FTS4): `ID`, `Title`, `Text`. 88 реда. `ID` е число (низ).

## 3. `molitvi_sqlite.db` — молитви

`table1` (FTS4): `ID`, `Title`, `Text`. 68 реда. ID 1 = „Господнята молитва“.

## 4. `music_sqlite.db` — музика

`ID, Title, Text, Type_, Vocal_File_Name, Instrumental_File_Name, Vocal_File_Link,
Instrumental_File_Link, Files_Downloaded` — 170 реда, `ID` 1..170.

- `Type_` = `'Songs'` (149) или `'Panevrtimia'` (21) — ID 150..170.
- `Vocal_File_Name` / `Instrumental_File_Name` — име на mp3; 24 песни нямат вокал
  (само инструментал), 17 реда нямат инструментал.
- Файловете са в `Pesni/` (песни) и `Panevritmia/` (паневритмия).
  За паневритмия вокалът е `01_Purwi_den_na_proletta.mp3`, а инструменталът е
  `Panevritmia_01_Parviat_den_na_proletta.mp3` (различни имена — ползвай колоната, не
  преобразуване на името).
- `Vocal_File_Link` / `Instrumental_File_Link` — Dropbox URL-и (126 реда). **Не се ползват в
  iOS порта** — всичко е в архива. `Files_Downloaded` — Android флаг, игнорира се.

`Text` е текстът на песента (за търсене в музикалните текстове).

Вградени плейлисти (от `playlistsDBhelperWriter.java`):

| ID | Име | Songs | PlayType |
|---|---|---|---|
| 1 | Паневритмия | `150 151 … 170` | `1` (вокал) |
| 2 | Паневритмия Инструментал | `150 151 … 170` | `2` (инструментал) |

Потребителските плейлисти в iOS се пазят в собствена SQLite база
`playlists_sqlite.db` със същата схема: `table1 (ID, Name, Songs, PlayType)`;
`Songs` = списък ID-та, разделени с интервал; `PlayType` = списък от `1` (вокал) /
`2` (инструментал) / `3` (само вокал) със същата дължина.

## 5. `nauka_vyzpitanie_sqlite.db` — „Науката и възпитанието“

`ID, Chapter_Level, Chapter_Title, Chapter_Content, Chapter_Indentation` — 68 реда.
`Chapter_Level` 1–5 (йерархия), `Chapter_Indentation` = `Center`, `Left`, `Right`
(оформление на абзаца). Първи ред: „НАУКАТА И ВЪЗПИТАНИЕТО“ / „НАЧАЛАТА НА ЧОВЕШКИЯ ЖИВОТ
от Петър К. Дънов“.

## 6. `zavet_sqlite.db` — „Завета на цветните лъчи на светлината“

`ID, Chapter, Level, Color, Left_Text, Center_Text, Right_Text, Center_Bold` — 615 реда.

- `Level` (`'0'`, `'1'`, `'2'`): 0 = заглавие на книгата, 1 = раздел, 2 = ред.
- `Color` (11 стойности) → фон/текст (от `colors.xml`):

| Color | Фон | Текст |
|---|---|---|
| Red | `#FE5050` | `#0000C0` |
| Pink | `#FFAED7` | `#0000C0` |
| Orange | `#FF7F00` | `#0000C0` |
| Yellow | `#FFFF82` | `#0000C0` |
| Green | `#6CED6C` | `#0000C0` |
| Blue | `#63B1FF` | `#0000C0` |
| Purple | `#785CB4` | `#FFFFCC` |
| Amethyst | `#D1B3FF` | `#0000C0` |
| Diamant | `#FFFFFF` | `#0000C0` |
| Bright | `#FFFFFF` | `#0000C0` |
| White | `#FFFFFF` | `#0000C0` |

- `Center_Bold='1'` → центърът е bold italic.
- Колоните са три: лява (често празна), център (стих), дясна (препратка, напр. `Гал.5:22,23`).

## 7. Файлове в `besedi_pictures/`

2 699 jpg файла. Малки (средно ~5 KB). Имена `img_probuj_*.jpg`; декодират се от
`ImageN` колоната по правилото по-горе.

## Размери и бьджет за iOS

| Компонент | Разопакован | Бележка |
|---|---|---|
| беседи DB | 341 MB | FTS4, чита се директно от файл |
| картинки | ~15 MB | 2 699 файла |
| музика | ~330 MB | 89 mp3 |
| останали DB | 1.4 MB | |
| **общо** | **691 MB** | zip 422 MB |

Свалянето на 422 MB при първи старт е тежко; за iOS се предвижда:
1) download с прогрес + доказване на цялост (размер + опит за `PRAGMA integrity_check`), 2)
извличане на място, 3) изключване от iCloud backup (`isExcludedFromBackup = true`).
Алтернатива за бъдеще: хостване на отделни файлове (DB / музика / картинки) за частично
сваляне — виж `PORT-PLAN.md`, фаза 4.
