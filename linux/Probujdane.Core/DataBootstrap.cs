using System.IO.Compression;

namespace Probujdane.Core;

/// <summary>
/// Разопакова вградените архиви (besedi_sqlite.zip, beinsabg_extra.zip), които стоят до
/// приложението (в папката на изпълнимия файл или в подпапка data/), в DataDirectory.
/// Така Linux дистрибуцията може да носи данните със себе си (като iOS/Android).
/// </summary>
public static class DataBootstrap
{
    public const string CoreArchive = "besedi_sqlite.zip";
    public const string ExtraArchive = "beinsabg_extra.zip";
    public const string CoreVersion = "2026-12-31.1";
    public const string ExtraVersion = "2026-12-31.2";

    public static void Ensure()
    {
        try
        {
            var dir = DataPaths.DataDirectory;
            Directory.CreateDirectory(dir);
            var baseDir = AppContext.BaseDirectory;

            var core = FindArchive(baseDir, CoreArchive);
            if (core != null)
            {
                var marker = Path.Combine(dir, "besedi_sqlite.version");
                var cur = File.Exists(marker) ? File.ReadAllText(marker).Trim() : "";
                if (!DataPaths.HasDatabases || cur != CoreVersion)
                {
                    ZipFile.ExtractToDirectory(core, dir, overwriteFiles: true);
                    File.WriteAllText(marker, CoreVersion);
                }
            }

            var extra = FindArchive(baseDir, ExtraArchive);
            if (extra != null)
            {
                var marker = Path.Combine(dir, "beinsabg_extra.version");
                var cur = File.Exists(marker) ? File.ReadAllText(marker).Trim() : "";
                if (!File.Exists(DataPaths.ExtraDatabase) || cur != ExtraVersion)
                {
                    ZipFile.ExtractToDirectory(extra, dir, overwriteFiles: true);
                    File.WriteAllText(marker, ExtraVersion);
                }
            }
        }
        catch
        {
            // ако не се получи — приложението пак тръгва (ще покаже „няма бази“)
        }
    }

    private static string? FindArchive(string baseDir, string name)
    {
        foreach (var p in new[]
                 {
                     Path.Combine(baseDir, "data", name),
                     Path.Combine(baseDir, name),
                     Path.Combine(Directory.GetCurrentDirectory(), "data", name),
                     Path.Combine(Directory.GetCurrentDirectory(), name)
                 })
        {
            if (File.Exists(p)) return p;
        }
        return null;
    }
}
