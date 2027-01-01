using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

/// <summary>Едно попадение в общото търсене (от който и да е източник).</summary>
/// <param name="Source">Източник: besedi, molitvi, formuli, songs, nauka, zavet, extra.</param>
/// <param name="Payload">Обектът за отваряне: BesedaSummary / int id / NaukaChapter / ExtraStore.Item.</param>
public sealed record SearchRow(string Source, string Title, string Subtitle, string Snippet, object? Payload);

/// <summary>Резултат за един източник: показаните попадения (до limit) и общият им брой.</summary>
public sealed record SourceHits(string Source, List<SearchRow> Rows, int Total);

/// <summary>
/// Общо търсене във всички източници: беседи, молитви, формули, песни,
/// „Науката и възпитанието“, „Завета на цветните лъчи“ и Библиотеката (beinsabg_extra.db).
/// Един и същ код обслужва „Навсякъде“ и търсенето в отделен източник.
/// </summary>
public static class UnifiedSearch
{
    /// <summary>Колко попадения се показват от всеки източник при търсене „Навсякъде“.</summary>
    public const int GroupLimit = 25;

    /// <summary>Всички източници, в реда, в който се показват.</summary>
    public static readonly string[] Sources = { "besedi", "molitvi", "formuli", "songs", "nauka", "zavet", "extra" };

    /// <summary>Търсене в един източник. Хвърля при невалидна FTS заявка (UI показва грешката).</summary>
    public static SourceHits Search(string source, string query, SearchMode mode = SearchMode.EveryWord, int limit = 50)
    {
        var q = (query ?? "").Trim();
        if (q.Length == 0 || limit <= 0)
        {
            return new SourceHits(source, new List<SearchRow>(), 0);
        }
        return source switch
        {
            "besedi" => Besedi(q, mode, limit),
            "molitvi" => Simple(q, mode, limit, "molitvi", "molitvi_sqlite.db", "Молитва"),
            "formuli" => Simple(q, mode, limit, "formuli", "formuli_sqlite.db", "Формула"),
            "songs" => Songs(q, mode, limit),
            "nauka" => Nauka(q, mode, limit),
            "zavet" => Zavet(q, mode, limit),
            "extra" => Extra(q, mode, limit),
            _ => new SourceHits(source, new List<SearchRow>(), 0)
        };
    }

    // MARK: - Беседи

    private static SourceHits Besedi(string q, SearchMode mode, int limit)
    {
        var store = new BesediStore();
        var rows = new List<SearchRow>();
        foreach (var h in store.Search(q, mode, limit))
        {
            var s = h.Summary;
            rows.Add(new SearchRow("besedi", s.Name, s.DateText, h.Snippet, s));
        }
        return new SourceHits("besedi", rows, Math.Max(rows.Count, store.CountMatches(q, mode)));
    }

    // MARK: - Молитви и формули

    private static SourceHits Simple(string q, SearchMode mode, int limit, string source, string dbName, string label)
    {
        var hits = BookSearch.SearchWithOffset(q, mode, dbName, limit) ?? new List<SearchHit>();
        var rows = new List<SearchRow>();
        foreach (var h in hits)
        {
            var idText = h.Summary.Link.Replace("id=", "").Trim();
            var id = int.TryParse(idText, out var n) ? n : -1;
            var title = string.IsNullOrWhiteSpace(h.Summary.Name) ? $"{label} {idText}" : h.Summary.Name;
            rows.Add(new SearchRow(source, title, label, h.Snippet, id));
        }
        return new SourceHits(source, rows, Math.Max(rows.Count, BookSearch.CountMatches(q, mode, dbName)));
    }

    // MARK: - Песни

    private static SourceHits Songs(string q, SearchMode mode, int limit)
    {
        var store = new MusicStore();
        var rows = new List<SearchRow>();
        foreach (var h in store.Search(q, mode, limit))
        {
            var idText = h.Summary.Link.Replace("id=", "").Trim();
            var id = int.TryParse(idText, out var n) ? n : -1;
            var title = string.IsNullOrWhiteSpace(h.Summary.Name) ? "Песен " + idText : h.Summary.Name;
            rows.Add(new SearchRow("songs", title, "", h.Snippet, id));
        }
        return new SourceHits("songs", rows, Math.Max(rows.Count, store.CountMatches(q, mode)));
    }

    // MARK: - Науката и възпитанието

    private static SourceHits Nauka(string q, SearchMode mode, int limit)
    {
        // Колони: ID, Chapter_Level, Chapter_Title, Chapter_Content, Chapter_Indentation
        var (hits, total) = Fts4Search("nauka_vyzpitanie_sqlite.db", q, mode, limit, textColumn: 3);
        var rows = new List<SearchRow>();
        foreach (var h in hits)
        {
            var c = h.Cols;
            var level = int.TryParse(Col(c, 1), out var l) ? Math.Max(1, l) : 1;
            var chapter = new NaukaChapter(
                int.TryParse(Col(c, 0), out var id) ? id : 0, level,
                Col(c, 2), Col(c, 3), Col(c, 4));
            var title = string.IsNullOrWhiteSpace(chapter.Title) ? "Науката и възпитанието" : chapter.Title;
            rows.Add(new SearchRow("nauka", title, "Науката и възпитанието", h.Snippet, chapter));
        }
        return new SourceHits("nauka", rows, Math.Max(rows.Count, total));
    }

    // MARK: - Завета на цветните лъчи

    private static SourceHits Zavet(string q, SearchMode mode, int limit)
    {
        // Колони: ID, Chapter, Level, Color, Left_Text, Center_Text, Right_Text, Center_Bold
        var (hits, total) = Fts4Search("zavet_sqlite.db", q, mode, limit, textColumn: 5);
        var chapterStarts = ZavetChapterStarts();
        var rows = new List<SearchRow>();
        foreach (var h in hits)
        {
            var id = int.TryParse(Col(h.Cols, 0), out var n) ? n : 0;
            var startId = chapterStarts.TryGetValue(id, out var s) && s > 0 ? s : id;
            var title = Collapse(Col(h.Cols, 5));
            if (title.Length == 0)
            {
                title = "Завета на цветните лъчи";
            }
            else if (title.Length > 90)
            {
                title = title.Substring(0, 90).TrimEnd() + "…";
            }
            rows.Add(new SearchRow("zavet", title, "Завета на цветните лъчи", h.Snippet, startId));
        }
        return new SourceHits("zavet", rows, Math.Max(rows.Count, total));
    }

    /// <summary>За всеки ред на Завета — началото (ID) на главата, в която е.</summary>
    private static Dictionary<int, int> ZavetChapterStarts()
    {
        var map = new Dictionary<int, int>();
        try
        {
            var current = 0;
            foreach (var line in new BookStore().ZavetLines())
            {
                if (line.Id >= 7 && line.Level <= 1)
                {
                    current = line.Id;
                }
                map[line.Id] = current > 0 ? current : line.Id;
            }
        }
        catch
        {
            // без карта — отваря се направо редът
        }
        return map;
    }

    // MARK: - Библиотека (beinsabg_extra.db)

    private static SourceHits Extra(string q, SearchMode mode, int limit)
    {
        var store = new ExtraStore();
        var rows = new List<SearchRow>();
        foreach (var (item, body) in store.Search(q, mode, limit))
        {
            var title = string.IsNullOrWhiteSpace(item.Title) ? item.SourceId : item.Title;
            rows.Add(new SearchRow("extra", title, item.Subtitle, PlainSnippet(body, q), item));
        }
        return new SourceHits("extra", rows, Math.Max(rows.Count, store.CountMatches(q, mode)));
    }

    // MARK: - Общи неща за FTS4 базите (Науката, Завета)

    private sealed record Fts4Row(string[] Cols, string Snippet);

    /// <summary>Търсене в FTS4 таблица <c>table1</c> с offsets(); връща редовете и общия брой.</summary>
    private static (List<Fts4Row> Rows, int Total) Fts4Search(
        string dbName, string q, SearchMode mode, int limit, int textColumn)
    {
        var rows = new List<Fts4Row>();
        var total = 0;
        var path = DataPaths.Database(dbName);
        if (!File.Exists(path))
        {
            return (rows, 0);
        }
        var expr = SearchSyntax.Expression(q, mode);
        if (expr.Length == 0)
        {
            return (rows, 0);
        }

        using var c = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadOnly
        }.ToString());
        c.Open();

        using (var count = c.CreateCommand())
        {
            count.CommandText = "SELECT COUNT(*) FROM table1 WHERE table1 MATCH $q";
            count.Parameters.AddWithValue("$q", expr);
            total = Convert.ToInt32(count.ExecuteScalar() ?? 0);
        }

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
        var dataNames = names.Where(n => n != "offs").ToArray();
        var ordinals = dataNames.Select(n => names.IndexOf(n)).ToArray();

        while (r.Read())
        {
            var cols = new string[dataNames.Length];
            for (var i = 0; i < ordinals.Length; i++)
            {
                cols[i] = r.IsDBNull(ordinals[i]) ? "" : r.GetString(ordinals[i]);
            }
            var offs = offsIdx >= 0 && !r.IsDBNull(offsIdx) ? r.GetString(offsIdx) : "";
            var text = textColumn >= 0 && textColumn < cols.Length ? cols[textColumn] : "";
            var offset = FirstOffset(offs, textColumn);
            var snippet = offset >= 0 ? SnippetAt(text, offset) : PlainSnippet(text, q);
            rows.Add(new Fts4Row(cols, snippet));
        }
        return (rows, total);
    }

    private static string Col(string[] cols, int i) => i >= 0 && i < cols.Length ? cols[i] ?? "" : "";

    /// <summary>Байтов отстъп на първото попадение в дадена колона (от offsets()), или -1.</summary>
    private static int FirstOffset(string offsets, int column)
    {
        var nums = offsets.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        for (var i = 0; i + 3 < nums.Length; i += 4)
        {
            if (int.TryParse(nums[i], out var col) && col == column &&
                int.TryParse(nums[i + 2], out var off))
            {
                return off;
            }
        }
        return -1;
    }

    private static string SnippetAt(string text, int byteOffset)
    {
        if (string.IsNullOrEmpty(text))
        {
            return "";
        }
        var charIndex = 0;
        var bytes = 0;
        while (charIndex < text.Length && bytes < byteOffset)
        {
            bytes += System.Text.Encoding.UTF8.GetByteCount(text.AsSpan(charIndex, 1));
            charIndex++;
        }
        var start = Math.Max(0, charIndex - 60);
        var len = Math.Min(180, text.Length - start);
        var snip = text.Substring(start, len).Replace('\n', ' ').Replace('\r', ' ').Replace("  ", " ").Trim();
        return (start > 0 ? "…" : "") + snip + (start + len < text.Length ? "…" : "");
    }

    /// <summary>Откъс около първата дума от заявката (когато offsets() не сочи в текстовата колона).</summary>
    private static string PlainSnippet(string text, string query)
    {
        var clean = Collapse(text);
        if (clean.Length == 0)
        {
            return "";
        }
        const int max = 180;
        var term = (query ?? "").Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? "";
        var idx = term.Length > 0 ? clean.IndexOf(term, StringComparison.OrdinalIgnoreCase) : -1;
        if (idx <= 60)
        {
            return clean.Length <= max ? clean : clean.Substring(0, max).TrimEnd() + "…";
        }
        var start = idx - 60;
        var len = Math.Min(max, clean.Length - start);
        return "…" + clean.Substring(start, len).Trim() + (start + len < clean.Length ? "…" : "");
    }

    private static string Collapse(string? text) =>
        string.Join(" ", (text ?? "").Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));
}
