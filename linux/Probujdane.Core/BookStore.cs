using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

public sealed record NaukaChapter(int Id, int Level, string Title, string Content, string Indentation);

public sealed record ZavetLine(
    int Id, string Chapter, int Level, string ColorName,
    string Left, string Center, string Right, bool CenterBold);

public sealed record SimpleText(int Id, string Title, string Text);

/// <summary>Книги: „Науката и възпитанието“, „Завета на цветните лъчи на светлината“,
/// молитви и формули (същите бази като в Apple и Android).</summary>
public sealed class BookStore
{
    private static SqliteConnection OpenReadOnly(string path)
    {
        var c = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadOnly
        }.ToString());
        c.Open();
        return c;
    }

    // MARK: - Науката и възпитанието

    public List<NaukaChapter> NaukaChapters(string? dbPath = null)
    {
        var list = new List<NaukaChapter>();
        var path = dbPath ?? DataPaths.Database("nauka_vyzpitanie_sqlite.db");
        if (!File.Exists(path)) return list;
        using var c = OpenReadOnly(path);
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT ID, Chapter_Level, Chapter_Title, Chapter_Content, Chapter_Indentation
            FROM table1 ORDER BY CAST(ID AS int)
            """;
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            var level = int.TryParse(Str(r, 1), out var l) ? Math.Max(1, l) : 1;
            list.Add(new NaukaChapter(Int(Str(r, 0)), level, Str(r, 2), Str(r, 3), Str(r, 4)));
        }
        return list;
    }

    // MARK: - Завета на цветните лъчи

    public List<ZavetLine> ZavetLines(string? dbPath = null)
    {
        var list = new List<ZavetLine>();
        var path = dbPath ?? DataPaths.Database("zavet_sqlite.db");
        if (!File.Exists(path)) return list;
        using var c = OpenReadOnly(path);
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT ID, Chapter, Level, Color, Left_Text, Center_Text, Right_Text, Center_Bold
            FROM table1 ORDER BY CAST(ID AS int)
            """;
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new ZavetLine(
                Int(Str(r, 0)), Str(r, 1), Int(Str(r, 2)), Str(r, 3),
                Str(r, 4), Str(r, 5), Str(r, 6), Str(r, 7) == "1"));
        }
        return list;
    }

    /// <summary>Главите на Завета: редовете от Level ≤ 1 (след заглавните), както е в Apple.</summary>
    public List<ZavetLine> ZavetChapters()
    {
        return ZavetLines().Where(l => l.Id >= 7 && l.Level <= 1).ToList();
    }

    /// <summary>Една глава: от началния ред до следващата глава (Level ≤ 1).</summary>
    public List<ZavetLine> ZavetSection(int startId)
    {
        var all = ZavetLines();
        var idx = all.FindIndex(l => l.Id == startId);
        if (idx < 0) return all;
        var result = new List<ZavetLine>();
        foreach (var line in all.Skip(idx))
        {
            if (line.Id != startId && line.Id >= 7 && line.Level <= 1) break;
            result.Add(line);
        }
        return result;
    }

    public List<ZavetLine> ZavetLinesFor(string chapter)
    {
        return ZavetLines().Where(l => l.Chapter == chapter).ToList();
    }

    // MARK: - Молитви и формули

    public List<SimpleText> Molitvi() => SimpleTexts("molitvi_sqlite.db");

    public List<SimpleText> Formuli() => SimpleTexts("formuli_sqlite.db");

    private static List<SimpleText> SimpleTexts(string dbName)
    {
        var list = new List<SimpleText>();
        var path = DataPaths.Database(dbName);
        if (!File.Exists(path)) return list;
        using var c = OpenReadOnly(path);
        using var cmd = c.CreateCommand();
        cmd.CommandText = "SELECT ID, Title, Text FROM table1 ORDER BY CAST(ID AS int)";
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            list.Add(new SimpleText(Int(Str(r, 0)), Str(r, 1), Str(r, 2)));
        }
        return list;
    }

    private static string Str(SqliteDataReader r, int i) => r.IsDBNull(i) ? "" : r.GetString(i);

    private static int Int(string s) => int.TryParse(s, out var n) ? n : 0;
}

/// <summary>Търсене в книгите (FTS4) — връща заглавие + откъс.</summary>
public static class BookSearch
{
    public sealed record Hit(BesedaSummary Summary, string Snippet, int Matches);

    /// <summary>Търсене в произволна FTS4 таблица с колони ID/Title/Text
    /// (молитви, формули, наука, завет).</summary>
    public static List<SearchHit>? SearchWithOffset(string query, SearchMode mode, string dbName, int limit = 50)
    {
        var path = DataPaths.Database(dbName);
        if (!File.Exists(path)) return null;
        var expr = SearchSyntax.Expression(query, mode);
        if (expr.Length == 0) return new List<SearchHit>();

        var hits = new List<SearchHit>();
        using var c = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadOnly
        }.ToString());
        c.Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT offsets(table1) AS offs, * FROM table1
            WHERE table1 MATCH $q
            ORDER BY CAST(length(offs) AS int) DESC
            LIMIT $limit
            """;
        cmd.Parameters.AddWithValue("$q", expr);
        cmd.Parameters.AddWithValue("$limit", limit);
        using var r = cmd.ExecuteReader();
        var names = new List<string>();
        for (var i = 0; i < r.FieldCount; i++) names.Add(r.GetName(i));
        var offsIdx = names.IndexOf("offs");
        var titleIdx = names.IndexOf("Title");
        var textIdx = names.IndexOf("Text");
        var idIdx = names.IndexOf("ID");
        if (textIdx < 0)
        {
            // други схеми (Chapter_Title/Chapter_Content, Center_Text…) — ползваме текста на първата заявка
            return null;
        }
        while (r.Read())
        {
            var title = titleIdx >= 0 && !r.IsDBNull(titleIdx) ? r.GetString(titleIdx) : "";
            var text = r.GetString(textIdx);
            var id = idIdx >= 0 && !r.IsDBNull(idIdx) ? r.GetString(idIdx) : "";
            var offs = offsIdx >= 0 && !r.IsDBNull(offsIdx) ? r.GetString(offsIdx) : "";
            var count = offs.Split(' ', StringSplitOptions.RemoveEmptyEntries).Length / 4;
            hits.Add(new SearchHit(new BesedaSummary("id=" + id, title, 0, 0, 0), "Text",
                Snippet(text, query), Math.Max(1, count)));
        }
        return hits;
    }

    /// <summary>Колко записа в таблицата съдържат заявката (общ брой, без ограничение).</summary>
    public static int CountMatches(string query, SearchMode mode, string dbName)
    {
        try
        {
            var path = DataPaths.Database(dbName);
            if (!File.Exists(path)) return 0;
            var expr = SearchSyntax.Expression(query, mode);
            if (expr.Length == 0) return 0;
            using var c = new SqliteConnection(new SqliteConnectionStringBuilder
            {
                DataSource = path,
                Mode = SqliteOpenMode.ReadOnly
            }.ToString());
            c.Open();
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

    private static string Snippet(string text, string query)
    {
        if (string.IsNullOrEmpty(text)) return "";
        var term = query.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? query;
        var idx = text.IndexOf(term, StringComparison.OrdinalIgnoreCase);
        if (idx < 0) idx = 0;
        var start = Math.Max(0, idx - 60);
        var len = Math.Min(180, text.Length - start);
        var snip = text.Substring(start, len).Replace('\n', ' ').Replace('\r', ' ').Replace("  ", " ");
        return (start > 0 ? "…" : "") + snip.Trim() + (start + len < text.Length ? "…" : "");
    }
}
