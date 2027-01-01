using System.IO.Compression;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

/// <summary>Формат на резервното копие (zip) — същият като в Android приложението.</summary>
public static class BackupFormat
{
    public const string Format = "probujdane-backup";
    public const int Version = 1;
    public const string ManifestEntry = "manifest.json";
    public const string DataEntry = "data.json";

    /// <summary>Сурови копия на потребителските файлове (за ръчно възстановяване, ако потрябва).</summary>
    public const string RawUserDb = "files/userdata_sqlite.db";
    public const string RawSettings = "files/settings.json";
    public const string RawPlaylistsDb = "files/playlists_sqlite.db";

    /// <summary>Защита от прекомерно големи записи (zip бомба).</summary>
    public const long MaxEntryBytes = 32L * 1024 * 1024;
}

public sealed class BackupManifest
{
    [JsonPropertyName("format")] public string Format { get; set; } = BackupFormat.Format;
    [JsonPropertyName("formatVersion")] public int FormatVersion { get; set; } = BackupFormat.Version;
    [JsonPropertyName("appVersion")] public string AppVersion { get; set; } = "";
    [JsonPropertyName("versionCode")] public int VersionCode { get; set; }
    [JsonPropertyName("createdAt")] public string CreatedAt { get; set; } = "";
    [JsonPropertyName("counts")] public BackupCounts Counts { get; set; } = new();
    [JsonPropertyName("contents")] public List<string> Contents { get; set; } = new();
}

public sealed class BackupCounts
{
    [JsonPropertyName("favorites")] public int Favorites { get; set; }
    [JsonPropertyName("notes")] public int Notes { get; set; }
    [JsonPropertyName("highlights")] public int Highlights { get; set; }
    [JsonPropertyName("playlists")] public int Playlists { get; set; }
}

public sealed class BackupFavorite
{
    [JsonPropertyName("kind")] public string Kind { get; set; } = "";
    [JsonPropertyName("ref")] public string Ref { get; set; } = "";
    [JsonPropertyName("title")] public string Title { get; set; } = "";
    [JsonPropertyName("subtitle")] public string Subtitle { get; set; } = "";
    [JsonPropertyName("createdAt")] public double CreatedAt { get; set; }
}

public sealed class BackupNote
{
    [JsonPropertyName("id")] public int Id { get; set; }
    [JsonPropertyName("kind")] public string Kind { get; set; } = "";
    [JsonPropertyName("ref")] public string Ref { get; set; } = "";
    [JsonPropertyName("title")] public string Title { get; set; } = "";
    [JsonPropertyName("body")] public string Body { get; set; } = "";
    [JsonPropertyName("createdAt")] public double CreatedAt { get; set; }
    [JsonPropertyName("updatedAt")] public double UpdatedAt { get; set; }
}

public sealed class BackupHighlight
{
    [JsonPropertyName("id")] public int Id { get; set; }
    [JsonPropertyName("kind")] public string Kind { get; set; } = "";
    [JsonPropertyName("ref")] public string Ref { get; set; } = "";
    [JsonPropertyName("title")] public string Title { get; set; } = "";
    [JsonPropertyName("block")] public int Block { get; set; }
    [JsonPropertyName("start")] public int Start { get; set; }
    [JsonPropertyName("length")] public int Length { get; set; }
    [JsonPropertyName("text")] public string Text { get; set; } = "";
    [JsonPropertyName("color")] public string Color { get; set; } = "";
    [JsonPropertyName("note")] public string Note { get; set; } = "";
    [JsonPropertyName("createdAt")] public double CreatedAt { get; set; }
    [JsonPropertyName("updatedAt")] public double UpdatedAt { get; set; }
}

public sealed class BackupPlaylist
{
    [JsonPropertyName("id")] public int Id { get; set; }
    [JsonPropertyName("name")] public string Name { get; set; } = "";
    [JsonPropertyName("songs")] public List<int> Songs { get; set; } = new();
    [JsonPropertyName("playTypes")] public List<int> PlayTypes { get; set; } = new();
}

public sealed class BackupSettings
{
    [JsonPropertyName("textSize")] public int TextSize { get; set; } = 18;
    [JsonPropertyName("viewMode")] public string ViewMode { get; set; } = "scroll";
    [JsonPropertyName("twoPage")] public bool TwoPage { get; set; }
    [JsonPropertyName("bookVolumeKeys")] public bool BookVolumeKeys { get; set; } = true;
}

public sealed class BackupData
{
    [JsonPropertyName("favorites")] public List<BackupFavorite> Favorites { get; set; } = new();
    [JsonPropertyName("notes")] public List<BackupNote> Notes { get; set; } = new();
    [JsonPropertyName("highlights")] public List<BackupHighlight> Highlights { get; set; } = new();
    [JsonPropertyName("playlists")] public List<BackupPlaylist> Playlists { get; set; } = new();
    [JsonPropertyName("settings")] public BackupSettings Settings { get; set; } = new();
}

/// <summary>Резултат от създаване на резервно копие.</summary>
public sealed record BackupSaveResult(bool Ok, string Message, long Bytes, int Favorites, int Notes, int Highlights, int Playlists);

/// <summary>Резултат от проверка на файл (преди потвърждение за възстановяване).</summary>
public sealed record BackupInspectResult(bool Ok, string Message, BackupManifest? Manifest, BackupData? Data);

/// <summary>Резултат от възстановяване.</summary>
public sealed record BackupRestoreResult(bool Ok, string Message, int Favorites, int Notes, int Highlights, int Playlists);

/// <summary>
/// Резервно копие и възстановяване на потребителските данни и настройки във файл (zip):
/// любими, бележки, маркери (<c>userdata_sqlite.db</c>), плейлисти (<c>playlists_sqlite.db</c>)
/// и настройки (<c>settings.json</c>). Без вградените бази, музиката и картинките.
/// В архива: <c>manifest.json</c> (описание), <c>data.json</c> (данните в четив вид) и
/// <c>files/…</c> (сурови копия на файловете). Съвместим с Android копията.
/// </summary>
public static class BackupService
{
    private static readonly JsonSerializerOptions Json = new()
    {
        WriteIndented = true,
        PropertyNameCaseInsensitive = true,
        Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    };

    /// <summary>Име на файла по подразбиране: <c>probujdane-backup-ГГГГ-ММ-ДД</c>.</summary>
    public static string DefaultFileName(DateTime? now = null) =>
        $"probujdane-backup-{(now ?? DateTime.Now):yyyy-MM-dd}";

    // MARK: - Създаване

    public static BackupSaveResult Create(string path)
    {
        try
        {
            CheckpointUserDb();
            var data = Snapshot();
            var manifest = new BackupManifest
            {
                Format = BackupFormat.Format,
                FormatVersion = BackupFormat.Version,
                AppVersion = AppInfo.Version,
                VersionCode = 0,
                CreatedAt = DateTimeOffset.Now.ToString("yyyy-MM-ddTHH:mm:sszzz"),
                Counts = new BackupCounts
                {
                    Favorites = data.Favorites.Count,
                    Notes = data.Notes.Count,
                    Highlights = data.Highlights.Count,
                    Playlists = data.Playlists.Count
                },
                Contents = new List<string>
                {
                    BackupFormat.ManifestEntry, BackupFormat.DataEntry,
                    BackupFormat.RawUserDb, BackupFormat.RawSettings, BackupFormat.RawPlaylistsDb
                }
            };

            var full = Path.GetFullPath(path);
            var dir = Path.GetDirectoryName(full);
            if (!string.IsNullOrEmpty(dir))
            {
                Directory.CreateDirectory(dir);
            }
            if (File.Exists(full))
            {
                File.Delete(full);
            }

            using (var fs = new FileStream(full, FileMode.Create, FileAccess.Write))
            using (var zip = new ZipArchive(fs, ZipArchiveMode.Create))
            {
                WriteText(zip, BackupFormat.ManifestEntry, JsonSerializer.Serialize(manifest, Json));
                WriteText(zip, BackupFormat.DataEntry, JsonSerializer.Serialize(data, Json));
                CopyFile(zip, BackupFormat.RawUserDb, Path.Combine(DataPaths.UserDirectory, "userdata_sqlite.db"));
                CopyFile(zip, BackupFormat.RawSettings, Path.Combine(DataPaths.UserDirectory, "settings.json"));
                CopyFile(zip, BackupFormat.RawPlaylistsDb, DataPaths.Database("playlists_sqlite.db"));
            }

            var bytes = new FileInfo(full).Length;
            return new BackupSaveResult(true,
                $"Резервното копие е записано ({SizeText(bytes)}).",
                bytes, data.Favorites.Count, data.Notes.Count, data.Highlights.Count, data.Playlists.Count);
        }
        catch (Exception ex)
        {
            return new BackupSaveResult(false, $"Грешка при резервното копие: {ex.Message}", 0, 0, 0, 0, 0);
        }
    }

    /// <summary>Съдържанието на потребителските данни (за копие или проверка).</summary>
    private static BackupData Snapshot()
    {
        var users = new UserStore();
        var settings = AppSettings.Load();
        return new BackupData
        {
            Favorites = users.Favorites().Select(f => new BackupFavorite
            {
                Kind = f.Kind, Ref = f.Ref, Title = f.Title, Subtitle = f.Subtitle, CreatedAt = f.CreatedAt
            }).ToList(),
            Notes = users.Notes().Select(n => new BackupNote
            {
                Id = n.Id, Kind = n.Kind, Ref = n.Ref, Title = n.Title, Body = n.Body,
                CreatedAt = n.CreatedAt, UpdatedAt = n.UpdatedAt
            }).ToList(),
            Highlights = users.Highlights().Select(h => new BackupHighlight
            {
                Id = h.Id, Kind = h.Kind, Ref = h.Ref, Title = h.Title, Block = h.Block, Start = h.Start,
                Length = h.Length, Text = h.Text, Color = h.Color, Note = h.Note,
                CreatedAt = h.CreatedAt, UpdatedAt = h.UpdatedAt
            }).ToList(),
            Playlists = new MusicStore().Playlists().Select(p => new BackupPlaylist
            {
                Id = p.Id, Name = p.Name, Songs = p.Songs.ToList(), PlayTypes = p.PlayTypes.ToList()
            }).ToList(),
            Settings = new BackupSettings
            {
                TextSize = settings.TextSize,
                ViewMode = settings.ViewMode,
                TwoPage = settings.TwoPage,
                BookVolumeKeys = true
            }
        };
    }

    /// <summary>Записва WAL съдържанието в основния файл, за да е цялостно копието на базата.</summary>
    private static void CheckpointUserDb()
    {
        try
        {
            var path = Path.Combine(DataPaths.UserDirectory, "userdata_sqlite.db");
            if (!File.Exists(path))
            {
                return;
            }
            using var c = new SqliteConnection(new SqliteConnectionStringBuilder
            {
                DataSource = path,
                Mode = SqliteOpenMode.ReadWrite
            }.ToString());
            c.Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "PRAGMA wal_checkpoint(TRUNCATE)";
            cmd.ExecuteNonQuery();
        }
        catch
        {
            // ако не стане — копието пак се прави
        }
    }

    private static void WriteText(ZipArchive zip, string name, string text)
    {
        var entry = zip.CreateEntry(name, CompressionLevel.Optimal);
        using var s = entry.Open();
        using var w = new StreamWriter(s, new System.Text.UTF8Encoding(false));
        w.Write(text);
    }

    private static void CopyFile(ZipArchive zip, string entryName, string path)
    {
        try
        {
            if (!File.Exists(path))
            {
                return;
            }
            var entry = zip.CreateEntry(entryName, CompressionLevel.Optimal);
            using var dst = entry.Open();
            using var src = File.OpenRead(path);
            src.CopyTo(dst);
        }
        catch
        {
            // суровите копия не са задължителни — данните са в data.json
        }
    }

    // MARK: - Четене и проверка (преди потвърждение)

    /// <summary>Проверява файла и връща какво съдържа (без да променя нищо).</summary>
    public static BackupInspectResult Inspect(string path)
    {
        try
        {
            if (!File.Exists(path))
            {
                return Invalid("Файлът не е намерен.");
            }

            var head = new byte[2];
            using (var fs = File.OpenRead(path))
            {
                if (fs.Read(head, 0, 2) < 2)
                {
                    return Invalid("Файлът е празен.");
                }
            }

            if (head[0] == 0x50 && head[1] == 0x4B) // „PK“ — zip архив
            {
                using var zip = ZipFile.OpenRead(path);
                var manifestEntry = zip.GetEntry(BackupFormat.ManifestEntry);
                if (manifestEntry == null)
                {
                    return Invalid("Това не е резервно копие на „Пробуждане“.");
                }
                BackupManifest? manifest;
                try
                {
                    manifest = JsonSerializer.Deserialize<BackupManifest>(ReadEntry(manifestEntry), Json);
                }
                catch (Exception)
                {
                    return Invalid("Файлът е повреден (описание на копието).");
                }
                if (manifest == null || manifest.Format != BackupFormat.Format)
                {
                    return Invalid("Това не е резервно копие на „Пробуждане“.");
                }
                if (manifest.FormatVersion > BackupFormat.Version)
                {
                    return Invalid("Копието е направено с по-нова версия на приложението. Обновете приложението и опитайте пак.");
                }

                var dataEntry = zip.GetEntry(BackupFormat.DataEntry);
                if (dataEntry == null)
                {
                    return Invalid("Копието не съдържа данни.");
                }
                BackupData? data;
                try
                {
                    data = JsonSerializer.Deserialize<BackupData>(ReadEntry(dataEntry), Json);
                }
                catch (Exception)
                {
                    return Invalid("Файлът е повреден (данните не могат да се прочетат).");
                }
                if (data == null)
                {
                    return Invalid("Файлът е повреден (данните не могат да се прочетат).");
                }
                return new BackupInspectResult(true, Summary(manifest, data), manifest, data);
            }

            // Чист JSON (data.json) — за ръчно направени копия.
            var text = File.ReadAllText(path);
            if (text.Contains("\"formatVersion\"") && !text.Contains("\"textSize\""))
            {
                return Invalid("Това е само описанието на копието, а не данните. Изберете .zip файла.");
            }
            BackupData? plain;
            try
            {
                plain = JsonSerializer.Deserialize<BackupData>(text, Json);
            }
            catch (Exception)
            {
                return Invalid("Това не е резервно копие на „Пробуждане“.");
            }
            if (plain == null)
            {
                return Invalid("Това не е резервно копие на „Пробуждане“.");
            }
            var m = new BackupManifest
            {
                CreatedAt = "",
                AppVersion = "",
                Counts = new BackupCounts
                {
                    Favorites = plain.Favorites.Count,
                    Notes = plain.Notes.Count,
                    Highlights = plain.Highlights.Count,
                    Playlists = plain.Playlists.Count
                }
            };
            return new BackupInspectResult(true, Summary(m, plain), m, plain);
        }
        catch (Exception ex)
        {
            return Invalid($"Не мога да прочета файла: {ex.Message}");
        }
    }

    private static BackupInspectResult Invalid(string message) => new(false, message, null, null);

    private static byte[] ReadEntry(ZipArchiveEntry entry)
    {
        using var s = entry.Open();
        using var ms = new MemoryStream();
        var buf = new byte[1 << 16];
        int n;
        while ((n = s.Read(buf, 0, buf.Length)) > 0)
        {
            ms.Write(buf, 0, n);
            if (ms.Length > BackupFormat.MaxEntryBytes)
            {
                throw new IOException("записът в архива е твърде голям");
            }
        }
        return ms.ToArray();
    }

    private static string Summary(BackupManifest manifest, BackupData data)
    {
        var when = "";
        if (!string.IsNullOrWhiteSpace(manifest.CreatedAt) &&
            DateTimeOffset.TryParse(manifest.CreatedAt, out var dto))
        {
            when = dto.ToLocalTime().ToString("dd.MM.yyyy HH:mm");
        }
        var line = when.Length > 0 ? $"Резервно копие от {when}" : "Резервно копие";
        if (!string.IsNullOrWhiteSpace(manifest.AppVersion))
        {
            line += $" (версия {manifest.AppVersion})";
        }
        return $"{line}.\nСъдържа: любими {data.Favorites.Count}, бележки {data.Notes.Count}, " +
               $"маркери {data.Highlights.Count}, плейлисти {data.Playlists.Count}.";
    }

    // MARK: - Възстановяване

    /// <summary>Заменя любимите, бележките, маркерите, плейлистите и настройките с тези от копието.</summary>
    public static BackupRestoreResult Restore(BackupData data)
    {
        try
        {
            var users = new UserStore();
            users.ReplaceAll(
                data.Favorites.Select(f => new Favorite(f.Kind, f.Ref, f.Title, f.Subtitle, f.CreatedAt)).ToList(),
                data.Notes.Select(n => new UserNote(n.Id, n.Kind, n.Ref, n.Title, n.Body, n.CreatedAt, n.UpdatedAt)).ToList(),
                data.Highlights.Select(h => new Highlight(h.Id, h.Kind, h.Ref, h.Title, h.Block, h.Start, h.Length,
                    h.Text, h.Color, h.Note, h.CreatedAt, h.UpdatedAt)).ToList());

            if (data.Playlists.Count > 0)
            {
                MusicStore.ReplacePlaylists(data.Playlists.Select(p =>
                    new Playlist(p.Id, p.Name ?? "", p.Songs.ToArray(), p.PlayTypes.ToArray())));
            }

            if (data.Settings != null)
            {
                var s = AppSettings.Load();
                s.TextSize = Math.Clamp(data.Settings.TextSize, 14, 30);
                s.ViewMode = string.Equals(data.Settings.ViewMode, "book", StringComparison.OrdinalIgnoreCase)
                    ? "book"
                    : "scroll";
                s.TwoPage = data.Settings.TwoPage;
                s.Save();
            }

            return new BackupRestoreResult(true,
                $"Възстановено: любими {data.Favorites.Count}, бележки {data.Notes.Count}, " +
                $"маркери {data.Highlights.Count}, плейлисти {data.Playlists.Count}.",
                data.Favorites.Count, data.Notes.Count, data.Highlights.Count, data.Playlists.Count);
        }
        catch (Exception ex)
        {
            return new BackupRestoreResult(false, $"Грешка при възстановяването: {ex.Message}", 0, 0, 0, 0);
        }
    }

    /// <summary>Човешки вид на размера: „12 KB“, „1,4 MB“.</summary>
    public static string SizeText(long bytes)
    {
        if (bytes < 1024)
        {
            return $"{bytes} B";
        }
        if (bytes < 1024 * 1024)
        {
            return $"{bytes / 1024.0:0.#} KB";
        }
        return $"{bytes / (1024.0 * 1024.0):0.#} MB";
    }
}
