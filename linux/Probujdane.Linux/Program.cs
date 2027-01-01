using Avalonia;

namespace Probujdane.Linux;

internal static class Program
{
    [STAThread]
    public static void Main(string[] args)
    {
        // Ако до приложението има вградени архиви (besedi_sqlite.zip, beinsabg_extra.zip) — разопакова ги.
        Probujdane.Core.DataBootstrap.Ensure();
        BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);
    }

    public static AppBuilder BuildAvaloniaApp() =>
        AppBuilder.Configure<App>()
            .UsePlatformDetect()
            .WithInterFont()
            .LogToTrace();
}
