using System.Text.Json;
using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

/// <summary>Режими на търсене — същите като в Apple портовете.</summary>
public enum SearchMode
{
    EveryWord,
    ExactPhrase,
    Near,
    Fts,
    WholeWord
}

public static class SearchModes
{
    public static string Title(SearchMode m) => m switch
    {
        SearchMode.EveryWord => "Всяка дума",
        SearchMode.ExactPhrase => "Точна фраза",
        SearchMode.Near => "Думи в близост",
        SearchMode.Fts => "FTS заявка",
        SearchMode.WholeWord => "Цялото слово",
        _ => m.ToString()
    };
}

/// <summary>Превръща заявката в FTS израз според режима.</summary>
public static class SearchSyntax
{
    public static string Expression(string query, SearchMode mode = SearchMode.EveryWord)
    {
        var q = (query ?? "").Trim();
        if (q.Length == 0) return "";
        switch (mode)
        {
            case SearchMode.ExactPhrase:
                return "\"" + q.Replace("\"", "") + "\"";
            case SearchMode.Near:
            {
                var words = q.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                    .Select(w => w.Replace("\"", ""));
                return string.Join(" NEAR/300 ", words);
            }
            case SearchMode.Fts:
                return q;
            default:
                return string.Join(" ", q.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                    .Select(t => "\"" + t.Replace("\"", "") + "\""));
        }
    }
}

/// <summary>Едно попадение от търсенето.</summary>
public sealed record SearchHit(BesedaSummary Summary, string Column, string Snippet, int Matches);

public sealed partial class BesediStore
{
    /// <summary>Търсене в текстовете на беседите чрез FTS4 (table1 MATCH).</summary>
    public List<SearchHit> Search(string query, SearchMode mode = SearchMode.EveryWord, int limit = 50)
    {
        var q = query.Trim();
        if (q.Length == 0)
        {
            return new List<SearchHit>();
        }
        var expr = SearchSyntax.Expression(q, mode);
        if (expr.Length == 0)
        {
            return new List<SearchHit>();
        }

        var hits = new List<SearchHit>();
        using var c = Open();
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
        for (var i = 0; i < r.FieldCount; i++)
        {
            names.Add(r.GetName(i));
        }
        var offsIdx = names.IndexOf("offs");

        while (r.Read())
        {
            var offsRaw = r.IsDBNull(offsIdx) ? "" : r.GetString(offsIdx);
            var nums = offsRaw.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                .Select(s => int.TryParse(s, out var n) ? n : -1).Where(n => n >= 0).ToList();
            if (nums.Count < 4)
            {
                continue;
            }
            var column = nums[0];
            var byteOffset = nums[2];
            var matchCount = nums.Count / 4;

            var columnName = column == 6 ? "Name" : column >= 14 && column % 2 == 0
                ? $"Text{(column - 12) / 2}" : "";

            var text = "";
            var ci = names.IndexOf(columnName);
            if (ci >= 0 && !r.IsDBNull(ci))
            {
                text = r.GetString(ci);
            }

            var summary = new BesedaSummary(
                GetStr(r, names, "Link"),
                GetStr(r, names, "Name"),
                ParseInt(GetStr(r, names, "Day_of_Month")),
                ParseInt(GetStr(r, names, "Month_")),
                ParseInt(GetStr(r, names, "Year_")));

            hits.Add(new SearchHit(summary, columnName, Snippet(text, byteOffset, q), matchCount));
        }
        return hits;
    }

    /// <summary>Колко беседи съдържат заявката (общ брой, без ограничение на резултатите).</summary>
    public int CountMatches(string query, SearchMode mode = SearchMode.EveryWord)
    {
        try
        {
            var expr = SearchSyntax.Expression(query, mode);
            if (expr.Length == 0)
            {
                return 0;
            }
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

    private static string GetStr(SqliteDataReader r, List<string> names, string col)
    {
        var i = names.IndexOf(col);
        return i >= 0 && !r.IsDBNull(i) ? r.GetString(i) : "";
    }

    private static string Snippet(string text, int byteOffset, string query)
    {
        if (string.IsNullOrEmpty(text))
        {
            return "";
        }
        // приблизителен индекс в знаци от байтовия отстъп
        var charIndex = 0;
        var bytes = 0;
        while (charIndex < text.Length && bytes < byteOffset)
        {
            bytes += System.Text.Encoding.UTF8.GetByteCount(text.AsSpan(charIndex, 1));
            charIndex++;
        }
        var start = Math.Max(0, charIndex - 60);
        var len = Math.Min(180, text.Length - start);
        var snip = text.Substring(start, len).Replace('\n', ' ').Replace('\r', ' ').Replace("  ", " ");
        return (start > 0 ? "…" : "") + snip.Trim() + (start + len < text.Length ? "…" : "");
    }
}

/// <summary>Начин на четене: „Превъртане“ (както досега) или „Книга“ — страница по страница, като в iBooks.</summary>
public enum ReadingMode
{
    Scroll,
    Book
}

public static class ReadingModes
{
    public static string Title(ReadingMode m) => m switch
    {
        ReadingMode.Book => "Книга",
        _ => "Превъртане"
    };

    public static string Key(ReadingMode m) => m == ReadingMode.Book ? "book" : "scroll";

    public static ReadingMode Parse(string? value) =>
        string.Equals((value ?? "").Trim(), "book", StringComparison.OrdinalIgnoreCase)
            ? ReadingMode.Book
            : ReadingMode.Scroll;
}

/// <summary>Настройки (размер на шрифта, начин на четене и др.) в JSON в потребителската папка.</summary>
public sealed class AppSettings
{
    public int TextSize { get; set; } = 18;

    /// <summary>Начин на четене: „scroll“ или „book“.</summary>
    [System.Text.Json.Serialization.JsonPropertyName("view_mode")]
    public string ViewMode { get; set; } = "scroll";

    /// <summary>В режим „Книга“ на десктоп: две страници една до друга.</summary>
    [System.Text.Json.Serialization.JsonPropertyName("two_page")]
    public bool TwoPage { get; set; }

    [System.Text.Json.Serialization.JsonIgnore]
    public ReadingMode Mode
    {
        get => ReadingModes.Parse(ViewMode);
        set => ViewMode = ReadingModes.Key(value);
    }

    private static string FilePath => Path.Combine(DataPaths.UserDirectory, "settings.json");

    public static AppSettings Load()
    {
        try
        {
            if (File.Exists(FilePath))
            {
                return JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(FilePath)) ?? new AppSettings();
            }
        }
        catch
        {
            // при повреден файл — настройки по подразбиране
        }
        return new AppSettings();
    }

    public void Save()
    {
        try
        {
            Directory.CreateDirectory(DataPaths.UserDirectory);
            File.WriteAllText(FilePath, JsonSerializer.Serialize(this));
        }
        catch
        {
            // без запис — не е фатално
        }
    }
}
