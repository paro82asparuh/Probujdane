using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

/// <summary>Песен от <c>music_sqlite.db</c> (песни и паневритмия).</summary>
public sealed record Song(
    int Id,
    string Title,
    string Text,
    string Type,
    string VocalFile,
    string InstrumentalFile,
    string VocalLink,
    string InstrumentalLink)
{
    public bool IsPanevritmia => Type == "Panevrtimia";
    public bool HasVocal => !string.IsNullOrWhiteSpace(VocalFile);
    public bool HasInstrumental => !string.IsNullOrWhiteSpace(InstrumentalFile);
    public bool HasAudio => HasVocal || HasInstrumental;
}

/// <summary>Плейлист от <c>playlists_sqlite.db</c>: Songs и PlayType са списъци по интервал.</summary>
public sealed record Playlist(int Id, string Name, int[] Songs, int[] PlayTypes);

public sealed class MusicStore
{
    private const string Columns =
        "ID, Title, Text, Type_, Vocal_File_Name, Instrumental_File_Name, Vocal_File_Link, Instrumental_File_Link";

    private readonly string _dbPath;

    public MusicStore(string? dbPath = null)
    {
        _dbPath = dbPath ?? DataPaths.Database("music_sqlite.db");
    }

    public static bool Available => File.Exists(DataPaths.Database("music_sqlite.db"));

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

    public List<Song> AllSongs()
    {
        var list = new List<Song>();
        if (!File.Exists(_dbPath)) return list;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = $"SELECT {Columns} FROM table1 ORDER BY CAST(ID AS int)";
        using var r = cmd.ExecuteReader();
        while (r.Read()) list.Add(ReadSong(r));
        return list;
    }

    public List<Song> Songs() => AllSongs().Where(s => !s.IsPanevritmia).ToList();

    public List<Song> Panevritmia() => AllSongs().Where(s => s.IsPanevritmia).ToList();

    public Song? SongById(int id) => AllSongs().FirstOrDefault(s => s.Id == id);

    /// <summary>Търсене в текстовете на песните (FTS4).</summary>
    public List<SearchHit> Search(string query, SearchMode mode = SearchMode.EveryWord, int limit = 50)
    {
        var hits = new List<SearchHit>();
        if (!File.Exists(_dbPath)) return hits;
        var expr = SearchSyntax.Expression(query, mode);
        if (expr.Length == 0) return hits;
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT offsets(table1) AS offs, ID, Title, Text
            FROM table1 WHERE table1 MATCH $q
            ORDER BY CAST(length(offs) AS int) DESC
            LIMIT $limit
            """;
        cmd.Parameters.AddWithValue("$q", expr);
        cmd.Parameters.AddWithValue("$limit", limit);
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            var id = r.IsDBNull(1) ? "" : r.GetString(1);
            var title = r.IsDBNull(2) ? "" : r.GetString(2);
            var text = r.IsDBNull(3) ? "" : r.GetString(3);
            if (text.Length == 0) continue;
            var snip = MakeSnippet(text, query);
            hits.Add(new SearchHit(new BesedaSummary("id=" + id, title, 0, 0, 0), "Text", snip, 1));
        }
        return hits;
    }

    /// <summary>Колко записа (песни/паневритмия) съдържат заявката — общ брой без ограничение.</summary>
    public int CountMatches(string query, SearchMode mode = SearchMode.EveryWord)
    {
        try
        {
            if (!File.Exists(_dbPath)) return 0;
            var expr = SearchSyntax.Expression(query, mode);
            if (expr.Length == 0) return 0;
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT COUNT(*) FROM table1 WHERE table1 MATCH $q";
            cmd.Parameters.AddWithValue("$q", expr);
            return Convert.ToInt32(cmd.ExecuteScalar() ?? 0);
        }
        catch
        {
            return 0;
        }
    }

    private static string MakeSnippet(string text, string query)
    {
        var term = query.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? query;
        var idx = text.IndexOf(term, StringComparison.OrdinalIgnoreCase);
        if (idx < 0) idx = 0;
        var start = Math.Max(0, idx - 50);
        var len = Math.Min(160, text.Length - start);
        return (start > 0 ? "…" : "") + text.Substring(start, len).Replace('\n', ' ').Trim() +
               (start + len < text.Length ? "…" : "");
    }

    private static Song ReadSong(SqliteDataReader r) => new(
        int.TryParse(Str(r, 0), out var id) ? id : 0,
        Str(r, 1), Str(r, 2), Str(r, 3), Str(r, 4), Str(r, 5), Str(r, 6), Str(r, 7));

    private static string Str(SqliteDataReader r, int i) => r.IsDBNull(i) ? "" : r.GetString(i);

    // MARK: - Плейлисти

    public static bool PlaylistsAvailable => File.Exists(DataPaths.Database("playlists_sqlite.db"));

    public List<Playlist> Playlists()
    {
        var list = new List<Playlist>();
        var path = DataPaths.Database("playlists_sqlite.db");
        if (!File.Exists(path)) return list;
        using var c = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadOnly
        }.ToString());
        c.Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = "SELECT ID, Name, Songs, PlayType FROM table1 ORDER BY CAST(ID AS int)";
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new Playlist(
                int.TryParse(Str(r, 0), out var id) ? id : 0,
                Str(r, 1),
                ParseInts(Str(r, 2)),
                ParseInts(Str(r, 3))));
        }
        return list;
    }

    private static int[] ParseInts(string s) => s
        .Split(' ', StringSplitOptions.RemoveEmptyEntries)
        .Select(x => int.TryParse(x, out var n) ? n : 0)
        .Where(n => n > 0)
        .ToArray();

    /// <summary>Записва плейлистите в <c>playlists_sqlite.db</c> (същата схема като Apple/Android:
    /// таблица <c>table1</c> с ID/Name/Songs/PlayType, списъците — разделени с интервал).</summary>
    public static void ReplacePlaylists(IEnumerable<Playlist> playlists)
    {
        try
        {
            var path = DataPaths.Database("playlists_sqlite.db");
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            using var c = new SqliteConnection(new SqliteConnectionStringBuilder
            {
                DataSource = path,
                Mode = SqliteOpenMode.ReadWriteCreate
            }.ToString());
            c.Open();
            using (var create = c.CreateCommand())
            {
                create.CommandText = """
                    CREATE TABLE IF NOT EXISTS table1 (
                        ID VARCHAR(32000), Name VARCHAR(32000),
                        Songs VARCHAR(32000), PlayType VARCHAR(32000));
                    """;
                create.ExecuteNonQuery();
            }
            using (var clear = c.CreateCommand())
            {
                clear.CommandText = "DELETE FROM table1";
                clear.ExecuteNonQuery();
            }
            foreach (var p in playlists)
            {
                using var cmd = c.CreateCommand();
                cmd.CommandText = "INSERT INTO table1 (ID, Name, Songs, PlayType) VALUES ($id,$name,$songs,$types)";
                cmd.Parameters.AddWithValue("$id", p.Id.ToString());
                cmd.Parameters.AddWithValue("$name", p.Name ?? "");
                cmd.Parameters.AddWithValue("$songs", string.Join(" ", p.Songs));
                cmd.Parameters.AddWithValue("$types", string.Join(" ", p.PlayTypes));
                cmd.ExecuteNonQuery();
            }
        }
        catch
        {
            // без запис — възстановяването пак е минало за любими/бележки/маркери/настройки
        }
    }
}
