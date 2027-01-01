using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Probujdane.Core;

namespace Probujdane.Linux;

/// <summary>Бележки и маркери (като Notes в iOS).</summary>
public sealed class NotesPage : UserControl
{
    private readonly MainWindow _shell;
    private readonly StackPanel _panel = new() { Margin = new Thickness(24), Spacing = 10, MaxWidth = 900 };

    public NotesPage(MainWindow shell)
    {
        _shell = shell;
        Content = Ui.Scroll(_panel);
        Reload();
    }

    private void Reload()
    {
        _panel.Children.Clear();
        _panel.Children.Add(Ui.Heading("Бележки и маркери"));

        var users = new UserStore();
        var notes = users.Notes();
        var marks = users.Highlights();

        _panel.Children.Add(Group("Бележки", notes.Count));
        if (notes.Count == 0)
        {
            _panel.Children.Add(Ui.Muted("Няма бележки. В беседа напиши бележка в полето „Нова бележка…“."));
        }
        foreach (var n in notes)
        {
            var id = n.Id;
            _panel.Children.Add(Row(n.Title.Length > 0 ? n.Title : n.Ref, n.Body,
                () => Open(n.Kind, n.Ref, n.Title),
                () => { users.DeleteNote(id); Reload(); }));
        }

        _panel.Children.Add(Group("Маркери", marks.Count));
        if (marks.Count == 0)
        {
            _panel.Children.Add(Ui.Muted("Няма маркери. В беседа отбележи текст и натисни „Маркер“."));
        }
        foreach (var h in marks)
        {
            var sub = h.Text.Length > 120 ? h.Text[..120] + "…" : h.Text;
            if (h.Note.Length > 0) sub += "  — " + h.Note;
            var id = h.Id;
            _panel.Children.Add(Row(h.Title.Length > 0 ? h.Title : h.Ref, sub,
                () => Open(h.Kind, h.Ref, h.Title),
                () => { users.DeleteHighlight(id); Reload(); }));
        }
    }

    private static TextBlock Group(string title, int count) => new()
    {
        Text = $"{title} ({count})",
        FontSize = 14,
        FontWeight = FontWeight.SemiBold,
        Opacity = 0.65,
        Margin = new Thickness(0, 12, 0, 2)
    };

    private Control Row(string title, string text, Action onOpen, Action onDelete)
    {
        var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,auto") };
        var open = new Button
        {
            Content = new StackPanel
            {
                Spacing = 2,
                Children =
                {
                    new TextBlock { Text = title, FontSize = 16, TextWrapping = TextWrapping.Wrap },
                    new TextBlock { Text = text, FontSize = 12, Opacity = 0.6, TextWrapping = TextWrapping.Wrap }
                }
            },
            Classes = { "tile" },
            HorizontalAlignment = HorizontalAlignment.Stretch
        };
        open.Click += (_, _) => onOpen();

        var remove = new Button { Content = "✕", FontSize = 14, Margin = new Thickness(8, 0, 0, 0) };
        remove.Click += (_, _) => onDelete();
        Grid.SetColumn(remove, 1);

        grid.Children.Add(open);
        grid.Children.Add(remove);
        return grid;
    }

    private void Open(string kind, string ref_, string title)
    {
        try
        {
            if (kind == UserStore.Kinds.Beseda)
            {
                var parts = ref_.Split('|');
                if (parts.Length == 4 &&
                    int.TryParse(parts[1], out var y) &&
                    int.TryParse(parts[2], out var m) &&
                    int.TryParse(parts[3], out var d))
                {
                    var summary = new BesedaSummary(parts[0], title, d, m, y);
                    _shell.Show(new BesedaReadPage(_shell, summary), title);
                    return;
                }
            }
            else if (kind == UserStore.Kinds.Song)
            {
                if (int.TryParse(ref_, out var id))
                {
                    var song = new MusicStore().SongById(id);
                    if (song != null)
                    {
                        _shell.Show(new SongPage(_shell, song), song.Title);
                        return;
                    }
                }
            }
            else if (kind == UserStore.Kinds.Extra)
            {
                var item = new ExtraStore().ItemById(int.TryParse(ref_, out var eid) ? eid : -1);
                if (item != null)
                {
                    _shell.Show(new ExtraReaderPage(_shell, item), item.Title);
                    return;
                }
            }
        }
        catch (Exception ex)
        {
            _shell.Show(new MessagePage($"Грешка: {ex.Message}"), "Грешка");
        }
    }
}
