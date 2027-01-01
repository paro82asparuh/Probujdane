using System.IO.Compression;

namespace Probujdane.Core;

/// <summary>Картинките към беседите (`besedi_pictures/`) — от папка или от архива.</summary>
public static class Pictures
{
    private static ZipArchive? _zip;
    private static string _zipPath = "";

    /// <summary>Имената, с които картинката може да е записана в архива.</summary>
    public static IEnumerable<string> CandidateNames(string original)
    {
        var trimmed = (original ?? "").Trim();
        if (trimmed.Length <= 4)
        {
            if (trimmed.Length > 0) yield return trimmed;
            yield break;
        }
        var main = trimmed.Substring(0, trimmed.Length - 4).ToLowerInvariant();
        var ext = trimmed.Substring(trimmed.Length - 3);
        main = main
            .Replace("%20", "_s0p_")
            .Replace("%2c", "_comma_")
            .Replace("-", "_dash_")
            .Replace(".", "_dot_")
            .Replace(" ", "_s0p_")
            .Replace("(", "_obrack_")
            .Replace(")", "_cbrack_")
            .Replace("+", "_plus_")
            .Replace(",", "_comma_");
        var baseName = "img_probuj_" + main;
        yield return baseName + "." + ext;
        if (!string.Equals(ext, ext.ToLowerInvariant(), StringComparison.Ordinal))
            yield return baseName + "." + ext.ToLowerInvariant();
    }

    /// <summary>Път до файла, ако картинката е разопакована на диска.</summary>
    public static string? LocalPath(string original)
    {
        var dir = Path.Combine(DataPaths.DataDirectory, "besedi_pictures");
        foreach (var name in CandidateNames(original))
        {
            var p = Path.Combine(dir, name);
            if (File.Exists(p)) return p;
        }
        // и с малки букви (архивът е с малки имена)
        foreach (var name in CandidateNames(original))
        {
            var p = Path.Combine(dir, name.ToLowerInvariant());
            if (File.Exists(p)) return p;
        }
        return null;
    }

    /// <summary>Байтовете на картинката (от диска или директно от besedi_sqlite.zip).</summary>
    public static byte[]? Read(string original)
    {
        var path = LocalPath(original);
        if (path != null)
        {
            return File.ReadAllBytes(path);
        }
        var zip = OpenZip();
        if (zip == null)
        {
            return null;
        }
        foreach (var raw in CandidateNames(original))
        {
            var candidates = new[] { "besedi_pictures/" + raw, "besedi_pictures/" + raw.ToLowerInvariant() };
            foreach (var entryName in candidates)
            {
                var entry = zip.GetEntry(entryName);
                if (entry == null)
                {
                    // архивите понякога са с различен регистър
                    entry = zip.Entries.FirstOrDefault(e =>
                        string.Equals(e.FullName, entryName, StringComparison.OrdinalIgnoreCase));
                }
                if (entry != null)
                {
                    using var s = entry.Open();
                    using var ms = new MemoryStream();
                    s.CopyTo(ms);
                    return ms.ToArray();
                }
            }
        }
        return null;
    }

    private static string? FindZip()
    {
        var direct = DataPaths.Database("besedi_sqlite.zip");
        if (File.Exists(direct)) return direct;
        var parent = Path.Combine(DataPaths.DataDirectory, "..", "besedi_sqlite.zip");
        if (File.Exists(parent)) return Path.GetFullPath(parent);
        return null;
    }

    private static ZipArchive? OpenZip()
    {
        var zipPath = FindZip();
        if (zipPath == null)
        {
            return null;
        }
        if (_zip != null && _zipPath == zipPath)
        {
            return _zip;
        }
        _zipPath = zipPath;
        _zip = ZipFile.OpenRead(zipPath);
        return _zip;
    }
}
