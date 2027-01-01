using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Probujdane.Core;

namespace Probujdane.Linux;

/// <summary>Общи помощни функции за страниците.</summary>
internal static class Ui
{
    public static TextBlock Heading(string text, double size = 24) => new()
    {
        Text = text,
        FontSize = size,
        FontWeight = FontWeight.SemiBold,
        TextWrapping = TextWrapping.Wrap
    };

    public static TextBlock Muted(string text) => new()
    {
        Text = text,
        FontSize = 13,
        Opacity = 0.65,
        TextWrapping = TextWrapping.Wrap
    };

    public static Button Tile(string title, string subtitle, Action onClick)
    {
        var stack = new StackPanel { Spacing = 4 };
        stack.Children.Add(new TextBlock { Text = title, FontSize = 18, FontWeight = FontWeight.SemiBold });
        if (!string.IsNullOrEmpty(subtitle))
        {
            stack.Children.Add(new TextBlock { Text = subtitle, FontSize = 12, Opacity = 0.7 });
        }
        var button = new Button { Content = stack, Classes = { "tile" } };
        button.Click += (_, _) => onClick();
        return button;
    }

    public static Button Link(string text, Action onClick)
    {
        var b = new Button { Content = text, FontSize = 15 };
        b.Click += (_, _) => onClick();
        return b;
    }

    /// <summary>Отваря външен адрес/файл с системния манипулатор.</summary>
    public static void OpenExternal(Visual from, string url)
    {
        try
        {
            if (url.StartsWith("http", StringComparison.OrdinalIgnoreCase))
            {
                var top = TopLevel.GetTopLevel(from);
                if (top?.Launcher != null)
                {
                    _ = top.Launcher.LaunchUriAsync(new Uri(url));
                    return;
                }
            }
            Process.Start(new ProcessStartInfo("xdg-open", $"\"{url}\"") { UseShellExecute = true });
        }
        catch
        {
            // ако няма с какво да се отвори — нищо
        }
    }

    public static ScrollViewer Scroll(Control content) => new() { Content = content };
}

/// <summary>Списък с молитви или формули.</summary>
public sealed class SimpleTextListPage : UserControl
{
    public SimpleTextListPage(MainWindow shell, string title, string source)
    {
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 10, MaxWidth = 980 };
        panel.Children.Add(Ui.Heading(title));

        var store = new BookStore();
        var items = source == "molitvi" ? store.Molitvi() : store.Formuli();
        if (items.Count == 0)
        {
            panel.Children.Add(Ui.Muted("Няма данни (липсва базата)."));
        }

        foreach (var item in items)
        {
            var t = item;
            var b = new Button
            {
                Content = new StackPanel
                {
                    Children =
                    {
                        new TextBlock { Text = t.Title, FontSize = 16, TextWrapping = TextWrapping.Wrap },
                        new TextBlock
                        {
                            Text = FirstLine(t.Text), FontSize = 12, Opacity = 0.6,
                            TextWrapping = TextWrapping.Wrap
                        }
                    }
                },
                Classes = { "tile" }
            };
            b.Click += (_, _) => shell.Show(new SimpleTextReadPage(shell, t, source), t.Title);
            panel.Children.Add(b);
        }

        Content = Ui.Scroll(panel);
    }

    private static string FirstLine(string text)
    {
        var s = (text ?? "").Replace('\n', ' ').Replace('\r', ' ').Trim();
        return s.Length <= 110 ? s : s.Substring(0, 110) + "…";
    }
}

/// <summary>Четец на молитва/формула.</summary>
public sealed class SimpleTextReadPage : UserControl
{
    public SimpleTextReadPage(MainWindow shell, SimpleText item, string source)
    {
        var panel = new StackPanel { Margin = new Thickness(28), Spacing = 14, MaxWidth = 860 };
        var fontSize = shell.Settings.TextSize;

        var users = new UserStore();
        var reference = $"{source}|{item.Id}";

        var favButton = new Button
        {
            Content = users.IsFavorite(UserStore.Kinds.Simple, reference) ? "★ В любими" : "☆ В любими",
            FontSize = 14
        };
        favButton.Click += (_, _) =>
        {
            users.ToggleFavorite(UserStore.Kinds.Simple, reference, item.Title, source == "molitvi" ? "Молитва" : "Формула");
            favButton.Content = users.IsFavorite(UserStore.Kinds.Simple, reference) ? "★ В любими" : "☆ В любими";
        };

        if (shell.Settings.Mode == ReadingMode.Book)
        {
            var paras = new List<BookPara>();
            if (!string.IsNullOrWhiteSpace(item.Title))
            {
                paras.Add(BookPara.P(item.Title.Trim(), BookParaKind.Title));
            }
            if (!string.IsNullOrWhiteSpace(item.Text))
            {
                paras.Add(BookPara.P(item.Text.Trim()));
            }
            var root = new DockPanel();
            var top = new StackPanel { Margin = new Thickness(24, 12, 24, 0) };
            top.Children.Add(favButton);
            DockPanel.SetDock(top, Dock.Top);
            root.Children.Add(top);
            root.Children.Add(new BookPagedView(paras, shell.Settings));
            Content = root;
            return;
        }

        panel.Children.Add(Ui.Heading(item.Title));
        panel.Children.Add(favButton);
        panel.Children.Add(new SelectableTextBlock
        {
            Text = item.Text.Trim(),
            FontSize = fontSize,
            LineHeight = fontSize * 1.55,
            TextWrapping = TextWrapping.Wrap
        });

        Content = Ui.Scroll(panel);
    }
}

/// <summary>Меню „Книги“: Науката, Завета, Библиотека.</summary>
public sealed class KnigiMenuPage : UserControl
{
    public KnigiMenuPage(MainWindow shell)
    {
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 12, MaxWidth = 900 };
        panel.Children.Add(Ui.Heading("Книги"));
        panel.Children.Add(Ui.Tile("Науката и възпитанието", "Словото на Учителя", () =>
            shell.Show(new NaukaPage(shell), "Науката и възпитанието")));
        panel.Children.Add(Ui.Tile("Завета на цветните лъчи на светлината", "", () =>
            shell.Show(new ZavetPage(shell), "Завета на цветните лъчи")));
        panel.Children.Add(Ui.Tile("Библиотека", "Свещени думи, ноти, Библията на Учителя, стар правопис", () =>
            shell.Show(new ExtraLibraryPage(shell), "Библиотека")));
        Content = Ui.Scroll(panel);
    }
}

/// <summary>„Науката и възпитанието“ — глави.</summary>
public sealed class NaukaPage : UserControl
{
    public NaukaPage(MainWindow shell)
    {
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 8, MaxWidth = 900 };
        panel.Children.Add(Ui.Heading("Науката и възпитанието"));

        var chapters = new BookStore().NaukaChapters();
        if (chapters.Count == 0) panel.Children.Add(Ui.Muted("Няма данни (липсва базата)."));

        foreach (var ch in chapters)
        {
            var c = ch;
            var title = string.IsNullOrWhiteSpace(c.Title) ? "Без заглавие" : c.Title;
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            if (c.Level > 1)
            {
                row.Margin = new Thickness((c.Level - 1) * 18, 0, 0, 0);
            }
            row.Children.Add(new TextBlock
            {
                Text = title,
                FontSize = c.Level == 1 ? 17 : 15,
                FontWeight = c.Level == 1 ? FontWeight.SemiBold : FontWeight.Normal,
                TextWrapping = TextWrapping.Wrap
            });
            var b = new Button { Content = row, Classes = { "tile" } };
            b.Click += (_, _) => shell.Show(new NaukaChapterPage(shell, c), title);
            panel.Children.Add(b);
        }

        Content = Ui.Scroll(panel);
    }
}

public sealed class NaukaChapterPage : UserControl
{
    public NaukaChapterPage(MainWindow shell, NaukaChapter chapter)
    {
        if (shell.Settings.Mode == ReadingMode.Book)
        {
            var paras = new List<BookPara>();
            if (!string.IsNullOrWhiteSpace(chapter.Title))
            {
                paras.Add(BookPara.P(chapter.Title.Trim(), BookParaKind.Heading));
            }
            if (!string.IsNullOrWhiteSpace(chapter.Content))
            {
                var centered = string.Equals(chapter.Indentation, "Center", StringComparison.OrdinalIgnoreCase);
                paras.Add(BookPara.P(chapter.Content.Trim(), centered ? BookParaKind.Centered : BookParaKind.Body));
            }
            Content = new BookPagedView(paras, shell.Settings);
            return;
        }

        var panel = new StackPanel { Margin = new Thickness(28), Spacing = 14, MaxWidth = 860 };
        var fontSize = shell.Settings.TextSize;

        panel.Children.Add(Ui.Heading(chapter.Title));
        panel.Children.Add(new SelectableTextBlock
        {
            Text = (chapter.Content ?? "").Trim(),
            FontSize = fontSize,
            LineHeight = fontSize * 1.55,
            TextWrapping = TextWrapping.Wrap
        });

        Content = Ui.Scroll(panel);
    }
}

/// <summary>„Завета на цветните лъчи“ — глави.</summary>
public sealed class ZavetPage : UserControl
{
    public ZavetPage(MainWindow shell)
    {
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 8, MaxWidth = 900 };
        panel.Children.Add(Ui.Heading("Завета на цветните лъчи на светлината"));

        var chapters = new BookStore().ZavetChapters();
        if (chapters.Count == 0) panel.Children.Add(Ui.Muted("Няма данни (липсва базата)."));

        foreach (var ch in chapters)
        {
            var c = ch;
            var label = c.Center.Replace("\n", " ").Trim();
            if (string.IsNullOrWhiteSpace(label)) label = "Глава " + c.Chapter;
            var b = new Button
            {
                Content = new TextBlock
                {
                    Text = label,
                    FontSize = 16,
                    FontWeight = c.CenterBold ? FontWeight.SemiBold : FontWeight.Normal,
                    TextAlignment = TextAlignment.Center,
                    TextWrapping = TextWrapping.Wrap
                },
                Classes = { "tile" }
            };
            b.Click += (_, _) => shell.Show(new ZavetChapterPage(shell, c.Id), label);
            panel.Children.Add(b);
        }

        Content = Ui.Scroll(panel);
    }
}

public sealed class ZavetChapterPage : UserControl
{
    public ZavetChapterPage(MainWindow shell, int startId)
    {
        if (shell.Settings.Mode == ReadingMode.Book)
        {
            var paras = new List<BookPara>
            {
                BookPara.P("Завета на цветните лъчи", BookParaKind.Title)
            };
            foreach (var line in new BookStore().ZavetSection(startId))
            {
                var text = (line.Center ?? "").Trim();
                if (text.Length == 0)
                {
                    continue;
                }
                paras.Add(BookPara.P(text, BookParaKind.Centered, line.CenterBold));
            }
            Content = new BookPagedView(paras, shell.Settings);
            return;
        }

        var panel = new StackPanel { Margin = new Thickness(28), Spacing = 10, MaxWidth = 900 };
        var fontSize = Math.Max(14, shell.Settings.TextSize - 2);

        panel.Children.Add(Ui.Heading("Завета на цветните лъчи"));

        foreach (var line in new BookStore().ZavetSection(startId))
        {
            if (!string.IsNullOrWhiteSpace(line.Left) || !string.IsNullOrWhiteSpace(line.Right))
            {
                var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,2*,*") };
                grid.Children.Add(new SelectableTextBlock
                {
                    Text = line.Left, FontSize = fontSize, TextWrapping = TextWrapping.Wrap,
                    TextAlignment = TextAlignment.Left
                });
                var mid = new SelectableTextBlock
                {
                    Text = line.Center,
                    FontSize = fontSize,
                    FontWeight = line.CenterBold ? FontWeight.SemiBold : FontWeight.Normal,
                    TextWrapping = TextWrapping.Wrap,
                    TextAlignment = TextAlignment.Center
                };
                Grid.SetColumn(mid, 1);
                grid.Children.Add(mid);
                var right = new SelectableTextBlock
                {
                    Text = line.Right, FontSize = fontSize, TextWrapping = TextWrapping.Wrap,
                    TextAlignment = TextAlignment.Right
                };
                Grid.SetColumn(right, 2);
                grid.Children.Add(right);
                panel.Children.Add(grid);
            }
            else if (!string.IsNullOrWhiteSpace(line.Center))
            {
                panel.Children.Add(new SelectableTextBlock
                {
                    Text = line.Center,
                    FontSize = fontSize,
                    FontWeight = line.CenterBold ? FontWeight.SemiBold : FontWeight.Normal,
                    TextWrapping = TextWrapping.Wrap,
                    TextAlignment = TextAlignment.Center
                });
            }
        }

        Content = Ui.Scroll(panel);
    }
}
