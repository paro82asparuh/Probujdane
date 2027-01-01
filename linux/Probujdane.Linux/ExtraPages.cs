using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Probujdane.Core;

namespace Probujdane.Linux;

/// <summary>Библиотека: колекциите от <c>beinsabg_extra.db</c>.</summary>
public sealed class ExtraLibraryPage : UserControl
{
    public ExtraLibraryPage(MainWindow shell)
    {
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 12, MaxWidth = 900 };
        panel.Children.Add(Ui.Heading("Библиотека"));

        if (!ExtraStore.Available)
        {
            panel.Children.Add(Ui.Muted($"Няма beinsabg_extra.db в {DataPaths.DataDirectory}."));
            Content = Ui.Scroll(panel);
            return;
        }

        var store = new ExtraStore();
        foreach (var col in store.Collections())
        {
            var c = col;
            panel.Children.Add(Ui.Tile(c.Title, $"{c.ItemsCount} записа", () =>
            {
                if (c.Id == "bible_uchitelya")
                {
                    shell.Show(new BibleTocPage(shell), c.Title);
                }
                else
                {
                    shell.Show(new ExtraListPage(shell, c.Id, c.Title), c.Title);
                }
            }));
        }

        Content = Ui.Scroll(panel);
    }
}

/// <summary>Списък с елементи от колекция (с филтър по заглавие).</summary>
public sealed class ExtraListPage : UserControl
{
    private readonly MainWindow _shell;
    private readonly ListBox _list;
    private readonly TextBox _filter;
    private readonly TextBlock _status;
    private readonly List<ExtraStore.Item> _all;
    private List<ExtraStore.Item> _shown = new();

    public ExtraListPage(MainWindow shell, string collection, string title)
    {
        _shell = shell;
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 12, MaxWidth = 980 };
        panel.Children.Add(Ui.Heading(title));

        _filter = new TextBox { Watermark = "Филтър по заглавие…", FontSize = 16, Width = 420 };
        _filter.PropertyChanged += (_, e) =>
        {
            if (e.Property == TextBox.TextProperty) Apply();
        };
        panel.Children.Add(_filter);

        _status = Ui.Muted("");
        _list = new ListBox();
        panel.Children.Add(_status);
        panel.Children.Add(_list);

        _list.SelectionChanged += (_, _) =>
        {
            if (_list.SelectedIndex >= 0 && _list.SelectedIndex < _shown.Count)
            {
                var item = _shown[_list.SelectedIndex];
                _list.SelectedIndex = -1;
                _shell.Show(new ExtraReaderPage(_shell, item), item.Title);
            }
        };

        _all = new ExtraStore().Items(collection);
        Apply();
        Content = Ui.Scroll(panel);
    }

    private void Apply()
    {
        var q = (_filter.Text ?? "").Trim();
        _shown = q.Length == 0
            ? _all
            : _all.Where(i => i.Title.Contains(q, StringComparison.OrdinalIgnoreCase)
                              || i.Subtitle.Contains(q, StringComparison.OrdinalIgnoreCase)).ToList();
        _status.Text = $"Показани {_shown.Count} от {_all.Count}";
        _list.ItemsSource = _shown.Select(i =>
            string.IsNullOrWhiteSpace(i.Subtitle) || i.Subtitle == i.Title
                ? i.Title
                : $"{i.Title}\n{i.Subtitle}").ToList();
    }
}

/// <summary>Четец на елемент от колекция: текст + картинки/PDF.</summary>
public sealed class ExtraReaderPage : UserControl
{
    public ExtraReaderPage(MainWindow shell, ExtraStore.Item item)
    {
        if (shell.Settings.Mode == ReadingMode.Book)
        {
            BuildBookMode(shell, item);
            return;
        }

        var panel = new StackPanel { Margin = new Thickness(28), Spacing = 14, MaxWidth = 860 };
        var fontSize = shell.Settings.TextSize;
        var store = new ExtraStore();

        panel.Children.Add(Ui.Heading(string.IsNullOrWhiteSpace(item.Title) ? item.Subtitle : item.Title, 22));
        if (!string.IsNullOrWhiteSpace(item.Subtitle) && item.Subtitle != item.Title)
        {
            panel.Children.Add(Ui.Muted(item.Subtitle));
        }

        try
        {
            foreach (var block in store.Texts(item.Id))
            {
                if (!string.IsNullOrWhiteSpace(block.Heading) && block.Heading != item.Title)
                {
                    panel.Children.Add(new TextBlock
                    {
                        Text = block.Heading,
                        FontSize = fontSize,
                        FontWeight = FontWeight.SemiBold,
                        TextWrapping = TextWrapping.Wrap
                    });
                }
                if (!string.IsNullOrWhiteSpace(block.Body))
                {
                    panel.Children.Add(new SelectableTextBlock
                    {
                        Text = block.Body.Trim(),
                        FontSize = fontSize,
                        LineHeight = fontSize * 1.55,
                        TextWrapping = TextWrapping.Wrap
                    });
                }
            }

            foreach (var m in store.Media(item.Id))
            {
                var path = ExtraStore.MediaPath(m.Path);
                if (path == null) continue;
                var lower = path.ToLowerInvariant();
                if (lower.EndsWith(".pdf") || lower.EndsWith(".mp3") || lower.EndsWith(".m4a"))
                {
                    var label = lower.EndsWith(".pdf") ? $"📄 {System.IO.Path.GetFileName(path)}" : $"▶ {System.IO.Path.GetFileName(path)}";
                    var p = path;
                    panel.Children.Add(Ui.Link(label, () => Ui.OpenExternal(this, p)));
                }
                else
                {
                    try
                    {
                        var bmp = Night.InvertIfNight(new Bitmap(path));
                        panel.Children.Add(new Image
                        {
                            Source = bmp,
                            Stretch = Stretch.Uniform,
                            HorizontalAlignment = HorizontalAlignment.Center
                        });
                    }
                    catch
                    {
                        // непреводим формат — пропускаме
                    }
                }
            }
        }
        catch (Exception ex)
        {
            panel.Children.Add(new TextBlock { Text = $"Грешка: {ex.Message}", Foreground = Brushes.OrangeRed });
        }

        Content = Ui.Scroll(panel);
    }

    /// <summary>Режим „Книга“: заглавие, абзаци и картинки като страници.</summary>
    private void BuildBookMode(MainWindow shell, ExtraStore.Item item)
    {
        var store = new ExtraStore();
        var paras = new List<BookPara>();
        var links = new List<Control>();

        var title = string.IsNullOrWhiteSpace(item.Title) ? item.Subtitle : item.Title;
        if (!string.IsNullOrWhiteSpace(title))
        {
            paras.Add(BookPara.P(title.Trim(), BookParaKind.Title));
        }
        if (!string.IsNullOrWhiteSpace(item.Subtitle) && item.Subtitle != item.Title)
        {
            paras.Add(BookPara.P(item.Subtitle.Trim(), BookParaKind.Caption));
        }

        try
        {
            foreach (var block in store.Texts(item.Id))
            {
                if (!string.IsNullOrWhiteSpace(block.Heading) && block.Heading != item.Title)
                {
                    paras.Add(BookPara.P(block.Heading.Trim(), BookParaKind.Heading));
                }
                if (!string.IsNullOrWhiteSpace(block.Body))
                {
                    paras.Add(BookPara.P(block.Body.Trim()));
                }
            }

            foreach (var m in store.Media(item.Id))
            {
                var path = ExtraStore.MediaPath(m.Path);
                if (path == null)
                {
                    continue;
                }
                var lower = path.ToLowerInvariant();
                if (lower.EndsWith(".pdf") || lower.EndsWith(".mp3") || lower.EndsWith(".m4a"))
                {
                    var label = lower.EndsWith(".pdf")
                        ? $"📄 {System.IO.Path.GetFileName(path)}"
                        : $"▶ {System.IO.Path.GetFileName(path)}";
                    var p = path;
                    links.Add(Ui.Link(label, () => Ui.OpenExternal(this, p)));
                }
                else
                {
                    try
                    {
                        var bmp = Night.InvertIfNight(new Bitmap(path));
                        if (bmp != null)
                        {
                            paras.Add(BookPara.Img(bmp));
                        }
                    }
                    catch
                    {
                        // непреводим формат — пропускаме
                    }
                }
            }
        }
        catch (Exception ex)
        {
            paras.Add(BookPara.P($"Грешка: {ex.Message}", BookParaKind.Caption));
        }

        if (paras.Count == 0)
        {
            paras.Add(BookPara.P("Няма текст.", BookParaKind.Caption));
        }

        var root = new DockPanel();
        if (links.Count > 0)
        {
            var linkRow = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Spacing = 10,
                Margin = new Thickness(24, 12, 24, 0)
            };
            foreach (var l in links)
            {
                linkRow.Children.Add(l);
            }
            DockPanel.SetDock(linkRow, Dock.Top);
            root.Children.Add(linkRow);
        }
        root.Children.Add(new BookPagedView(paras, shell.Settings));
        Content = root;
    }
}

/// <summary>Съдържание на „Библията на Учителя“ (66 книги).</summary>
public sealed class BibleTocPage : UserControl
{
    public BibleTocPage(MainWindow shell)
    {
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 8, MaxWidth = 900 };
        panel.Children.Add(Ui.Heading("Библията на Учителя"));

        var toc = new ExtraStore().BibleToc();
        if (toc.Count == 0)
        {
            panel.Children.Add(Ui.Muted("Няма съдържание (липсва beinsabg_extra.db)."));
        }

        string? section = null;
        foreach (var row in toc)
        {
            if (row.Section != section)
            {
                section = row.Section;
                panel.Children.Add(new TextBlock
                {
                    Text = section,
                    FontSize = 14,
                    FontWeight = FontWeight.SemiBold,
                    Opacity = 0.65,
                    Margin = new Thickness(0, 14, 0, 2)
                });
            }
            var r = row;
            var b = new Button
            {
                Content = new Grid
                {
                    ColumnDefinitions = new ColumnDefinitions("*,Auto"),
                    Children =
                    {
                        new TextBlock { Text = r.Book, FontSize = 16 },
                        PageNumber(r.Page)
                    }
                },
                Classes = { "tile" }
            };
            b.Click += (_, _) =>
            {
                if (r.ItemId <= 0) return;
                var item = new ExtraStore().ItemById(r.ItemId);
                if (item != null) shell.Show(new ExtraReaderPage(shell, item), r.Book);
            };
            panel.Children.Add(b);
        }

        Content = Ui.Scroll(panel);
    }

    private static TextBlock PageNumber(int page)
    {
        var t = new TextBlock { Text = $"стр. {page}", FontSize = 13, Opacity = 0.6 };
        Grid.SetColumn(t, 1);
        return t;
    }
}
