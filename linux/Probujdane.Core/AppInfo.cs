namespace Probujdane.Core;

/// <summary>Версия и общи думи за приложението (екран „За приложението“).</summary>
public static class AppInfo
{
    /// <summary>Версия на Linux/Windows (Avalonia) приложението.</summary>
    public const string Version = "1.26";

    /// <summary>Официалният сайт.</summary>
    public const string Website = "https://www.beinsadouno.org/";

    /// <summary>Кой порт е това — според операционната система (общ код за Linux и Windows).</summary>
    public static string AboutLine => OperatingSystem.IsWindows()
        ? "Това е Windows порт на Android приложението „Пробуждане“, създадено от брат Аспарух Григоров. Съдържа беседи, музика, молитви, формули, „Науката и възпитанието“ и „Завета на цветните лъчи на светлината“."
        : "Това е Linux порт на Android приложението „Пробуждане“, създадено от брат Аспарух Григоров. Съдържа беседи, музика, молитви, формули, „Науката и възпитанието“ и „Завета на цветните лъчи на светлината“.";

    /// <summary>Благодарност — отделен абзац под описанието.</summary>
    public const string ThanksLine = "Благодарим на Бог за възможността да се докоснем до Словото Му. Благодарим на всички Светли същества, на Учителя ни и на всички братя и сестри, които съдействат то да достига до нас. Благодарим Ви!";
}
