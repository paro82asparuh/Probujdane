using System.Runtime.InteropServices;
using Avalonia;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Styling;

namespace Probujdane.Linux;

/// <summary>
/// Нощен режим: сканираните страници и нотите са с бял фон и черно мастило.
/// При тъмна тема цветовете се обръщат (бяло → черно), за да не заслепяват.
/// </summary>
public static class Night
{
    /// <summary>Включен ли е нощният режим (приложението е с тъмна тема).</summary>
    public static bool IsOn =>
        Application.Current?.ActualThemeVariant == ThemeVariant.Dark;

    /// <summary>Инвертира картинката, ако нощният режим е включен; иначе я връща както е.</summary>
    public static Bitmap? InvertIfNight(Bitmap? src) => src == null || !IsOn ? src : Invert(src);

    /// <summary>Инвертирано копие на картинката (RGB 255-x, алфата се запазва).</summary>
    public static Bitmap Invert(Bitmap src)
    {
        var size = src.PixelSize;
        var wb = new WriteableBitmap(size, src.Dpi, PixelFormat.Bgra8888, AlphaFormat.Unpremul);
        using (var fb = wb.Lock())
        {
            src.CopyPixels(new PixelRect(0, 0, size.Width, size.Height),
                fb.Address, fb.RowBytes * size.Height, fb.RowBytes);
            var bytes = new byte[fb.RowBytes * size.Height];
            Marshal.Copy(fb.Address, bytes, 0, bytes.Length);
            for (var i = 0; i + 3 < bytes.Length; i += 4)
            {
                bytes[i] = (byte)(255 - bytes[i]);
                bytes[i + 1] = (byte)(255 - bytes[i + 1]);
                bytes[i + 2] = (byte)(255 - bytes[i + 2]);
            }
            Marshal.Copy(bytes, 0, fb.Address, bytes.Length);
        }
        return wb;
    }
}
