using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

/// <summary>
/// Допълнителните колекции от архива на BeinsaBG (<c>beinsabg_extra.db</c>):
/// Свещени думи на Учителя, ноти към песните, Библията на Учителя, стар правопис.
/// Същата схема като в Apple портовете и Android.
/// </summary>
public sealed class ExtraStore
{
    public sealed record Collection(string Id, string Title, int ItemsCount);

    public sealed record Item(int Id, string Collection, string SourceId, string Title, string Subtitle, int Ord);

    public sealed record TextBlock(int VariantNo, string Heading, string Body);

    public sealed record MediaItem(string Path, int Bytes);

    public sealed record TocRow(string Section, string Book, int Page, int ItemId);

    public sealed record AudioLink(string Url, string Label, double? Duration);

    private readonly string _dbPath;

    public ExtraStore(string? dbPath = null)
    {
        _dbPath = dbPath ?? DataPaths.ExtraDatabase;
    }

    /// <summary>Има ли изобщо допълнителната база.</summary>
    public static bool Available => File.Exists(DataPaths.ExtraDatabase);

    private SqliteConnection Open()
    {
        var c = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = _dbPath,
            Mode = SqliteOpenMode.ReadOnly
        }.ToString());
        c.Open();
        return c;
    }

    // MARK: - Колекции

    public List<Collection> Collections()
    {
        var list = new List<Collection>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = "SELECT id, title, items_count FROM collections ORDER BY rowid";
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new Collection(r.GetString(0), r.GetString(1), r.GetInt32(2)));
        }
        return list;
    }

    // MARK: - Елементи

    public List<Item> Items(string collection)
    {
        var list = new List<Item>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT id, collection, source_id, COALESCE(title,''), COALESCE(subtitle,''), COALESCE(ord,0)
            FROM items WHERE collection=$c ORDER BY ord, source_id
            """;
        cmd.Parameters.AddWithValue("$c", collection);
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new Item(r.GetInt32(0), r.GetString(1), r.GetString(2), r.GetString(3), r.GetString(4),
                r.GetInt32(5)));
        }
        return list;
    }

    public Item? ItemById(int id)
    {
        if (!File.Exists(_dbPath)) return null;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT id, collection, source_id, COALESCE(title,''), COALESCE(subtitle,''), COALESCE(ord,0)
            FROM items WHERE id=$id LIMIT 1
            """;
        cmd.Parameters.AddWithValue("$id", id);
        using var r = cmd.ExecuteReader();
        return r.Read()
            ? new Item(r.GetInt32(0), r.GetString(1), r.GetString(2), r.GetString(3), r.GetString(4), r.GetInt32(5))
            : null;
    }

    public List<TextBlock> Texts(int itemId)
    {
        var list = new List<TextBlock>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT variant_no, COALESCE(heading,''), COALESCE(body,'') FROM texts
            WHERE item_id=$id ORDER BY variant_no, id
            """;
        cmd.Parameters.AddWithValue("$id", itemId);
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new TextBlock(r.GetInt32(0), r.GetString(1), r.GetString(2)));
        }
        return list;
    }

    public List<MediaItem> Media(int itemId)
    {
        var list = new List<MediaItem>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = "SELECT path, COALESCE(bytes,0) FROM media WHERE item_id=$id AND path IS NOT NULL ORDER BY id";
        cmd.Parameters.AddWithValue("$id", itemId);
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new MediaItem(r.GetString(0), r.GetInt32(1)));
        }
        return list;
    }

    // MARK: - Ноти към песните

    /// <summary>Относителен път до PDF нотите за песен (по ID в <c>music_sqlite.db</c>).</summary>
    public string? NotesMediaPath(int songId)
    {
        if (!File.Exists(_dbPath)) return null;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT m.path FROM song_notes sn
            JOIN items i ON i.collection='noti' AND i.source_id = sn.noti_source_id
            JOIN media m ON m.item_id = i.id
            WHERE sn.song_id=$id AND lower(m.path) LIKE '%.pdf'
            LIMIT 1
            """;
        cmd.Parameters.AddWithValue("$id", songId);
        using var r = cmd.ExecuteReader();
        return r.Read() ? r.GetString(0) : null;
    }

    /// <summary>Ноти, които не са вързани към песен с аудио.</summary>
    public List<Item> NotesOnlyItems()
    {
        var list = new List<Item>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT id, collection, source_id, COALESCE(title,''), COALESCE(subtitle,''), COALESCE(ord,0)
            FROM items
            WHERE collection='noti'
              AND source_id NOT IN (SELECT noti_source_id FROM song_notes)
            ORDER BY ord, source_id
            """;
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new Item(r.GetInt32(0), r.GetString(1), r.GetString(2), r.GetString(3), r.GetString(4),
                r.GetInt32(5)));
        }
        return list;
    }

    // MARK: - Търсене (FTS5)

    /// <summary>Търсене в допълнителните текстове.</summary>
    public List<(Item Item, string Body)> Search(string query, SearchMode mode = SearchMode.EveryWord, int limit = 50)
    {
        var hits = new List<(Item, string)>();
        if (!File.Exists(_dbPath)) return hits;
        var expr = SearchSyntax.Expression(query, mode);
        if (expr.Length == 0) return hits;

        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT i.id, i.collection, i.source_id, COALESCE(i.title,''), COALESCE(i.subtitle,''),
                   COALESCE(i.ord,0), COALESCE(t.body,'')
            FROM search_fts f
            JOIN texts t ON t.id = f.rowid
            JOIN items i ON i.id = t.item_id
            WHERE search_fts MATCH $q
            ORDER BY rank
            LIMIT $limit
            """;
        cmd.Parameters.AddWithValue("$q", expr);
        cmd.Parameters.AddWithValue("$limit", limit);
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            hits.Add((new Item(r.GetInt32(0), r.GetString(1), r.GetString(2), r.GetString(3), r.GetString(4),
                r.GetInt32(5)), r.GetString(6)));
        }
        return hits;
    }

    /// <summary>Колко текста в библиотеката съдържат заявката (общ брой, без ограничение).</summary>
    public int CountMatches(string query, SearchMode mode = SearchMode.EveryWord)
    {
        try
        {
            if (!File.Exists(_dbPath)) return 0;
            var expr = SearchSyntax.Expression(query, mode);
            if (expr.Length == 0) return 0;
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT COUNT(*) FROM search_fts WHERE search_fts MATCH $q";
            cmd.Parameters.AddWithValue("$q", expr);
            return Convert.ToInt32(cmd.ExecuteScalar() ?? 0);
        }
        catch
        {
            return 0;
        }
    }

    // MARK: - Стар правопис като версия на беседа

    /// <summary>star_source_id за беседа (или null, ако няма стар правопис).
    /// Клиентите подават реф във вид <c>link|година|месец|ден</c>.
    /// В експорта двете колони са разменени (beseda_ref = номера на стария източник,
    /// star_source_id = рефът), а и датите в стария правопис са по стар стил (13 дни
    /// разлика), затова първо търсим точно, после по линка без датата.</summary>
    public string? StarSourceId(string besedaRef)
    {
        if (!File.Exists(_dbPath)) return null;
        var link = besedaRef.Split('|')[0];
        string? found = null;
        using var c = Open();
        using (var cmd = c.CreateCommand())
        {
            cmd.CommandText = "SELECT star_source_id FROM beseda_alt WHERE beseda_ref=$r LIMIT 1";
            cmd.Parameters.AddWithValue("$r", besedaRef);
            using var r = cmd.ExecuteReader();
            if (r.Read()) found = r.GetString(0);
        }
        if (found == null)
        {
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT beseda_ref FROM beseda_alt WHERE star_source_id=$r LIMIT 1";
            cmd.Parameters.AddWithValue("$r", besedaRef);
            using var r = cmd.ExecuteReader();
            if (r.Read()) found = r.GetString(0);
        }
        if (found == null && link.Length > 0)
        {
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT beseda_ref FROM beseda_alt WHERE star_source_id LIKE $l LIMIT 1";
            cmd.Parameters.AddWithValue("$l", link + "|%");
            using var r = cmd.ExecuteReader();
            if (r.Read()) found = r.GetString(0);
        }
        if (found == null) return null;
        return Resolve(found);

        // ако върнатото е реф (съдържа |), значи колоните са в обратния ред
        string? Resolve(string value)
        {
            if (!value.Contains('|')) return value;
            using var cmd2 = c.CreateCommand();
            cmd2.CommandText = "SELECT beseda_ref FROM beseda_alt WHERE star_source_id=$r LIMIT 1";
            cmd2.Parameters.AddWithValue("$r", value);
            using var r2 = cmd2.ExecuteReader();
            return r2.Read() ? r2.GetString(0) : null;
        }
    }

    /// <summary>Текстът в стар правопис за беседа (по нейния линк).</summary>
    public string StarTextForBeseda(string besedaRef)
    {
        var sid = StarSourceId(besedaRef);
        return sid == null ? "" : StarText(sid);
    }

    public string StarText(string sourceId)
    {
        if (!File.Exists(_dbPath)) return "";
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT COALESCE(t.body,'') FROM texts t
            JOIN items i ON i.id = t.item_id
            WHERE i.collection='star_pravopis' AND i.source_id=$s
            ORDER BY t.variant_no, t.id LIMIT 1
            """;
        cmd.Parameters.AddWithValue("$s", sourceId);
        using var r = cmd.ExecuteReader();
        return r.Read() ? r.GetString(0) : "";
    }

    // MARK: - Библията на Учителя

    public List<TocRow> BibleToc()
    {
        var list = new List<TocRow>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT b.section, b.book, b.page, COALESCE(i.id, -1)
            FROM bible_toc b
            LEFT JOIN items i ON i.collection='bible_uchitelya'
                 AND i.source_id = printf('%04d', b.page)
            ORDER BY b.ord
            """;
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new TocRow(r.GetString(0), r.GetString(1), r.GetInt32(2), r.GetInt32(3)));
        }
        return list;
    }

    public int BiblePageItemId(int page) => BibleToc().FirstOrDefault(t => t.Page == page)?.ItemId ?? -1;

    /// <summary>SoundCloud записи за беседа (beseda_id = id от beinsa.bg/beseda.php?id=N).</summary>
    public List<AudioLink> BesedaAudio(int besedaId)
    {
        var list = new List<AudioLink>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT url, COALESCE(label,''), duration FROM beseda_audio
            WHERE beseda_id=$id ORDER BY id
            """;
        cmd.Parameters.AddWithValue("$id", besedaId);
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new AudioLink(r.GetString(0), r.GetString(1),
                r.IsDBNull(2) ? null : r.GetDouble(2)));
        }
        return list;
    }

    /// <summary>id от линк от вида <c>http://beinsa.bg/beseda.php?id=123</c>.</summary>
    public static int? BesedaIdFromLink(string link)
    {
        if (string.IsNullOrWhiteSpace(link)) return null;
        var i = link.IndexOf("id=", StringComparison.OrdinalIgnoreCase);
        if (i < 0) return null;
        var rest = link[(i + 3)..];
        var digits = new string(rest.TakeWhile(char.IsDigit).ToArray());
        return digits.Length > 0 && int.TryParse(digits, out var n) ? n : null;
    }

    /// <summary>Път до медиен файл от колекциите (картинка, PDF).</summary>
    public static string? MediaPath(string relativePath)
    {
        if (string.IsNullOrWhiteSpace(relativePath)) return null;
        var p = Path.Combine(DataPaths.ExtraMediaDirectory, relativePath.Replace('/', Path.DirectorySeparatorChar));
        return File.Exists(p) ? p : null;
    }
}
