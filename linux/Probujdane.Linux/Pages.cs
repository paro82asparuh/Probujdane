using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform.Storage;
using Probujdane.Core;

namespace Probujdane.Linux;

/// <summary>Начален екран — плочки като в Android/iOS приложенията.</summary>
public sealed class HomePage : UserControl
{
    public HomePage(MainWindow shell)
    {
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 12, MaxWidth = 900 };

        panel.Children.Add(new TextBlock
        {
            Text = "Словото, което буди душите",
            FontSize = 15,
            Opacity = 0.7
        });

        panel.Children.Add(Tile("Беседи", "Словата на Учителя", () =>
            shell.Show(new BesediMenuPage(shell), "Беседи")));
        panel.Children.Add(Tile("Търсене", "в беседите, книгите, музиката и молитвите", () =>
            shell.Show(new SearchPage(shell, ""), "Търсене")));
        panel.Children.Add(Tile("Великата майка", "7 беседи · 1917", () =>
            shell.Show(new BesedaListPage(shell, BesediType.PredSestrite, new[] { 151, 153, 156, 159, 161, 167, 172 },
                "Великата майка"), "Великата майка")));
        panel.Children.Add(Tile("Книги", "Науката, Завета, Библиотека", () =>
            shell.Show(new KnigiMenuPage(shell), "Книги")));
        panel.Children.Add(Tile("Молитви", "68 молитви", () =>
            shell.Show(new SimpleTextListPage(shell, "Молитви", "molitvi"), "Молитви")));
        panel.Children.Add(Tile("Формули", "88 формули", () =>
            shell.Show(new SimpleTextListPage(shell, "Формули", "formuli"), "Формули")));
        panel.Children.Add(Tile("Музика", "Песни и паневритмия · ноти", () =>
            shell.Show(new MusicPage(shell), "Музика")));
        panel.Children.Add(Tile("Любими", "беседи, песни, молитви и формули", () =>
            shell.Show(new FavoritesPage(shell), "Любими")));
        panel.Children.Add(Tile("Бележки", "бележки и маркери", () =>
            shell.Show(new NotesPage(shell), "Бележки и маркери")));
        panel.Children.Add(Tile("Настройки", "четене · резервно копие · за приложението", () =>
            shell.Show(new SettingsPage(shell), "Настройки")));

        if (!DataPaths.HasDatabases)
        {
            panel.Children.Add(new TextBlock
            {
                Text = $"Няма намерени бази в {DataPaths.DataDirectory}. Задай PROBUJDANE_DATA или сложи базите там.",
                Foreground = Brushes.OrangeRed,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 16, 0, 0)
            });
        }

        Content = new ScrollViewer { Content = panel };
    }

    private static Button Tile(string title, string subtitle, Action? onClick)
    {
        var stack = new StackPanel { Spacing = 4 };
        stack.Children.Add(new TextBlock { Text = title, FontSize = 19, FontWeight = FontWeight.SemiBold });
        stack.Children.Add(new TextBlock { Text = subtitle, FontSize = 13, Opacity = 0.7 });
        var button = new Button
        {
            Content = stack,
            Classes = { "tile" },
            IsEnabled = onClick != null
        };
        if (onClick != null)
        {
            button.Click += (_, _) => onClick();
        }
        return button;
    }
}

/// <summary>Меню с типовете беседи.</summary>
public sealed class BesediMenuPage : UserControl
{
    public BesediMenuPage(MainWindow shell)
    {
        var panel = new StackPanel { Margin = new Thickness(20), Spacing = 10 };

        panel.Children.Add(Section("Основни"));
        foreach (var type in BesediTypes.Main)
        {
            var t = type;
            panel.Children.Add(Row(BesediTypes.Title(t), () =>
                shell.Show(new BesedaListPage(shell, t), BesediTypes.Title(t))));
        }

        panel.Children.Add(Section("Други беседи"));
        foreach (var type in BesediTypes.Other)
        {
            var t = type;
            panel.Children.Add(Row(BesediTypes.Title(t), () =>
                shell.Show(new BesedaListPage(shell, t), BesediTypes.Title(t))));
        }

        Content = new ScrollViewer { Content = panel };
    }

    private static TextBlock Section(string text) => new()
    {
        Text = text,
        FontSize = 14,
        FontWeight = FontWeight.SemiBold,
        Opacity = 0.65,
        Margin = new Thickness(0, 12, 0, 2)
    };

    private static Button Row(string title, Action onClick)
    {
        var b = new Button { Content = title, Classes = { "tile" } };
        b.Click += (_, _) => onClick();
        return b;
    }
}

/// <summary>Списък с беседи (по тип, по избор с филтър по id).</summary>
public sealed class BesedaListPage : UserControl
{
    public BesedaListPage(MainWindow shell, BesediType type, int[]? onlyIds = null, string? customTitle = null)
    {
        var list = new ListBox { Margin = new Thickness(16, 8, 16, 16) };
        var items = new List<BesedaSummary>();

        try
        {
            var store = new BesediStore();
            var all = store.List(type);
            if (onlyIds is { Length: > 0 })
            {
                var wanted = onlyIds.Select(id => $"id={id}").ToArray();
                all = all.Where(s => wanted.Any(w => s.Link.EndsWith(w, StringComparison.Ordinal))).ToList();
            }
            items.AddRange(all);
        }
        catch (Exception ex)
        {
            list.ItemsSource = new[] { $"Грешка при четене: {ex.Message}" };
        }

        list.ItemsSource = items.Select(s => $"{s.DateText}  ·  {s.Name}").ToList();
        list.SelectionChanged += (_, _) =>
        {
            if (list.SelectedIndex >= 0 && list.SelectedIndex < items.Count)
            {
                var s = items[list.SelectedIndex];
                list.SelectedIndex = -1;
                shell.Show(new BesedaReadPage(shell, s), s.Name);
            }
        };

        Content = list;
    }
}

/// <summary>Четец на беседа (текст + картинки, размер на шрифта от настройките).</summary>
public sealed class BesedaReadPage : UserControl
{
    public BesedaReadPage(MainWindow shell, BesedaSummary summary)
    {
        if (shell.Settings.Mode == ReadingMode.Book && BuildBookMode(shell, summary))
        {
            return;
        }

        var panel = new StackPanel { Margin = new Thickness(28), Spacing = 14, MaxWidth = 860 };
        var fontSize = shell.Settings.TextSize;

        panel.Children.Add(new TextBlock
        {
            Text = summary.Name,
            FontSize = fontSize + 8,
            FontWeight = FontWeight.SemiBold,
            TextWrapping = TextWrapping.Wrap
        });
        panel.Children.Add(new TextBlock
        {
            Text = summary.DateText,
            FontSize = 14,
            Opacity = 0.65
        });

        var users = new UserStore();
        var besedaRef = $"{summary.Link}|{summary.Year}|{summary.Month}|{summary.Day}";
        var favButton = new Button
        {
            Content = users.IsFavorite(UserStore.Kinds.Beseda, besedaRef) ? "★ В любими" : "☆ В любими",
            FontSize = 14
        };
        favButton.Click += (_, _) =>
        {
            users.ToggleFavorite(UserStore.Kinds.Beseda, besedaRef, summary.Name, summary.DateText);
            favButton.Content = users.IsFavorite(UserStore.Kinds.Beseda, besedaRef) ? "★ В любими" : "☆ В любими";
        };
        var actions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
        actions.Children.Add(favButton);
        panel.Children.Add(actions);

        // Търсене в беседата
        var searchRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var searchBox = new TextBox { Watermark = "Търсене в беседата", Width = 280 };
        var searchButton = new Button { Content = "Намери", FontSize = 14 };
        var searchInfo = new TextBlock { FontSize = 13, Opacity = 0.65, VerticalAlignment = VerticalAlignment.Center };
        searchRow.Children.Add(searchBox);
        searchRow.Children.Add(searchButton);
        searchRow.Children.Add(searchInfo);
        panel.Children.Add(searchRow);

        // Бележки и маркери за тази беседа
        var notesPanel = new StackPanel { Spacing = 8 };
        panel.Children.Add(notesPanel);

        // Текстът в нова редакция и в стар правопис — превключват се като версии
        var modernPanel = new StackPanel { Spacing = 14 };
        var starPanel = new StackPanel { Spacing = 14, IsVisible = false };
        panel.Children.Add(modernPanel);

        try
        {
            var store = new BesediStore();
            var detail = store.Detail(summary);
            if (detail == null)
            {
                modernPanel.Children.Add(new TextBlock { Text = "Беседата не е намерена в базата." });
            }
            else
            {
                if (!string.IsNullOrWhiteSpace(detail.Location))
                {
                    modernPanel.Children.Add(new TextBlock { Text = detail.Location, FontSize = 13, Opacity = 0.55 });
                }
                var blockViews = new List<(int Index, SelectableTextBlock Tb)>();
                foreach (var block in detail.Blocks)
                {
                    if (block.HasImage)
                    {
                        var bitmap = LoadPicture(block.ImageName);
                        if (bitmap != null)
                        {
                            modernPanel.Children.Add(new Image
                            {
                                Source = bitmap,
                                Stretch = Stretch.Uniform,
                                HorizontalAlignment = HorizontalAlignment.Center
                            });
                        }
                    }
                    if (block.HasText)
                    {
                        var tb = new SelectableTextBlock
                        {
                            Text = block.Text.Trim(),
                            FontSize = fontSize,
                            LineHeight = fontSize * 1.55,
                            TextWrapping = TextWrapping.Wrap
                        };
                        blockViews.Add((block.TextNumber, tb));
                        modernPanel.Children.Add(tb);
                    }
                }

                // --- Търсене в беседата ---
                var searchIdx = 0;
                searchButton.Click += (_, _) =>
                {
                    var q = (searchBox.Text ?? "").Trim();
                    if (q.Length == 0) return;
                    var hits = blockViews
                        .Where(b => (b.Tb.Text ?? "").IndexOf(q, StringComparison.OrdinalIgnoreCase) >= 0)
                        .ToList();
                    if (hits.Count == 0) { searchInfo.Text = "Няма намерено."; return; }
                    if (searchIdx >= hits.Count) searchIdx = 0;
                    var hit = hits[searchIdx];
                    searchIdx++;
                    hit.Tb.BringIntoView();
                    searchInfo.Text = $"{searchIdx} / {hits.Count}";
                };
                searchBox.KeyDown += (_, e) =>
                {
                    if (e.Key == Key.Enter) searchButton.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                };


                // --- Бележка ---
                var noteBox = new TextBox { Watermark = "Нова бележка…", Width = 500 };
                var noteSave = new Button { Content = "Запази бележка", FontSize = 14 };
                var noteInputRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                noteInputRow.Children.Add(noteBox);
                noteInputRow.Children.Add(noteSave);
                noteSave.Click += (_, _) =>
                {
                    var t = (noteBox.Text ?? "").Trim();
                    if (t.Length == 0) return;
                    users.AddNote(UserStore.Kinds.Beseda, besedaRef, summary.Name, t);
                    noteBox.Text = "";
                    RefreshMarks();
                };

                void RefreshMarks()
                {
                    notesPanel.Children.Clear();
                    notesPanel.Children.Add(noteInputRow);
                    var myNotes = users.Notes().Where(n => n.Kind == UserStore.Kinds.Beseda && n.Ref == besedaRef).ToList();
                    var myMarks = users.HighlightsFor(UserStore.Kinds.Beseda, besedaRef);
                    if (myNotes.Count > 0)
                    {
                        notesPanel.Children.Add(new TextBlock { Text = "Бележки", FontSize = 13, FontWeight = FontWeight.SemiBold, Opacity = 0.7 });
                        foreach (var n in myNotes)
                        {
                            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                            row.Children.Add(new SelectableTextBlock { Text = n.Body, FontSize = 14, TextWrapping = TextWrapping.Wrap, MaxWidth = 620 });
                            var id = n.Id;
                            var del = new Button { Content = "✕", FontSize = 13 };
                            del.Click += (_, _) => { users.DeleteNote(id); RefreshMarks(); };
                            row.Children.Add(del);
                            notesPanel.Children.Add(row);
                        }
                    }
                    if (myMarks.Count > 0)
                    {
                        notesPanel.Children.Add(new TextBlock { Text = "Маркери", FontSize = 13, FontWeight = FontWeight.SemiBold, Opacity = 0.7 });
                        foreach (var h in myMarks)
                        {
                            var text = h.Text.Length > 70 ? h.Text[..70] + "…" : h.Text;
                            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                            row.Children.Add(new TextBlock { Text = "» " + text, FontSize = 13, Opacity = 0.8, TextWrapping = TextWrapping.Wrap, MaxWidth = 620 });
                            var id = h.Id;
                            var del = new Button { Content = "✕", FontSize = 13 };
                            del.Click += (_, _) => { users.DeleteHighlight(id); RefreshMarks(); };
                            row.Children.Add(del);
                            notesPanel.Children.Add(row);
                        }
                    }
                }
                // --- Маркер (отбелязан текст) ---
                var markerButton = new Button { Content = "Маркер", FontSize = 14 };
                markerButton.Click += (_, _) =>
                {
                    var sel = blockViews.FirstOrDefault(b => b.Tb.SelectionEnd > b.Tb.SelectionStart);
                    var quoted = (sel.Tb?.SelectedText ?? "").Trim();
                    if (sel.Tb == null || quoted.Length == 0)
                    {
                        searchInfo.Text = "Отбележи текст с мишката и натисни „Маркер“.";
                        return;
                    }
                    var start = Math.Min(sel.Tb.SelectionStart, sel.Tb.SelectionEnd);
                    var length = Math.Abs(sel.Tb.SelectionEnd - sel.Tb.SelectionStart);
                    users.AddHighlight(UserStore.Kinds.Beseda, besedaRef, summary.Name,
                        sel.Index, start, length, quoted, "yellow");
                    searchInfo.Text = "Маркер добавен.";
                    RefreshMarks();
                };
                actions.Children.Add(markerButton);

                RefreshMarks();

                // Стар правопис (ако беседата го има в допълнителните колекции)
                if (ExtraStore.Available)
                {
                    var extra = new ExtraStore();
                    var star = extra.StarTextForBeseda(besedaRef);
                    if (!string.IsNullOrWhiteSpace(star))
                    {
                        starPanel.Children.Add(new SelectableTextBlock
                        {
                            Text = star.Trim(),
                            FontSize = fontSize,
                            LineHeight = fontSize * 1.55,
                            TextWrapping = TextWrapping.Wrap
                        });
                        panel.Children.Add(starPanel);
                        var starButton = new Button { Content = "Стар правопис", FontSize = 14 };
                        starButton.Click += (_, _) =>
                        {
                            var showStar = !starPanel.IsVisible;
                            starPanel.IsVisible = showStar;
                            modernPanel.IsVisible = !showStar;
                            starButton.Content = showStar ? "Нова редакция" : "Стар правопис";
                            if (showStar && Content is ScrollViewer sv) sv.Offset = new Vector(0, 0);
                        };
                        actions.Children.Add(starButton);
                    }

                    // Записи от SoundCloud за беседата
                    var besedaId = ExtraStore.BesedaIdFromLink(summary.Link);
                    var audio = besedaId == null ? new List<ExtraStore.AudioLink>() : extra.BesedaAudio(besedaId.Value);
                    if (audio.Count > 0)
                    {
                        panel.Children.Add(new TextBlock
                        {
                            Text = "Записи (SoundCloud)",
                            FontSize = 14,
                            FontWeight = FontWeight.SemiBold,
                            Opacity = 0.8,
                            Margin = new Thickness(0, 8, 0, 0)
                        });
                        foreach (var a in audio)
                        {
                            var url = a.Url;
                            var mins = a.Duration is > 0 ? $"  ·  {TimeSpan.FromSeconds(a.Duration.Value):mm\\:ss}" : "";
                            var btn = new Button { Content = (a.Label.Length > 0 ? a.Label : "Запис") + mins, FontSize = 14 };
                            btn.Click += (_, _) => Ui.OpenExternal(this, url);
                            panel.Children.Add(btn);
                        }
                    }
                }
            }
        }
        catch (Exception ex)
        {
            panel.Children.Add(new TextBlock { Text = $"Грешка: {ex.Message}", Foreground = Brushes.OrangeRed });
        }

        Content = new ScrollViewer { Content = panel };
    }

    /// <summary>
    /// Режим „Книга“: страница по страница (като iBooks). Връща false, ако беседата
    /// не може да се зареди — тогава се показва обикновеният (превъртащ) четец.
    /// </summary>
    private bool BuildBookMode(MainWindow shell, BesedaSummary summary)
    {
        BesedaDetail? detail;
        try
        {
            detail = new BesediStore().Detail(summary);
        }
        catch
        {
            return false;
        }
        if (detail == null)
        {
            return false;
        }

        var fontSize = shell.Settings.TextSize;
        var users = new UserStore();
        var besedaRef = $"{summary.Link}|{summary.Year}|{summary.Month}|{summary.Day}";

        var placeDate = PlaceDateLine(detail.Location, summary);
        var closingLine = ClosingLine(detail.Location, summary);

        var modernParas = new List<BookPara>();
        foreach (var block in detail.Blocks)
        {
            if (block.HasImage)
            {
                var bitmap = LoadPicture(block.ImageName);
                if (bitmap != null)
                {
                    modernParas.Add(BookPara.Img(bitmap));
                }
            }
            if (block.HasText)
            {
                var text = block.Text.Trim();
                if (text.Length > 0)
                {
                    modernParas.Add(BookPara.P(text));
                }
            }
        }
        if (modernParas.Count == 0)
        {
            modernParas.Add(BookPara.P("Няма текст.", BookParaKind.Caption));
        }
        // Завършващ ред на беседата: „Изнесена в София, 29 март 1914 г.“
        if (closingLine != null)
        {
            modernParas.Add(BookPara.P(closingLine, BookParaKind.Closing));
        }

        // Заглавна част в режим „Книга“: един тънък ред (заглавие · дата · действия),
        // за да остане повече място за страниците (бялата лента отдолу намалява).
        // Навигацията („‹ Назад“) си остава в горната лента на прозореца.
        var header = new StackPanel { Margin = new Thickness(24, 6, 24, 2), Spacing = 6 };
        var headerRow = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto"), ColumnSpacing = 14 };
        var titleStack = new StackPanel
        {
            Orientation = Orientation.Vertical,
            Spacing = 1,
            VerticalAlignment = VerticalAlignment.Center
        };
        titleStack.Children.Add(new TextBlock
        {
            Text = summary.Name,
            FontSize = fontSize + 2,
            FontWeight = FontWeight.SemiBold,
            TextTrimming = TextTrimming.CharacterEllipsis,
            VerticalAlignment = VerticalAlignment.Center
        });
        // Под заглавието: мястото и датата (напр. „София · 29 март 1914“)
        if (placeDate != null)
        {
            titleStack.Children.Add(new TextBlock
            {
                Text = placeDate,
                FontSize = 12,
                Opacity = 0.6,
                TextTrimming = TextTrimming.CharacterEllipsis,
                VerticalAlignment = VerticalAlignment.Center
            });
        }
        headerRow.Children.Add(titleStack);

        var actions = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 6,
            VerticalAlignment = VerticalAlignment.Center
        };
        var favButton = new Button
        {
            Content = users.IsFavorite(UserStore.Kinds.Beseda, besedaRef) ? "★ В любими" : "☆ В любими",
            FontSize = 13,
            Padding = new Thickness(9, 3)
        };
        ToolTip.SetTip(favButton, "Добави / махни от любими");
        favButton.Click += (_, _) =>
        {
            users.ToggleFavorite(UserStore.Kinds.Beseda, besedaRef, summary.Name, summary.DateText);
            favButton.Content = users.IsFavorite(UserStore.Kinds.Beseda, besedaRef) ? "★ В любими" : "☆ В любими";
        };
        actions.Children.Add(favButton);
        Grid.SetColumn(actions, 1);
        headerRow.Children.Add(actions);
        header.Children.Add(headerRow);

        // Бележки (скрити по подразбиране, за да остане място за страниците)
        var notesPanel = new StackPanel { Spacing = 8, IsVisible = false };
        var noteBox = new TextBox { Watermark = "Нова бележка…", Width = 460 };
        var noteSave = new Button { Content = "Запази бележка", FontSize = 14 };
        var noteInputRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        noteInputRow.Children.Add(noteBox);
        noteInputRow.Children.Add(noteSave);

        var notesToggle = new Button { Content = "Бележки", FontSize = 13, Padding = new Thickness(9, 3) };
        notesToggle.Click += (_, _) => notesPanel.IsVisible = !notesPanel.IsVisible;
        actions.Children.Add(notesToggle);

        void RefreshMarks()
        {
            notesPanel.Children.Clear();
            notesPanel.Children.Add(noteInputRow);
            var myNotes = users.Notes().Where(n => n.Kind == UserStore.Kinds.Beseda && n.Ref == besedaRef).ToList();
            var myMarks = users.HighlightsFor(UserStore.Kinds.Beseda, besedaRef);
            if (myNotes.Count > 0)
            {
                notesPanel.Children.Add(new TextBlock { Text = "Бележки", FontSize = 13, FontWeight = FontWeight.SemiBold, Opacity = 0.7 });
                foreach (var n in myNotes)
                {
                    var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                    row.Children.Add(new SelectableTextBlock { Text = n.Body, FontSize = 14, TextWrapping = TextWrapping.Wrap, MaxWidth = 620 });
                    var id = n.Id;
                    var del = new Button { Content = "✕", FontSize = 13 };
                    del.Click += (_, _) => { users.DeleteNote(id); RefreshMarks(); };
                    row.Children.Add(del);
                    notesPanel.Children.Add(row);
                }
            }
            if (myMarks.Count > 0)
            {
                notesPanel.Children.Add(new TextBlock { Text = "Маркери", FontSize = 13, FontWeight = FontWeight.SemiBold, Opacity = 0.7 });
                foreach (var h in myMarks)
                {
                    var text = h.Text.Length > 70 ? h.Text[..70] + "…" : h.Text;
                    var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                    row.Children.Add(new TextBlock { Text = "» " + text, FontSize = 13, Opacity = 0.8, TextWrapping = TextWrapping.Wrap, MaxWidth = 620 });
                    var id = h.Id;
                    var del = new Button { Content = "✕", FontSize = 13 };
                    del.Click += (_, _) => { users.DeleteHighlight(id); RefreshMarks(); };
                    row.Children.Add(del);
                    notesPanel.Children.Add(row);
                }
            }
            notesToggle.Content = myNotes.Count > 0 ? $"Бележки ({myNotes.Count})" : "Бележки";
        }
        noteSave.Click += (_, _) =>
        {
            var t = (noteBox.Text ?? "").Trim();
            if (t.Length == 0) return;
            users.AddNote(UserStore.Kinds.Beseda, besedaRef, summary.Name, t);
            noteBox.Text = "";
            RefreshMarks();
        };
        RefreshMarks();
        header.Children.Add(notesPanel);

        var book = new BookPagedView(modernParas, shell.Settings);

        // Стар правопис (ако го има) — превключва съдържанието на „Книга“-та
        if (ExtraStore.Available)
        {
            var extra = new ExtraStore();
            var star = extra.StarTextForBeseda(besedaRef);
            if (!string.IsNullOrWhiteSpace(star))
            {
                var starParas = new List<BookPara>
                {
                    BookPara.P(star.Trim())
                };
                if (closingLine != null)
                {
                    starParas.Add(BookPara.P(closingLine, BookParaKind.Closing));
                }
                var showingStar = false;
                var starButton = new Button { Content = "Стар правопис", FontSize = 13, Padding = new Thickness(9, 3) };
                starButton.Click += (_, _) =>
                {
                    showingStar = !showingStar;
                    starButton.Content = showingStar ? "Нова редакция" : "Стар правопис";
                    book.SetParas(showingStar ? starParas : modernParas);
                };
                actions.Children.Add(starButton);
            }
        }

        var root = new DockPanel();
        DockPanel.SetDock(header, Dock.Top);
        root.Children.Add(header);
        root.Children.Add(book);
        Content = root;
        return true;
    }

    /// <summary>„София · 29 март 1914“ — под заглавието в режим „Книга“ (само място или само дата, ако другото липсва).</summary>
    private static string? PlaceDateLine(string? location, BesedaSummary s)
    {
        var loc = (location ?? "").Trim();
        var date = DateLine(s);
        if (loc.Length == 0 && date.Length == 0)
        {
            return null;
        }
        if (loc.Length == 0)
        {
            return date;
        }
        if (date.Length == 0)
        {
            return loc;
        }
        return $"{loc} · {date}";
    }

    /// <summary>Дата за показване: „29 март 1914“ (по-късо, ако липсва ден/месец).</summary>
    private static string DateLine(BesedaSummary s)
    {
        var monthOk = s.Month is >= 1 and <= 12;
        if (s.Day > 0 && monthOk && s.Year > 0)
        {
            return $"{s.Day} {BesedaSummary.MonthName(s.Month)} {s.Year}";
        }
        if (monthOk && s.Year > 0)
        {
            return $"{BesedaSummary.MonthName(s.Month)} {s.Year}";
        }
        return s.Year > 0 ? s.Year.ToString() : "";
    }

    /// <summary>Завършващ ред на беседата: „Изнесена в София, 29 март 1914 г.“ (или „…на 29 март 1914 г.“).</summary>
    private static string? ClosingLine(string? location, BesedaSummary s)
    {
        var loc = (location ?? "").Trim();
        var date = DateLine(s);
        var withYear = date.Length > 0 && s.Year > 0 ? $"{date} г." : date;
        if (loc.Length == 0 && withYear.Length == 0)
        {
            return null;
        }
        if (loc.Length == 0)
        {
            return $"Изнесена на {withYear}";
        }
        // „в София“, „във Варна“; „на Витоша“, „на Рила“, „на Мусала“, „на 7-те езера“
        var on = char.IsDigit(loc[0]) || loc is "Витоша" or "Рила" or "Мусала";
        var prep = on ? "на" : (loc[0] is 'В' or 'в' or 'Ф' or 'ф' ? "във" : "в");
        var place = $"{prep} {loc}";
        return withYear.Length > 0
            ? $"Изнесена {place}, {withYear}"
            : $"Изнесена {place}";
    }

    private static Bitmap? LoadPicture(string imageName)
    {
        try
        {
            var bytes = Pictures.Read(imageName);
            return bytes == null ? null : Night.InvertIfNight(new Bitmap(new MemoryStream(bytes)));
        }
        catch
        {
            return null;
        }
    }
}

/// <summary>Търсене в беседите, молитвите, формулите, песните, книгите и библиотеката (FTS).
/// Източник „Навсякъде“ търси във всички и групира резултатите по вид.</summary>
public sealed class SearchPage : UserControl
{
    private readonly MainWindow _shell;
    private readonly TextBox _input;
    private readonly TextBlock _status;
    private readonly StackPanel _results;
    private readonly ComboBox _mode;
    private readonly ComboBox _source;
    private List<SimpleText>? _molitvi;
    private List<SimpleText>? _formuli;
    private int _runId;

    private static readonly (string Id, string Title)[] Sources =
    {
        ("all", "Навсякъде"),
        ("besedi", "Беседи"),
        ("molitvi", "Молитви"),
        ("formuli", "Формули"),
        ("songs", "Песни"),
        ("nauka", "Науката"),
        ("zavet", "Завета"),
        ("extra", "Библиотека")
    };

    /// <summary>Групите при „Навсякъде“: заглавие и от кои източници се събира.</summary>
    private static readonly (string Title, string[] Sources)[] AllGroups =
    {
        ("Беседи", new[] { "besedi" }),
        ("Молитви", new[] { "molitvi" }),
        ("Формули", new[] { "formuli" }),
        ("Музика", new[] { "songs" }),
        ("Книги и архиви", new[] { "nauka", "zavet", "extra" })
    };

    private static readonly SearchMode[] Modes =
    {
        SearchMode.EveryWord, SearchMode.ExactPhrase, SearchMode.Near, SearchMode.WholeWord, SearchMode.Fts
    };

    public SearchPage(MainWindow shell, string initialQuery)
    {
        _shell = shell;

        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 12, MaxWidth = 980 };

        _input = new TextBox
        {
            Text = initialQuery,
            Watermark = "Търсене (напр. Любовта, вярата…)",
            FontSize = 17,
            Width = 520
        };
        _input.KeyDown += (_, e) =>
        {
            if (e.Key == Key.Enter)
            {
                RunSearchAsync();
            }
        };

        var button = new Button { Content = "Търси", FontSize = 16 };
        button.Click += (_, _) => RunSearchAsync();

        _mode = new ComboBox { ItemsSource = Modes.Select(SearchModes.Title).ToList(), SelectedIndex = 0, Width = 180 };
        _mode.SelectionChanged += (_, _) =>
        {
            if (_input.Text?.Trim().Length > 0) RunSearchAsync();
        };
        // Първа опция (по подразбиране) е „Навсякъде“.
        _source = new ComboBox { ItemsSource = Sources.Select(s => s.Title).ToList(), SelectedIndex = 0, Width = 160 };
        _source.SelectionChanged += (_, _) =>
        {
            if (_input.Text?.Trim().Length > 0) RunSearchAsync();
        };

        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        row.Children.Add(_input);
        row.Children.Add(button);
        row.Children.Add(_source);
        row.Children.Add(_mode);

        _status = new TextBlock { Opacity = 0.7, FontSize = 13, TextWrapping = TextWrapping.Wrap };
        _results = new StackPanel { Spacing = 8 };

        panel.Children.Add(row);
        panel.Children.Add(_status);
        panel.Children.Add(_results);
        Content = new ScrollViewer { Content = panel };

        if (!string.IsNullOrWhiteSpace(initialQuery))
        {
            RunSearchAsync();
        }
    }

    private SearchMode CurrentMode => Modes[Math.Clamp(_mode.SelectedIndex, 0, Modes.Length - 1)];

    private string CurrentSource => Sources[Math.Clamp(_source.SelectedIndex, 0, Sources.Length - 1)].Id;

    private async void RunSearchAsync()
    {
        var q = _input.Text?.Trim() ?? "";
        if (q.Length == 0)
        {
            return;
        }
        var run = ++_runId;
        var source = CurrentSource;
        var mode = CurrentMode;

        _status.Text = "Търси…";
        _results.Children.Clear();
        try
        {
            // Търсенето може да отнеме секунди (беседите са голяма база) — извън UI нишката.
            var outcome = await Task.Run(() => BuildResults(source, q, mode));
            if (run != _runId)
            {
                return; // междувременно е пуснато ново търсене — този резултат е стар
            }
            RenderResults(outcome);
        }
        catch (Exception ex)
        {
            if (run != _runId)
            {
                return;
            }
            _results.Children.Clear();
            _status.Text = $"Грешка: {ex.Message}";
        }
    }

    /// <summary>Един раздел от резултатите (при „Навсякъде“ — група, иначе целият списък).</summary>
    private sealed record Section(string? Title, List<SearchRow> Rows, int Total);

    private sealed record Outcome(bool Grouped, List<Section> Sections, int Total);

    private static Outcome BuildResults(string source, string q, SearchMode mode)
    {
        var sections = new List<Section>();
        if (source != "all")
        {
            var hits = UnifiedSearch.Search(source, q, mode, 50);
            var counted = Math.Max(hits.Total, hits.Rows.Count);
            if (hits.Rows.Count > 0)
            {
                sections.Add(new Section(null, hits.Rows, counted));
            }
            return new Outcome(false, sections, counted);
        }

        // „Навсякъде“: всички източници, групирани по вид, до GroupLimit на раздел.
        var total = 0;
        foreach (var (title, sources) in AllGroups)
        {
            var rows = new List<SearchRow>();
            var groupTotal = 0;
            foreach (var s in sources)
            {
                var hits = UnifiedSearch.Search(s, q, mode, UnifiedSearch.GroupLimit);
                groupTotal += hits.Total;
                foreach (var r in hits.Rows)
                {
                    if (rows.Count >= UnifiedSearch.GroupLimit)
                    {
                        break;
                    }
                    rows.Add(r);
                }
            }
            if (rows.Count == 0)
            {
                continue;
            }
            var counted = Math.Max(groupTotal, rows.Count);
            sections.Add(new Section(title, rows, counted));
            total += counted;
        }
        return new Outcome(true, sections, total);
    }

    private void RenderResults(Outcome outcome)
    {
        if (outcome.Sections.Count == 0)
        {
            _status.Text = "Няма попадения.";
            return;
        }

        if (!outcome.Grouped)
        {
            var only = outcome.Sections[0];
            _status.Text = only.Total > only.Rows.Count
                ? $"Намерени: {only.Total} (показани първите {only.Rows.Count})"
                : $"Намерени: {only.Total}";
            foreach (var row in only.Rows)
            {
                _results.Children.Add(ResultButton(row));
            }
            return;
        }

        _status.Text = $"Намерени общо: {outcome.Total} (показани първите {UnifiedSearch.GroupLimit} от всеки раздел)";
        foreach (var section in outcome.Sections)
        {
            _results.Children.Add(new TextBlock
            {
                Text = $"{section.Title} ({section.Total})",
                FontSize = 15,
                FontWeight = FontWeight.SemiBold,
                Opacity = 0.75,
                Margin = new Thickness(0, 12, 0, 0),
                TextWrapping = TextWrapping.Wrap
            });
            foreach (var row in section.Rows)
            {
                _results.Children.Add(ResultButton(row));
            }
        }
    }
    private Button ResultButton(SearchRow row)
    {
        var stack = new StackPanel { Spacing = 2 };
        stack.Children.Add(new TextBlock
        {
            Text = row.Title,
            FontSize = 16,
            FontWeight = FontWeight.SemiBold,
            TextWrapping = TextWrapping.Wrap
        });
        if (!string.IsNullOrWhiteSpace(row.Subtitle))
        {
            stack.Children.Add(new TextBlock
            {
                Text = row.Subtitle,
                FontSize = 12,
                Opacity = 0.6,
                TextWrapping = TextWrapping.Wrap
            });
        }
        if (!string.IsNullOrWhiteSpace(row.Snippet))
        {
            stack.Children.Add(new TextBlock
            {
                Text = row.Snippet,
                FontSize = 13,
                Opacity = 0.75,
                TextWrapping = TextWrapping.Wrap
            });
        }
        var b = new Button { Content = stack, Classes = { "tile" }, Padding = new Thickness(16, 10), FontSize = 15 };
        b.Click += (_, _) => Open(row);
        return b;
    }

    /// <summary>Отваря съответния екран (както досега за всеки източник).</summary>
    private void Open(SearchRow row)
    {
        switch (row.Source)
        {
            case "besedi" when row.Payload is BesedaSummary s:
                _shell.Show(new BesedaReadPage(_shell, s), s.Name);
                break;

            case "molitvi":
            case "formuli":
            {
                if (row.Payload is not int id)
                {
                    break;
                }
                var item = FindSimple(row.Source, id);
                if (item != null)
                {
                    var title = string.IsNullOrWhiteSpace(row.Title) ? item.Title : row.Title;
                    _shell.Show(new SimpleTextReadPage(_shell, item, row.Source), title);
                }
                break;
            }

            case "songs":
            {
                if (row.Payload is not int songId)
                {
                    break;
                }
                var song = new MusicStore().SongById(songId);
                if (song != null)
                {
                    _shell.Show(new SongPage(_shell, song), song.Title);
                }
                break;
            }

            case "nauka" when row.Payload is NaukaChapter chapter:
                _shell.Show(new NaukaChapterPage(_shell, chapter), chapter.Title);
                break;

            case "zavet" when row.Payload is int startId:
                _shell.Show(new ZavetChapterPage(_shell, startId), "Завета на цветните лъчи");
                break;

            case "extra" when row.Payload is ExtraStore.Item item:
                _shell.Show(new ExtraReaderPage(_shell, item), item.Title);
                break;
        }
    }

    private SimpleText? FindSimple(string source, int id)
    {
        if (source == "molitvi")
        {
            _molitvi ??= new BookStore().Molitvi();
            return _molitvi.FirstOrDefault(x => x.Id == id);
        }
        _formuli ??= new BookStore().Formuli();
        return _formuli.FirstOrDefault(x => x.Id == id);
    }
}

/// <summary>Настройки — четене, резервно копие и „За приложението“.</summary>
public sealed class SettingsPage : UserControl
{
    private readonly MainWindow _shell;
    private readonly TextBlock _status;
    private readonly Slider _slider;
    private readonly TextBlock _sizeText;
    private readonly CheckBox _twoPageBox;
    private readonly Button _scrollButton;
    private readonly Button _bookButton;

    private const string BackupHint =
        "Резервното копие е .zip файл с любимите, бележките, маркерите, плейлистите и настройките. " +
        "Не съдържа беседите, музиката и картинките. Пази го на флашка или в папка, която се синхронизира.";

    public SettingsPage(MainWindow shell)
    {
        _shell = shell;
        var panel = new StackPanel { Margin = new Thickness(24), Spacing = 12, MaxWidth = 720 };

        // --- Четец ---
        panel.Children.Add(SectionTitle("Четец"));

        _sizeText = new TextBlock { Text = $"Размер на текста: {shell.Settings.TextSize}", FontSize = 16 };
        _slider = new Slider
        {
            Minimum = 14,
            Maximum = 30,
            TickFrequency = 1,
            IsSnapToTickEnabled = true,
            Value = shell.Settings.TextSize,
            Width = 420
        };
        _slider.PropertyChanged += (_, e) =>
        {
            if (e.Property == Slider.ValueProperty)
            {
                shell.Settings.TextSize = (int)_slider.Value;
                _sizeText.Text = $"Размер на текста: {shell.Settings.TextSize}";
                shell.Settings.Save();
            }
        };

        panel.Children.Add(_sizeText);
        panel.Children.Add(_slider);

        // Начин на четене: „Превъртане“ (досегашният изглед) или „Книга“ (страница по страница).
        panel.Children.Add(new TextBlock
        {
            Text = "Начин на четене",
            FontSize = 16,
            Margin = new Thickness(0, 10, 0, 0)
        });
        var modeRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        _scrollButton = new Button { Content = "Превъртане", FontSize = 15 };
        _bookButton = new Button { Content = "Книга", FontSize = 15 };
        modeRow.Children.Add(_scrollButton);
        modeRow.Children.Add(_bookButton);
        panel.Children.Add(modeRow);
        panel.Children.Add(Ui.Muted("„Книга“ показва текста страница по страница, като в iBooks. „Превъртане“ е досегашният изглед."));

        // Десктоп: „Две страници една до друга“ — винаги налична настройка (важи в режим „Книга“).
        _twoPageBox = new CheckBox
        {
            Content = "Две страници една до друга",
            IsChecked = shell.Settings.TwoPage,
            FontSize = 15
        };
        panel.Children.Add(_twoPageBox);
        panel.Children.Add(Ui.Muted("Важи в режим „Книга“ на десктоп: показва две последователни страници една до друга (при достатъчно широка страница)."));

        RefreshModeButtons();

        _scrollButton.Click += (_, _) =>
        {
            shell.Settings.Mode = ReadingMode.Scroll;
            shell.Settings.Save();
            RefreshModeButtons();
        };
        _bookButton.Click += (_, _) =>
        {
            shell.Settings.Mode = ReadingMode.Book;
            shell.Settings.Save();
            RefreshModeButtons();
        };
        _twoPageBox.PropertyChanged += (_, e) =>
        {
            if (e.Property == CheckBox.IsCheckedProperty)
            {
                shell.Settings.TwoPage = _twoPageBox.IsChecked == true;
                shell.Settings.Save();
            }
        };

        // --- Резервно копие ---
        panel.Children.Add(SectionTitle("Резервно копие", top: 18));

        var backupRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var createButton = new Button { Content = "Създай резервно копие…", FontSize = 15 };
        var restoreButton = new Button { Content = "Възстанови от резервно копие…", FontSize = 15 };
        backupRow.Children.Add(createButton);
        backupRow.Children.Add(restoreButton);
        panel.Children.Add(backupRow);

        _status = new TextBlock { FontSize = 14, TextWrapping = TextWrapping.Wrap, Opacity = 0.85 };
        panel.Children.Add(_status);
        panel.Children.Add(Ui.Muted(BackupHint));

        createButton.Click += async (_, _) => await CreateBackupAsync();
        restoreButton.Click += async (_, _) => await RestoreBackupAsync();

        // --- За приложението ---
        panel.Children.Add(SectionTitle("За приложението", top: 18));
        panel.Children.Add(new TextBlock { Text = $"Версия {AppInfo.Version}", FontSize = 15 });
        var site = Ui.Link("beinsadouno.org", () => Ui.OpenExternal(this, AppInfo.Website));
        site.HorizontalAlignment = HorizontalAlignment.Left;
        panel.Children.Add(site);
        panel.Children.Add(new TextBlock
        {
            Text = AppInfo.AboutLine,
            FontSize = 14,
            Opacity = 0.8,
            TextWrapping = TextWrapping.Wrap,
            LineHeight = 22,
            Margin = new Thickness(0, 8, 0, 0)
        });
        panel.Children.Add(new TextBlock
        {
            Text = AppInfo.ThanksLine,
            FontSize = 14,
            Opacity = 0.8,
            TextWrapping = TextWrapping.Wrap,
            LineHeight = 22,
            Margin = new Thickness(0, 10, 0, 0)
        });

        Content = new ScrollViewer { Content = panel };
    }

    private static TextBlock SectionTitle(string text, double top = 0) => new()
    {
        Text = text,
        FontSize = 18,
        FontWeight = FontWeight.SemiBold,
        Margin = new Thickness(0, top, 0, 0)
    };

    private void RefreshModeButtons()
    {
        var book = _shell.Settings.Mode == ReadingMode.Book;
        _scrollButton.Classes.Set("accent", !book);
        _bookButton.Classes.Set("accent", book);
    }

    // MARK: - Резервно копие

    private async Task CreateBackupAsync()
    {
        try
        {
            var suggested = BackupService.DefaultFileName() + ".zip";
            var path = await FileDialogs.Save(this, "Запази резервното копие", suggested);
            if (string.IsNullOrWhiteSpace(path))
            {
                return;
            }
            _status.Text = "Записва…";
            var result = await Task.Run(() => BackupService.Create(path!));
            _status.Text = result.Ok ? $"Готово. {result.Message}\n{path}" : result.Message;
        }
        catch (Exception ex)
        {
            _status.Text = $"Грешка: {ex.Message}";
        }
    }

    private async Task RestoreBackupAsync()
    {
        try
        {
            var path = await FileDialogs.Open(this, "Избери резервно копие");
            if (string.IsNullOrWhiteSpace(path))
            {
                return;
            }
            _status.Text = "Проверява…";
            var inspect = await Task.Run(() => BackupService.Inspect(path!));
            if (!inspect.Ok || inspect.Data == null)
            {
                _status.Text = inspect.Message;
                return;
            }
            _status.Text = "";
            if (!await ConfirmRestoreAsync(inspect.Message))
            {
                _status.Text = "Отказано — нищо не е променено.";
                return;
            }
            _status.Text = "Възстановява…";
            var result = await Task.Run(() => BackupService.Restore(inspect.Data!));
            if (result.Ok)
            {
                ApplyRestoredSettings(AppSettings.Load());
                _status.Text = $"Готово. {result.Message}";
            }
            else
            {
                _status.Text = result.Message;
            }
        }
        catch (Exception ex)
        {
            _status.Text = $"Грешка: {ex.Message}";
        }
    }

    /// <summary>Пренася възстановените настройки в живите настройки и в контролите на екрана.</summary>
    private void ApplyRestoredSettings(AppSettings loaded)
    {
        _shell.Settings.TextSize = loaded.TextSize;
        _shell.Settings.ViewMode = loaded.ViewMode;
        _shell.Settings.TwoPage = loaded.TwoPage;
        _slider.Value = loaded.TextSize;
        _twoPageBox.IsChecked = loaded.TwoPage;
        _sizeText.Text = $"Размер на текста: {_shell.Settings.TextSize}";
        RefreshModeButtons();
    }

    private async Task<bool> ConfirmRestoreAsync(string summary)
    {
        var dialog = new Window
        {
            Title = "Възстановяване от резервно копие",
            Width = 560,
            SizeToContent = SizeToContent.Height,
            CanResize = false,
            ShowInTaskbar = false,
            WindowStartupLocation = WindowStartupLocation.CenterOwner
        };
        var ok = new Button { Content = "Възстанови", FontSize = 15, Classes = { "accent" } };
        var cancel = new Button { Content = "Отказ", FontSize = 15, IsCancel = true };
        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 8,
            HorizontalAlignment = HorizontalAlignment.Right,
            Margin = new Thickness(0, 8, 0, 0)
        };
        buttons.Children.Add(cancel);
        buttons.Children.Add(ok);

        var content = new StackPanel { Margin = new Thickness(22), Spacing = 12 };
        content.Children.Add(new TextBlock { Text = summary, FontSize = 15, TextWrapping = TextWrapping.Wrap });
        content.Children.Add(new TextBlock
        {
            Text = "Възстановяването ще замени текущите любими, бележки, маркери, плейлисти и настройки. Продължи?",
            FontSize = 14,
            Opacity = 0.8,
            TextWrapping = TextWrapping.Wrap
        });
        content.Children.Add(buttons);
        dialog.Content = content;

        var confirmed = false;
        ok.Click += (_, _) =>
        {
            confirmed = true;
            dialog.Close();
        };
        cancel.Click += (_, _) => dialog.Close();
        await dialog.ShowDialog(_shell);
        return confirmed;
    }
}

/// <summary>Диалози за избор на файл: първо през Avalonia (StorageProvider),
/// а ако платформата няма такъв (напр. без xdg-desktop-portal) — през zenity.</summary>
internal static class FileDialogs
{
    public static Task<string?> Save(Visual from, string title, string suggestedName)
    {
        var documents = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
        var suggested = string.IsNullOrWhiteSpace(documents)
            ? suggestedName
            : Path.Combine(documents, suggestedName);
        return Pick(from, title, save: true, new[] { "*.zip" }, suggested);
    }

    public static Task<string?> Open(Visual from, string title)
    {
        return Pick(from, title, save: false, new[] { "*.zip", "*.json" }, null);
    }

    private static async Task<string?> Pick(Visual from, string title, bool save, string[] patterns, string? suggestedPath)
    {
        try
        {
            var top = TopLevel.GetTopLevel(from);
            var provider = top?.StorageProvider;
            if (provider != null && (save ? provider.CanSave : provider.CanOpen))
            {
                var types = new[]
                {
                    new FilePickerFileType("Резервно копие на „Пробуждане“") { Patterns = patterns }
                };
                // Отваря диалога в папка „Документи“ (ако системата я дава).
                IStorageFolder? start = null;
                try
                {
                    start = await provider.TryGetWellKnownFolderAsync(WellKnownFolder.Documents);
                }
                catch
                {
                    // без начална папка — диалогът решава сам
                }
                if (save)
                {
                    var file = await provider.SaveFilePickerAsync(new FilePickerSaveOptions
                    {
                        Title = title,
                        SuggestedFileName = Path.GetFileName(suggestedPath ?? "probujdane-backup.zip"),
                        SuggestedStartLocation = start,
                        DefaultExtension = "zip",
                        FileTypeChoices = types,
                        ShowOverwritePrompt = true
                    });
                    if (file == null)
                    {
                        return null;
                    }
                    return LocalPath(file);
                }
                else
                {
                    var files = await provider.OpenFilePickerAsync(new FilePickerOpenOptions
                    {
                        Title = title,
                        AllowMultiple = false,
                        SuggestedStartLocation = start,
                        FileTypeFilter = types
                    });
                    if (files == null || files.Count == 0)
                    {
                        return null;
                    }
                    return LocalPath(files[0]);
                }
            }
        }
        catch
        {
            // няма работещ доставчик на диалози — пробваме zenity
        }
        return await Zenity(title, save, patterns, suggestedPath);
    }

    private static string? LocalPath(IStorageFile file)
    {
        var path = file.TryGetLocalPath();
        return string.IsNullOrWhiteSpace(path) ? file.Path.LocalPath : path;
    }

    private static async Task<string?> Zenity(string title, bool save, string[] patterns, string? suggestedPath)
    {
        try
        {
            var psi = new ProcessStartInfo("zenity")
            {
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false
            };
            psi.ArgumentList.Add("--file-selection");
            if (save)
            {
                psi.ArgumentList.Add("--save");
                psi.ArgumentList.Add("--confirm-overwrite");
            }
            psi.ArgumentList.Add("--title");
            psi.ArgumentList.Add(title);
            if (!string.IsNullOrWhiteSpace(suggestedPath))
            {
                psi.ArgumentList.Add("--filename");
                psi.ArgumentList.Add(suggestedPath);
            }
            psi.ArgumentList.Add("--file-filter");
            psi.ArgumentList.Add($"Резервно копие на „Пробуждане“ | {string.Join(" ", patterns)}");

            using var p = Process.Start(psi);
            if (p == null)
            {
                return null;
            }
            var output = await p.StandardOutput.ReadToEndAsync();
            await p.WaitForExitAsync();
            var path = output.Split('\n', StringSplitOptions.RemoveEmptyEntries)
                .Select(l => l.Trim())
                .FirstOrDefault(l => l.Length > 0);
            return p.ExitCode == 0 && !string.IsNullOrWhiteSpace(path) ? path : null;
        }
        catch
        {
            return null;
        }
    }
}
