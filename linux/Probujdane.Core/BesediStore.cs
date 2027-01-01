using Microsoft.Data.Sqlite;

namespace Probujdane.Core;

/// <summary>Чете беседи от besedi_sqlite.db (таблица table1, както в Android приложението).</summary>
public sealed partial class BesediStore
{
    private readonly string _connectionString;

    public BesediStore(string? dbPath = null)
    {
        var path = dbPath ?? DataPaths.Database("besedi_sqlite.db");
        _connectionString = new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = SqliteOpenMode.ReadOnly
        }.ToString();
    }

    private SqliteConnection Open()
    {
        var c = new SqliteConnection(_connectionString);
        c.Open();
        return c;
    }

    /// <summary>Списък с беседи от даден тип (само вариант 1), подреден по дата.</summary>
    public List<BesedaSummary> List(BesediType type)
    {
        var result = new List<BesedaSummary>();
        var dbType = BesediTypes.DbType(type);
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT Link, Name, Day_of_Month, Month_, Year_
            FROM table1
            WHERE Variant='1'
              AND (Type_1=$t OR Type_2=$t OR Type_3=$t OR Type_4=$t)
            ORDER BY CAST(Year_ AS int) ASC, CAST(Month_ AS int) ASC, CAST(Day_of_Month AS int) ASC
            """;
        cmd.Parameters.AddWithValue("$t", dbType);
        using var r = cmd.ExecuteReader();
        while (r.Read())
        {
            result.Add(new BesedaSummary(
                r.GetString(0),
                r.GetString(1),
                ParseInt(r.IsDBNull(2) ? "" : r.GetString(2)),
                ParseInt(r.IsDBNull(3) ? "" : r.GetString(3)),
                ParseInt(r.IsDBNull(4) ? "" : r.GetString(4))));
        }
        return result;
    }

    /// <summary>Чете беседа: всички текстови блокове + имената на картинките.</summary>
    public BesedaDetail? Detail(BesedaSummary s, int variant = 1)
    {
        using var c = Open();
        using var cmd = c.CreateCommand();
        cmd.CommandText = """
            SELECT Location, Variant, Number_of_Images,
                   Text1, Text2, Text3, Text4, Text5, Text6, Text7, Text8,
                   Text9, Text10, Text11, Text12, Text13, Text14, Text15,
                   Image1, Image2, Image3, Image4, Image5, Image6, Image7, Image8, Image9, Image10
            FROM table1
            WHERE Link=$link AND Year_=$y AND Month_=$m AND Day_of_Month=$d AND Variant=$v
            LIMIT 1
            """;
        cmd.Parameters.AddWithValue("$link", s.Link);
        cmd.Parameters.AddWithValue("$y", s.Year.ToString());
        cmd.Parameters.AddWithValue("$m", s.Month.ToString());
        cmd.Parameters.AddWithValue("$d", s.Day.ToString());
        cmd.Parameters.AddWithValue("$v", variant.ToString());
        using var r = cmd.ExecuteReader();
        if (!r.Read())
        {
            return null;
        }
        var location = r.IsDBNull(0) ? "" : r.GetString(0);
        var rows = new List<(string Text, string Image)>();
        for (var i = 0; i < 15; i++)
        {
            var t = r.IsDBNull(3 + i) ? "" : r.GetString(3 + i);
            var img = i < 10 && !r.IsDBNull(18 + i) ? r.GetString(18 + i) : "";
            rows.Add((t, img));
        }
        var blocks = new List<BesedaBlock>();
        for (var i = 0; i < rows.Count; i++)
        {
            var text = rows[i].Text ?? "";
            if (!string.IsNullOrWhiteSpace(text))
            {
                blocks.Add(new BesedaBlock(i + 1, text, ""));
            }
        }
        return new BesedaDetail(s.Name, location, variant.ToString(), blocks);
    }

    private static int ParseInt(string v) => int.TryParse(v, out var n) ? n : 0;
}
