using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

public sealed record Favorite(string Kind, string Ref, string Title, string Subtitle, double CreatedAt);

public sealed record UserNote(int Id, string Kind, string Ref, string Title, string Body, double CreatedAt, double UpdatedAt);

public sealed record Highlight(
    int Id, string Kind, string Ref, string Title, int Block, int Start, int Length,
    string Text, string Color, string Note, double CreatedAt, double UpdatedAt);

/// <summary>
/// Потребителски данни: любими, бележки и маркери.
/// Същата база (<c>userdata_sqlite.db</c>) и схема като в Apple портовете — може да се пренася.
/// </summary>
public sealed class UserStore
{
    public static class Kinds
    {
        public const string Beseda = "beseda";
        public const string Song = "song";
        public const string Extra = "extra";
        public const string Simple = "simple";
    }

    private readonly string _path;

    public UserStore(string? path = null)
    {
        _path = path ?? Path.Combine(DataPaths.UserDirectory, "userdata_sqlite.db");
        EnsureSchema();
    }

    private SqliteConnection Open()
    {
        var c = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = _path,
            Mode = SqliteOpenMode.ReadWriteCreate
        }.ToString());
        c.Open();
        return c;
    }

    private void EnsureSchema()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = """
                CREATE TABLE IF NOT EXISTS favorites (
                    kind TEXT NOT NULL, ref TEXT NOT NULL, title TEXT, subtitle TEXT,
                    created_at REAL NOT NULL, PRIMARY KEY (kind, ref));
                CREATE TABLE IF NOT EXISTS notes (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, ref TEXT NOT NULL,
                    title TEXT, body TEXT NOT NULL, created_at REAL NOT NULL, updated_at REAL NOT NULL);
                CREATE TABLE IF NOT EXISTS highlights (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, ref TEXT NOT NULL,
                    title TEXT, block INTEGER NOT NULL, start INTEGER NOT NULL, length INTEGER NOT NULL,
                    text TEXT NOT NULL, color TEXT NOT NULL, note TEXT NOT NULL DEFAULT '',
                    created_at REAL NOT NULL, updated_at REAL NOT NULL);
                """;
            cmd.ExecuteNonQuery();
        }
        catch
        {
            // ако не може да се създаде — приложението пак работи, само без любими/бележки
        }
    }

    private static double Now() => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0;

    // MARK: - Любими

    public List<Favorite> Favorites()
    {
        var list = new List<Favorite>();
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT kind, ref, COALESCE(title,''), COALESCE(subtitle,''), created_at FROM favorites ORDER BY created_at DESC";
            using var r = cmd.ExecuteReader();
            while (r.Read())
                list.Add(new Favorite(r.GetString(0), r.GetString(1), r.GetString(2), r.GetString(3), r.GetDouble(4)));
        }
        catch { }
        return list;
    }

    public bool IsFavorite(string kind, string @ref)
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT 1 FROM favorites WHERE kind=$k AND ref=$r LIMIT 1";
            cmd.Parameters.AddWithValue("$k", kind);
            cmd.Parameters.AddWithValue("$r", @ref);
            using var r = cmd.ExecuteReader();
            return r.Read();
        }
        catch { return false; }
    }

    public void AddFavorite(string kind, string @ref, string title, string subtitle = "")
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "INSERT OR REPLACE INTO favorites (kind, ref, title, subtitle, created_at) VALUES ($k,$r,$t,$s,$c)";
            cmd.Parameters.AddWithValue("$k", kind);
            cmd.Parameters.AddWithValue("$r", @ref);
            cmd.Parameters.AddWithValue("$t", title);
            cmd.Parameters.AddWithValue("$s", subtitle);
            cmd.Parameters.AddWithValue("$c", Now());
            cmd.ExecuteNonQuery();
        }
        catch { }
    }

    public void RemoveFavorite(string kind, string @ref)
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "DELETE FROM favorites WHERE kind=$k AND ref=$r";
            cmd.Parameters.AddWithValue("$k", kind);
            cmd.Parameters.AddWithValue("$r", @ref);
            cmd.ExecuteNonQuery();
        }
        catch { }
    }

    public bool ToggleFavorite(string kind, string @ref, string title, string subtitle = "")
    {
        if (IsFavorite(kind, @ref))
        {
            RemoveFavorite(kind, @ref);
            return false;
        }
        AddFavorite(kind, @ref, title, subtitle);
        return true;
    }

    // MARK: - Бележки

    public List<UserNote> Notes()
    {
        var list = new List<UserNote>();
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "SELECT id, kind, ref, COALESCE(title,''), body, created_at, updated_at FROM notes ORDER BY updated_at DESC";
            using var r = cmd.ExecuteReader();
            while (r.Read())
                list.Add(new UserNote(r.GetInt32(0), r.GetString(1), r.GetString(2), r.GetString(3),
                    r.GetString(4), r.GetDouble(5), r.GetDouble(6)));
        }
        catch { }
        return list;
    }

    public int AddNote(string kind, string @ref, string title, string body)
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = """
                INSERT INTO notes (kind, ref, title, body, created_at, updated_at)
                VALUES ($k,$r,$t,$b,$n,$n); SELECT last_insert_rowid();
                """;
            cmd.Parameters.AddWithValue("$k", kind);
            cmd.Parameters.AddWithValue("$r", @ref);
            cmd.Parameters.AddWithValue("$t", title);
            cmd.Parameters.AddWithValue("$b", body);
            cmd.Parameters.AddWithValue("$n", Now());
            return Convert.ToInt32(cmd.ExecuteScalar());
        }
        catch { return -1; }
    }

    public void UpdateNote(int id, string body)
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "UPDATE notes SET body=$b, updated_at=$n WHERE id=$id";
            cmd.Parameters.AddWithValue("$b", body);
            cmd.Parameters.AddWithValue("$n", Now());
            cmd.Parameters.AddWithValue("$id", id);
            cmd.ExecuteNonQuery();
        }
        catch { }
    }

    public void DeleteNote(int id)
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "DELETE FROM notes WHERE id=$id";
            cmd.Parameters.AddWithValue("$id", id);
            cmd.ExecuteNonQuery();
        }
        catch { }
    }

    // MARK: - Маркери (отметки)

    public List<Highlight> Highlights()
    {
        var list = new List<Highlight>();
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = """
                SELECT id, kind, ref, COALESCE(title,''), block, start, length, text, color, note, created_at, updated_at
                FROM highlights ORDER BY created_at DESC
                """;
            using var r = cmd.ExecuteReader();
            while (r.Read())
                list.Add(new Highlight(r.GetInt32(0), r.GetString(1), r.GetString(2), r.GetString(3),
                    r.GetInt32(4), r.GetInt32(5), r.GetInt32(6), r.GetString(7), r.GetString(8),
                    r.GetString(9), r.GetDouble(10), r.GetDouble(11)));
        }
        catch { }
        return list;
    }

    public List<Highlight> HighlightsFor(string kind, string @ref) =>
        Highlights().Where(h => h.Kind == kind && h.Ref == @ref).ToList();

    public int AddHighlight(string kind, string @ref, string title, int block, int start, int length,
        string text, string color, string note = "")
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = """
                INSERT INTO highlights (kind, ref, title, block, start, length, text, color, note, created_at, updated_at)
                VALUES ($k,$r,$t,$b,$s,$l,$x,$c,$n,$now,$now); SELECT last_insert_rowid();
                """;
            cmd.Parameters.AddWithValue("$k", kind);
            cmd.Parameters.AddWithValue("$r", @ref);
            cmd.Parameters.AddWithValue("$t", title);
            cmd.Parameters.AddWithValue("$b", block);
            cmd.Parameters.AddWithValue("$s", start);
            cmd.Parameters.AddWithValue("$l", length);
            cmd.Parameters.AddWithValue("$x", text);
            cmd.Parameters.AddWithValue("$c", color);
            cmd.Parameters.AddWithValue("$n", note);
            cmd.Parameters.AddWithValue("$now", Now());
            return Convert.ToInt32(cmd.ExecuteScalar());
        }
        catch { return -1; }
    }

    public void UpdateHighlight(int id, string? color = null, string? note = null)
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = """
                UPDATE highlights SET color = COALESCE($c, color), note = COALESCE($n, note), updated_at = $now
                WHERE id=$id
                """;
            cmd.Parameters.AddWithValue("$c", (object?)color ?? DBNull.Value);
            cmd.Parameters.AddWithValue("$n", (object?)note ?? DBNull.Value);
            cmd.Parameters.AddWithValue("$now", Now());
            cmd.Parameters.AddWithValue("$id", id);
            cmd.ExecuteNonQuery();
        }
        catch { }
    }

    public void DeleteHighlight(int id)
    {
        try
        {
            using var c = Open();
            using var cmd = c.CreateCommand();
            cmd.CommandText = "DELETE FROM highlights WHERE id=$id";
            cmd.Parameters.AddWithValue("$id", id);
            cmd.ExecuteNonQuery();
        }
        catch { }
    }

    // MARK: - Възстановяване от резервно копие

    /// <summary>Заменя всички любими, бележки и маркери с дадените (в една транзакция).</summary>
    public void ReplaceAll(IReadOnlyList<Favorite> favorites, IReadOnlyList<UserNote> notes, IReadOnlyList<Highlight> highlights)
    {
        using var c = Open();
        using var tx = c.BeginTransaction();

        using (var clear = c.CreateCommand())
        {
            clear.Transaction = tx;
            clear.CommandText = "DELETE FROM highlights; DELETE FROM notes; DELETE FROM favorites;";
            clear.ExecuteNonQuery();
        }

        foreach (var f in favorites)
        {
            using var cmd = c.CreateCommand();
            cmd.Transaction = tx;
            cmd.CommandText = "INSERT OR REPLACE INTO favorites (kind, ref, title, subtitle, created_at) VALUES ($k,$r,$t,$s,$c)";
            cmd.Parameters.AddWithValue("$k", f.Kind);
            cmd.Parameters.AddWithValue("$r", f.Ref);
            cmd.Parameters.AddWithValue("$t", f.Title);
            cmd.Parameters.AddWithValue("$s", f.Subtitle);
            cmd.Parameters.AddWithValue("$c", f.CreatedAt);
            cmd.ExecuteNonQuery();
        }

        foreach (var n in notes)
        {
            using var cmd = c.CreateCommand();
            cmd.Transaction = tx;
            cmd.CommandText = """
                INSERT INTO notes (id, kind, ref, title, body, created_at, updated_at)
                VALUES ($id,$k,$r,$t,$b,$c,$u)
                """;
            cmd.Parameters.AddWithValue("$id", n.Id);
            cmd.Parameters.AddWithValue("$k", n.Kind);
            cmd.Parameters.AddWithValue("$r", n.Ref);
            cmd.Parameters.AddWithValue("$t", n.Title);
            cmd.Parameters.AddWithValue("$b", n.Body);
            cmd.Parameters.AddWithValue("$c", n.CreatedAt);
            cmd.Parameters.AddWithValue("$u", n.UpdatedAt);
            cmd.ExecuteNonQuery();
        }

        foreach (var h in highlights)
        {
            using var cmd = c.CreateCommand();
            cmd.Transaction = tx;
            cmd.CommandText = """
                INSERT INTO highlights (id, kind, ref, title, block, start, length, text, color, note, created_at, updated_at)
                VALUES ($id,$k,$r,$t,$b,$s,$l,$x,$c,$n,$cr,$u)
                """;
            cmd.Parameters.AddWithValue("$id", h.Id);
            cmd.Parameters.AddWithValue("$k", h.Kind);
            cmd.Parameters.AddWithValue("$r", h.Ref);
            cmd.Parameters.AddWithValue("$t", h.Title);
            cmd.Parameters.AddWithValue("$b", h.Block);
            cmd.Parameters.AddWithValue("$s", h.Start);
            cmd.Parameters.AddWithValue("$l", h.Length);
            cmd.Parameters.AddWithValue("$x", h.Text);
            cmd.Parameters.AddWithValue("$c", h.Color);
            cmd.Parameters.AddWithValue("$n", h.Note);
            cmd.Parameters.AddWithValue("$cr", h.CreatedAt);
            cmd.Parameters.AddWithValue("$u", h.UpdatedAt);
            cmd.ExecuteNonQuery();
        }

        tx.Commit();
    }
}
