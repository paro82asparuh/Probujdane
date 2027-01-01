namespace Probujdane.Core;

/// <summary>Типовете беседи — същите стойности като в Apple портовете и Android.</summary>
public enum BesediType
{
    Nedelni = 1,
    Ook = 2,
    Mok = 3,
    Utrinni = 4,
    Syborni = 5,
    MladejkiSyborni = 6,
    Rilski = 7,
    PoslednotoSlovo = 8,
    PredSestrite = 9,
    PredPredRykovoditelite = 10,
    Izvynredni = 11,
    KlasNaDobrodetelite = 12
}

public static class BesediTypes
{
    public static readonly BesediType[] Main =
    {
        BesediType.Nedelni, BesediType.Ook, BesediType.Mok, BesediType.Utrinni, BesediType.Syborni
    };

    public static readonly BesediType[] Other =
    {
        BesediType.MladejkiSyborni, BesediType.Rilski, BesediType.PoslednotoSlovo, BesediType.PredSestrite,
        BesediType.PredPredRykovoditelite, BesediType.Izvynredni, BesediType.KlasNaDobrodetelite
    };

    public static IEnumerable<BesediType> All => Main.Concat(Other);

    public static string Title(BesediType t) => t switch
    {
        BesediType.Nedelni => "Неделни Беседи (Сила и Живот)",
        BesediType.Ook => "Общ окултен клас",
        BesediType.Mok => "Младежки окултен клас (Специален Окултен Клас)",
        BesediType.Utrinni => "Утринни слова",
        BesediType.Syborni => "Съборни беседи",
        BesediType.MladejkiSyborni => "Младежки събори",
        BesediType.Rilski => "Рилски беседи",
        BesediType.PoslednotoSlovo => "Последното слово",
        BesediType.PredSestrite => "Беседи пред сестрите",
        BesediType.PredPredRykovoditelite => "Беседи пред ръководителите",
        BesediType.Izvynredni => "Извънредни беседи",
        BesediType.KlasNaDobrodetelite => "Клас на Добродетелите",
        _ => t.ToString()
    };

    /// <summary>Стойността в Type_1..Type_4 на besedi_sqlite.db (с оригиналното „Утрини“).</summary>
    public static string DbType(BesediType t) => t switch
    {
        BesediType.Nedelni => "Неделни беседи",
        BesediType.Ook => "Общ Окултен клас",
        BesediType.Mok => "Младежки окултен клас",
        BesediType.Utrinni => "Утрини Слова",
        BesediType.Syborni => "Съборни беседи",
        BesediType.MladejkiSyborni => "Младежки събори",
        BesediType.Rilski => "Рилски беседи",
        BesediType.PoslednotoSlovo => "Последното Слово",
        BesediType.PredSestrite => "Беседи пред сестрите",
        BesediType.PredPredRykovoditelite => "Беседи пред ръководителите",
        BesediType.Izvynredni => "Извънредни беседи",
        BesediType.KlasNaDobrodetelite => "Клас на Добродетелите",
        _ => t.ToString()
    };
}

public sealed record BesedaSummary(string Link, string Name, int Day, int Month, int Year)
{
    public string DateText => $"{Day} {MonthName(Month)} {Year}";

    public static string MonthName(int m) => m is >= 1 and <= 12
        ? new[] { "ян.", "фев.", "март", "апр.", "май", "юни", "юли", "авг.", "септ.", "окт.", "ноем.", "дек." }[m - 1]
        : m.ToString();
}

/// <summary>Един блок от беседата: текст и/или картинка.</summary>
public sealed record BesedaBlock(int TextNumber, string Text, string ImageName)
{
    public bool HasImage => !string.IsNullOrEmpty(ImageName);
    public bool HasText => !string.IsNullOrWhiteSpace(Text);
}

public sealed record BesedaDetail(
    string Name,
    string Location,
    string Variant,
    IReadOnlyList<BesedaBlock> Blocks);
