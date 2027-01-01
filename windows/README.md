# Windows (x64)

**Версия 2026-12-31:** стартиран е Windows клиент с паритет — същият Avalonia UI като
Linux версията (`linux/Probujdane.Linux`, споделя `Probujdane.Core`), публикуван за
`win-x64` като self-contained .NET 8.

## Билд (локално на ClawBox)

```bash
export DOTNET_ROOT=$HOME/.dotnet PATH=$HOME/.dotnet:$PATH
cd linux
dotnet publish Probujdane.Linux/Probujdane.Linux.csproj -c Release -r win-x64 \
  --self-contained true -o /tmp/pd-win-pub
```
- Изходът е `Probujdane.exe` + dll-и (94 MB, без .NET инсталация на Windows).
- Данни: копирай `besedi_sqlite.zip` + `beinsabg_extra.zip` в `<изход>/data/` — при първо
  стартиране `Probujdane.Core.DataBootstrap` ги разопакова в `%LOCALAPPDATA%\Probujdane\data\`.
- Пътища: на Windows `DataPaths` ползва `%LOCALAPPDATA%\Probujdane\{data,user}`
  (на Linux — `~/.local/share/Probujdane`).

## Функции (паритет с iOS/Linux)

Беседи (12 типа), търсене (5 режима × 8 източника, „Навсякъде“ с групирани резултати), музика
(песни/паневритмия, SoundCloud, ноти PDF), книги (Науката, Завета), библиотека (4 колекции +
Библия TOC), любими, бележки и маркери, търсене в беседата, нощен режим, Великата майка, стар
правопис, резервно копие и възстановяване (`.zip`), „За приложението“ (Версия + beinsadouno.org
+ „Това е Windows порт…“ + благодарност).

## Бъдещо: WinUI 3

Нативният WinUI 3 порт (виж [docs/STRATEGY.md](../docs/STRATEGY.md), раздел 3) остава
като отделна задача — иска Windows машина/CI (`windows-latest`). Сегашният Windows
клиент е Avalonia (същия код като Linux) — работи без инсталация, неподписан (SmartScreen
предупреждение: More info → Run anyway).

## Дистрибуция

`Clawbox Media/Probujdane-Windows/release/v1_2026-12-31_2030_windows-x64-avalonia-with-all-data/`
(`Probujdane-Windows-x64-2026-12-31.zip`, 1.4 GB, с `data/` вътре).
