using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Probujdane.Core;

namespace Probujdane.Linux;

/// <summary>Списък с песни и паневритмия, с бърз филтър.</summary>
public sealed class MusicPage : UserControl
{
    private readonly MainWindow _shell;
    private readonly ListBox _list;
    private readonly TextBox _filter;
    private readonly TextBlock _status;
    private List<Song> _all = new();
    private List<Song> _shown = new();
    private readonly ComboBox _kind;

    public MusicPage(MainWindow shell)
    {
        _shell = shell;
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 12, MaxWidth = 980 };

        panel.Children.Add(Ui.Heading("Музика"));

        _filter = new TextBox { Watermark = "Филтър по заглавие…", FontSize = 16, Width = 420 };
        _filter.PropertyChanged += (_, e) =>
        {
            if (e.Property == TextBox.TextProperty) Apply();
        };
        _kind = new ComboBox { ItemsSource = new[] { "Всички", "Песни", "Паневритмия" }, SelectedIndex = 0, Width = 200 };
        _kind.SelectionChanged += (_, _) => Apply();

        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
        head.Children.Add(_filter);
        head.Children.Add(_kind);
        panel.Children.Add(head);

        _status = Ui.Muted("");
        _list = new ListBox();
        panel.Children.Add(_status);
        panel.Children.Add(_list);

        _list.SelectionChanged += (_, _) =>
        {
            if (_list.SelectedIndex >= 0 && _list.SelectedIndex < _shown.Count)
            {
                var s = _shown[_list.SelectedIndex];
                _list.SelectedIndex = -1;
                _shell.Show(new SongPage(_shell, s), s.Title);
            }
        };

        try
        {
            _all = new MusicStore().AllSongs();
        }
        catch
        {
            _all = new List<Song>();
        }
        Apply();

        Content = Ui.Scroll(panel);
    }

    private void Apply()
    {
        var q = (_filter.Text ?? "").Trim();
        IEnumerable<Song> list = _all;
        if (_kind != null && _kind.SelectedIndex == 1) list = list.Where(s => !s.IsPanevritmia);
        else if (_kind != null && _kind.SelectedIndex == 2) list = list.Where(s => s.IsPanevritmia);
        if (q.Length > 0) list = list.Where(s => s.Title.Contains(q, StringComparison.OrdinalIgnoreCase));
        _shown = list.ToList();
        _status.Text = _all.Count == 0
            ? "Няма данни (липсва music_sqlite.db)."
            : $"Показани {_shown.Count} от {_all.Count}";
        _list.ItemsSource = _shown.Select(s => s.Title + (s.IsPanevritmia ? "   ·  паневритмия" : "")).ToList();
    }
}

/// <summary>Една песен: текст, ноти (PDF) и записи в SoundCloud (за беседите — от extra).</summary>
public sealed class SongPage : UserControl
{
    public SongPage(MainWindow shell, Song song)
    {
        var panel = new StackPanel { Margin = new Thickness(28), Spacing = 14, MaxWidth = 860 };
        var fontSize = shell.Settings.TextSize;

        var users = new UserStore();
        var reference = song.Id.ToString();

        var fav = new Button
        {
            Content = users.IsFavorite(UserStore.Kinds.Song, reference) ? "★ В любими" : "☆ В любими",
            FontSize = 14
        };
        fav.Click += (_, _) =>
        {
            users.ToggleFavorite(UserStore.Kinds.Song, reference, song.Title, "Песен");
            fav.Content = users.IsFavorite(UserStore.Kinds.Song, reference) ? "★ В любими" : "☆ В любими";
        };

        panel.Children.Add(Ui.Heading(song.Title));
        panel.Children.Add(fav);

        // Ноти
        if (ExtraStore.Available)
        {
            var notesPath = new ExtraStore().NotesMediaPath(song.Id);
            if (notesPath != null)
            {
                panel.Children.Add(Ui.Link("📄 Отвори нотите (PDF)", () =>
                {
                    var p = ExtraStore.MediaPath(notesPath);
                    if (p != null) Ui.OpenExternal(this, p);
                }));
            }
        }

        panel.Children.Add(new SelectableTextBlock
        {
            Text = (song.Text ?? "").Trim(),
            FontSize = fontSize,
            LineHeight = fontSize * 1.55,
            TextWrapping = TextWrapping.Wrap
        });

        // Паневритмия: звукови файлове/линкове
        if (!string.IsNullOrWhiteSpace(song.VocalLink) || !string.IsNullOrWhiteSpace(song.InstrumentalLink))
        {
            panel.Children.Add(Ui.Muted("Записи"));
            if (!string.IsNullOrWhiteSpace(song.VocalLink))
            {
                var url = song.VocalLink;
                panel.Children.Add(Ui.Link("▶ Вокал", () => Ui.OpenExternal(this, url)));
            }
            if (!string.IsNullOrWhiteSpace(song.InstrumentalLink))
            {
                var url = song.InstrumentalLink;
                panel.Children.Add(Ui.Link("▶ Инструментал", () => Ui.OpenExternal(this, url)));
            }
        }

        Content = Ui.Scroll(panel);
    }
}
