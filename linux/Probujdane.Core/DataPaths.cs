namespace Probujdane.Core;

/// <summary>Къде живеят данните (бази, картинки).</summary>
public static class DataPaths
{
    /// <summary>Базовата папка: на Windows %LOCALAPPDATA%\Probujdane, на Linux ~/.local/share/Probujdane.</summary>
    private static string BaseDirectory
    {
        get
        {
            if (OperatingSystem.IsWindows())
            {
                var local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
                if (!string.IsNullOrWhiteSpace(local))
                    return Path.Combine(local, "Probujdane");
            }
            var xdg = Environment.GetEnvironmentVariable("XDG_DATA_HOME");
            if (string.IsNullOrWhiteSpace(xdg))
                xdg = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".local", "share");
            return Path.Combine(xdg, "Probujdane");
        }
    }

    /// <summary>Папка с базите (besedi_sqlite.db, music_sqlite.db, ...).</summary>
    public static string DataDirectory
    {
        get
        {
            var env = Environment.GetEnvironmentVariable("PROBUJDANE_DATA");
            if (!string.IsNullOrWhiteSpace(env)) return env;
            return Path.Combine(BaseDirectory, "data");
        }
    }

    /// <summary>Потребителски данни (любими, бележки, маркери, плейлисти).</summary>
    public static string UserDirectory => Path.Combine(BaseDirectory, "user");

    public static string Database(string name) => Path.Combine(DataDirectory, name);

    /// <summary>Допълнителната база (Свещени думи, ноти, Библия, стар правопис).</summary>
    public static string ExtraDatabase => Database("beinsabg_extra.db");

    /// <summary>Медията към допълнителната база (картинки, PDF ноти).</summary>
    public static string ExtraMediaDirectory => Path.Combine(DataDirectory, "beinsabg_extra_media");

    public static bool HasDatabases => File.Exists(Database("besedi_sqlite.db"));
}
