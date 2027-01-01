using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Probujdane.Core;

namespace Probujdane.Linux;

/// <summary>Любими: беседи, песни, молитви и формули — с отваряне и премахване.</summary>
public sealed class FavoritesPage : UserControl
{
    private readonly MainWindow _shell;
    private readonly StackPanel _panel;

    public FavoritesPage(MainWindow shell)
    {
        _shell = shell;
        _panel = new StackPanel { Margin = new Thickness(24), Spacing = 10, MaxWidth = 900 };
        Panel = _panel;
        Content = Ui.Scroll(_panel);
        Reload();
    }

    private StackPanel Panel { get; }

    private void Reload()
    {
        _panel.Children.Clear();
        _panel.Children.Add(Ui.Heading("Любими"));

        var users = new UserStore();
        var favorites = users.Favorites();
        if (favorites.Count == 0)
        {
            _panel.Children.Add(Ui.Muted("Още няма любими. Отвори беседа, песен, молитва или формула и натисни „☆ В любими“."));
            return;
        }

        foreach (var group in new[]
                 {
                     (UserStore.Kinds.Beseda, "Беседи"),
                     (UserStore.Kinds.Song, "Песни"),
                     (UserStore.Kinds.Simple, "Молитви и формули"),
                     (UserStore.Kinds.Extra, "Библиотека")
                 })
        {
            var items = favorites.Where(f => f.Kind == group.Item1).ToList();
            if (items.Count == 0) continue;

            _panel.Children.Add(new TextBlock
            {
                Text = $"{group.Item2} ({items.Count})",
                FontSize = 14,
                FontWeight = FontWeight.SemiBold,
                Opacity = 0.65,
                Margin = new Thickness(0, 12, 0, 2)
            });

            foreach (var fav in items)
            {
                _panel.Children.Add(Row(fav));
            }
        }
    }

    private Control Row(Favorite fav)
    {
        var grid = new Grid { ColumnDefinitions = new ColumnDefinitions("*,auto") };
        var open = new Button
        {
            Content = new StackPanel
            {
                Spacing = 2,
                Children =
                {
                    new TextBlock { Text = fav.Title.Length > 0 ? fav.Title : fav.Ref, FontSize = 16 },
                    new TextBlock { Text = fav.Subtitle, FontSize = 12, Opacity = 0.6 }
                }
            },
            Classes = { "tile" },
            HorizontalAlignment = HorizontalAlignment.Stretch
        };
        open.Click += (_, _) => Open(fav);

        var remove = new Button { Content = "✕", FontSize = 14, Margin = new Thickness(8, 0, 0, 0) };
        remove.Click += (_, _) =>
        {
            new UserStore().RemoveFavorite(fav.Kind, fav.Ref);
            Reload();
        };
        Grid.SetColumn(remove, 1);

        grid.Children.Add(open);
        grid.Children.Add(remove);
        return grid;
    }

    private void Open(Favorite fav)
    {
        try
        {
            if (fav.Kind == UserStore.Kinds.Beseda)
            {
                var parts = fav.Ref.Split('|');
                if (parts.Length == 4 &&
                    int.TryParse(parts[1], out var y) &&
                    int.TryParse(parts[2], out var m) &&
                    int.TryParse(parts[3], out var d))
                {
                    var summary = new BesedaSummary(parts[0], fav.Title, d, m, y);
                    _shell.Show(new BesedaReadPage(_shell, summary), fav.Title);
                    return;
                }
            }
            else if (fav.Kind == UserStore.Kinds.Song)
            {
                if (int.TryParse(fav.Ref, out var id))
                {
                    var song = new MusicStore().SongById(id);
                    if (song != null)
                    {
                        _shell.Show(new SongPage(_shell, song), song.Title);
                        return;
                    }
                }
            }
            else if (fav.Kind == UserStore.Kinds.Simple)
            {
                var parts = fav.Ref.Split('|');
                if (parts.Length == 2 && int.TryParse(parts[1], out var id))
                {
                    var source = parts[0];
                    var store = new BookStore();
                    var item = (source == "molitvi" ? store.Molitvi() : store.Formuli())
                        .FirstOrDefault(x => x.Id == id);
                    if (item != null)
                    {
                        _shell.Show(new SimpleTextReadPage(_shell, item, source), item.Title);
                        return;
                    }
                }
            }
            else if (fav.Kind == UserStore.Kinds.Extra)
            {
                var item = new ExtraStore().ItemById(int.TryParse(fav.Ref, out var eid) ? eid : -1);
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

/// <summary>Проста страница с едно съобщение (за грешки и бележки).</summary>
public sealed class MessagePage : UserControl
{
    public MessagePage(string message)
    {
        var panel = new StackPanel { Margin = new Thickness(28), Spacing = 12, MaxWidth = 860 };
        panel.Children.Add(new SelectableTextBlock
        {
            Text = message,
            FontSize = 16,
            TextWrapping = TextWrapping.Wrap
        });
        Content = Ui.Scroll(panel);
    }
}
