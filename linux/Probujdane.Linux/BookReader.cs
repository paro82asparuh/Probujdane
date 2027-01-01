using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Media.TextFormatting;
using Avalonia.Threading;
using Probujdane.Core;

namespace Probujdane.Linux;

/// <summary>Вид на абзац в режим „Книга“.</summary>
public enum BookParaKind
{
    Title,
    Heading,
    Body,
    Centered,
    Caption,
    /// <summary>Завършек на беседа (напр. „Изнесена в София, 29 март 1914 г.“) — центриран, по-сив ред.</summary>
    Closing
}

/// <summary>Едно парче съдържание в режим „Книга“: абзац текст или картинка.</summary>
public sealed class BookPara
{
    public string Text = "";
    public BookParaKind Kind = BookParaKind.Body;
    public bool Bold;

    /// <summary>Картинка: ако е зададена, абзацът е страница с картинка.</summary>
    public Bitmap? Image;
    public string ImageAlt = "";

    public static BookPara P(string text, BookParaKind kind = BookParaKind.Body, bool bold = false) =>
        new() { Text = text, Kind = kind, Bold = bold };

    public static BookPara Img(Bitmap? bmp, string alt = "") =>
        new() { Image = bmp, ImageAlt = alt };
}

/// <summary>Част от абзац, която се събира на една страница.</summary>
internal sealed class BookBlock
{
    public string Text = "";
    public BookParaKind Kind = BookParaKind.Body;
    public bool Bold;
    public int ParaId;
    public double GapAfter;
    public double FontSize;
    public double LineHeight;
}

/// <summary>Една страница: текстови блокове или картинка (като в iBooks).</summary>
internal sealed class BookPage
{
    public List<BookBlock> Blocks { get; } = new();
    public Bitmap? Image { get; set; }
    public string ImageAlt { get; set; } = "";
}

/// <summary>
/// Разделя абзаците на страници, които се събират в даден правоъгълник.
/// Мери с <see cref="TextLayout"/> — същият layout, с който после се рисува текстът,
/// затова измереното и нарисуваното съвпадат.
/// </summary>
internal static class BookPaginator
{
    public const double LineHeightFactor = 1.5;
    public const double ParaGapFactor = 0.6;

    /// <summary>Малък горен отстъп на всяка страница — текстът да не е залепен за горния ръб.</summary>
    public const double PageTopPad = 10;

    public static double FontSize(BookParaKind k, double baseSize) => k switch
    {
        BookParaKind.Title => baseSize + 8,
        BookParaKind.Heading => baseSize + 3,
        BookParaKind.Caption => Math.Max(10, baseSize - 3),
        BookParaKind.Closing => Math.Max(10, baseSize - 3),
        _ => baseSize
    };

    public static bool IsBold(BookPara p) =>
        p.Bold || p.Kind is BookParaKind.Title or BookParaKind.Heading;

    public static TextAlignment Align(BookParaKind k) =>
        k is BookParaKind.Title or BookParaKind.Centered or BookParaKind.Closing
            ? TextAlignment.Center
            : TextAlignment.Left;

    /// <summary>Отстояние след абзаца: заглавие/подзаглавие/надпис дишат повече от обикновен текст.</summary>
    public static double GapAfter(BookParaKind k, double fs) => k switch
    {
        BookParaKind.Title => fs * 1.1,
        BookParaKind.Heading => fs * 0.8,
        BookParaKind.Caption => fs * 1.0,
        BookParaKind.Closing => 0,
        _ => fs * ParaGapFactor
    };

    /// <summary>Отстояние преди абзаца (само завършващият ред на беседата).</summary>
    public static double GapBefore(BookParaKind k, double fs) =>
        k == BookParaKind.Closing ? fs * 0.8 : 0;

    /// <summary>
    /// Шрифтът и за измерване, и за рисуване — ЕДИН И СЪЩ. Иначе TextLayout мери с
    /// „$Default“ (друг fallback шрифт), а SelectableTextBlock наследява Inter от
    /// прозореца и редовете излизат с 1–2 по-малко от измерените (празнина отдолу).
    /// </summary>
    public static readonly FontFamily BookFontFamily = new("fonts:Inter#Inter, $Default");

    public static Typeface Face(bool bold) =>
        new(BookFontFamily, FontStyle.Normal, bold ? FontWeight.SemiBold : FontWeight.Normal);

    private static readonly IBrush MeasureBrush = Brushes.Gray;

    public static List<BookPage> Paginate(IReadOnlyList<BookPara> paras, double baseSize,
        double pageWidth, double pageHeight)
    {
        var pages = new List<BookPage>();
        // Горният отстъп се маха от мястото за текст — иначе последният ред ще излезе
        // извън страницата (рисува се с отстъп PageTopPad).
        var usableHeight = pageHeight - PageTopPad;
        if (pageWidth < 60 || usableHeight < 60)
        {
            return pages;
        }

        var current = new BookPage();
        double used = 0;
        var paraId = 0;

        void Flush()
        {
            if (current.Blocks.Count > 0 || current.Image != null)
            {
                pages.Add(current);
                current = new BookPage();
            }
            current.Blocks.Clear();
            current.Image = null;
            current.ImageAlt = "";
            used = 0;
        }

        foreach (var para in paras)
        {
            paraId++;
            if (para.Image != null)
            {
                Flush();
                current.Image = para.Image;
                current.ImageAlt = para.ImageAlt;
                Flush();
                continue;
            }

            var raw = (para.Text ?? "").Replace("\r\n", "\n").Replace('\r', '\n').Trim();
            if (raw.Length == 0)
            {
                continue;
            }

            var fs = FontSize(para.Kind, baseSize);
            var lh = fs * LineHeightFactor;
            var gap = GapAfter(para.Kind, fs);
            var before = GapBefore(para.Kind, fs);
            var face = Face(IsBold(para));
            var align = Align(para.Kind);

            void AddPiece(string piece, double height)
            {
                var continuing = current.Blocks.Count > 0 && current.Blocks[^1].ParaId == paraId;
                if (continuing)
                {
                    current.Blocks[^1].Text += piece;
                    used += height;
                    return;
                }
                var head = piece.TrimStart();
                if (head.Length == 0)
                {
                    return;
                }
                current.Blocks.Add(new BookBlock
                {
                    Text = head,
                    Kind = para.Kind,
                    Bold = IsBold(para),
                    ParaId = paraId,
                    GapAfter = gap,
                    FontSize = fs,
                    LineHeight = lh
                });
                used += height + gap + before;
            }

            var remaining = raw;
            var guard = 0;
            while (remaining.Length > 0 && guard++ < 20000)
            {
                var continuingPara = current.Blocks.Count > 0 && current.Blocks[^1].ParaId == paraId;
                var availH = usableHeight - used - (continuingPara ? 0 : gap + before);
                if (availH < lh * 0.95 && current.Blocks.Count > 0)
                {
                    Flush();
                    continue;
                }
                if (availH < lh * 0.95)
                {
                    // Празна страница, а мястото е по-малко от един ред — слагаме поне един ред.
                    availH = lh * 1.05;
                }

                // Прозорец от текст, който приблизително покрива страницата.
                var linesEstimate = (int)Math.Ceiling(availH / Math.Max(1, lh)) + 1;
                var charW = Math.Max(4, fs * 0.52);
                var charsPerLine = Math.Max(8, (int)Math.Ceiling(pageWidth / charW));
                var window = charsPerLine * linesEstimate;
                var cut = Math.Min(remaining.Length, window);
                var whole = cut >= remaining.Length;
                if (!whole)
                {
                    // Не режем дума по средата: връщаме се до началото на последната дума.
                    var c2 = cut;
                    var floor = Math.Max(1, cut - charsPerLine);
                    while (c2 > floor && !char.IsWhiteSpace(remaining[c2 - 1]) && !char.IsWhiteSpace(remaining[c2]))
                    {
                        c2--;
                    }
                    if (c2 > 0)
                    {
                        cut = c2;
                    }
                }
                var candidate = whole ? remaining : remaining.Substring(0, cut);
                if (candidate.Length == 0)
                {
                    candidate = remaining;
                    whole = true;
                    cut = remaining.Length;
                }

                var layout = new TextLayout(candidate, face, fs, MeasureBrush,
                    textAlignment: align, textWrapping: TextWrapping.Wrap, textTrimming: TextTrimming.None,
                    maxWidth: pageWidth, maxHeight: double.PositiveInfinity, lineHeight: lh);

                double fitH = 0;
                var visible = 0;
                var total = 0;
                var endChar = 0;
                var firstEnd = 0;
                foreach (var line in layout.TextLines)
                {
                    total++;
                    if (total == 1)
                    {
                        firstEnd = line.FirstTextSourceIndex + line.Length;
                    }
                    if (fitH + line.Height > availH + 0.5)
                    {
                        break;
                    }
                    fitH += line.Height;
                    visible++;
                    endChar = Math.Max(endChar, line.FirstTextSourceIndex + line.Length);
                }

                if (total == 0)
                {
                    break;
                }
                if (visible == 0)
                {
                    // Нищо не се побира: взимаме първия ред (или поне един знак), за да има напредък.
                    if (current.Blocks.Count > 0)
                    {
                        Flush();
                        continue;
                    }
                    visible = 1;
                    fitH = layout.TextLines[0].Height;
                    endChar = Math.Max(firstEnd, 1);
                }

                var allFit = visible >= total;
                var pageFull = !allFit;
                var rawEnd = allFit
                    ? (whole ? remaining.Length : cut)
                    : Math.Clamp(endChar, 1, remaining.Length);

                var pieceRaw = remaining.Substring(0, rawEnd);
                remaining = remaining.Substring(rawEnd);

                string piece;
                if (pageFull)
                {
                    // Абзацът се цепи на две страници. Махаме празните знаци в края:
                    // самостоятелният layout на парчето иначе прави празен последен ред
                    // (отрязаният интервал), който не е влязъл в сметката и текстът
                    // излиза с един ред по-висок от страницата.
                    piece = pieceRaw.TrimEnd();
                    if (piece.Length == 0)
                    {
                        piece = pieceRaw;
                    }
                    else if (piece.Length < pieceRaw.Length)
                    {
                        remaining = remaining.TrimStart();
                    }
                }
                else
                {
                    // Цялото парче се събира — пазим текста точно както е (за да не
                    // слепим думи при продължаване на същия блок).
                    piece = pieceRaw;
                }

                // Мерим ТОЧНО парчето, което ще се нарисува — височината на блока
                // в SelectableTextBlock трябва да съвпада с отчетеното тук.
                var pieceH = piece == candidate
                    ? layout.Height
                    : new TextLayout(piece, face, fs, MeasureBrush, textAlignment: align,
                        textWrapping: TextWrapping.Wrap, textTrimming: TextTrimming.None,
                        maxWidth: pageWidth, maxHeight: double.PositiveInfinity, lineHeight: lh).Height;

                AddPiece(piece, pieceH);

                if (pageFull)
                {
                    Flush();
                }
            }
        }
        Flush();
        return pages;
    }
}

/// <summary>
/// Режим „Книга“: страница по страница като в iBooks. На десктоп при включена настройка
/// „Две страници една до друга“ показва по две страници. Прелиства се с бутоните,
/// стрелките/интервала, колелцето на мишката или с плъзгане; долу има брояч „3 / 87“.
/// </summary>
public sealed class BookPagedView : UserControl
{
    private readonly AppSettings _settings;
    private readonly List<BookPara> _paras;

    private readonly Grid _pageArea;
    private readonly Grid _pageHost;
    private readonly TextBlock _counter;
    private readonly Button _prevButton;
    private readonly Button _nextButton;
    private readonly TextBlock _emptyText;

    private List<BookPage> _pages = new();
    private int _pos;
    private bool _two;
    private double _colW;
    private double _colH;
    private string _builtKey = "";
    private DispatcherTimer? _rebuildTimer;
    private Point? _pressPoint;
    private const double WheelThreshold = 0.5;
    private double _wheelX;
    private double _wheelY;

    public BookPagedView(IReadOnlyList<BookPara> paras, AppSettings settings)
    {
        _paras = paras.ToList();
        _settings = settings;

        _pageHost = new Grid { ClipToBounds = true, HorizontalAlignment = HorizontalAlignment.Stretch };
        _emptyText = new TextBlock
        {
            Text = "Няма текст.",
            FontSize = 15,
            Opacity = 0.6,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center,
            IsVisible = false
        };
        _pageArea = new Grid
        {
            ClipToBounds = true,
            Margin = new Thickness(24, 14, 24, 4),
            Background = Brushes.Transparent // за да хваща колелцето/кликовете/плъзгането
        };
        _pageArea.Children.Add(_pageHost);
        _pageArea.Children.Add(_emptyText);

        _prevButton = new Button
        {
            Content = "‹",
            FontSize = 20,
            Width = 42,
            Padding = new Thickness(0),
            HorizontalContentAlignment = HorizontalAlignment.Center,
            VerticalContentAlignment = VerticalAlignment.Center
        };
        ToolTip.SetTip(_prevButton, "Предишна страница");
        _prevButton.Click += (_, _) => Turn(-1);

        _nextButton = new Button
        {
            Content = "›",
            FontSize = 20,
            Width = 42,
            Padding = new Thickness(0),
            HorizontalContentAlignment = HorizontalAlignment.Center,
            VerticalContentAlignment = VerticalAlignment.Center
        };
        ToolTip.SetTip(_nextButton, "Следваща страница");
        _nextButton.Click += (_, _) => Turn(1);

        _counter = new TextBlock
        {
            FontSize = 13,
            Opacity = 0.7,
            VerticalAlignment = VerticalAlignment.Center,
            HorizontalAlignment = HorizontalAlignment.Center
        };

        var footer = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 12,
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(0, 2, 0, 8)
        };
        footer.Children.Add(_prevButton);
        footer.Children.Add(_counter);
        footer.Children.Add(_nextButton);

        var root = new Grid { RowDefinitions = new RowDefinitions("*,Auto") };
        root.Children.Add(_pageArea);
        Grid.SetRow(footer, 1);
        root.Children.Add(footer);

        Content = root;

        Focusable = true;
        AddHandler(KeyDownEvent, OnKeyDown, RoutingStrategies.Tunnel);
        AddHandler(PointerPressedEvent, OnPointerPressed, RoutingStrategies.Tunnel);
        AddHandler(PointerReleasedEvent, OnPointerReleased, RoutingStrategies.Tunnel);
        PointerWheelChanged += OnWheel;
        _pageArea.SizeChanged += (_, _) => ScheduleRebuild();
        AttachedToVisualTree += (_, _) =>
        {
            ScheduleRebuild();
            Dispatcher.UIThread.Post(() => Focus(), DispatcherPriority.Input);
        };
    }

    private int Columns => _two ? 2 : 1;

    private int SpreadCount => _pages.Count == 0 ? 0 : (_two ? (_pages.Count + 1) / 2 : _pages.Count);

    /// <summary>Брой страници (след пагинацията).</summary>
    public int PageCount => _pages.Count;

    /// <summary>Текущ брояч, напр. „3 / 87“ или „3–4 / 87“.</summary>
    public string PageLabel => CounterText();

    public void NextPage() => Turn(1);

    public void PreviousPage() => Turn(-1);

    /// <summary>Сменя съдържанието (напр. превключване „Нова редакция“ / „Стар правопис“).</summary>
    public void SetParas(IReadOnlyList<BookPara> paras)
    {
        _paras.Clear();
        _paras.AddRange(paras);
        _pos = 0;
        _builtKey = "";
        _pages = new List<BookPage>();
        _two = false;
        ScheduleRebuild();
    }

    private void ScheduleRebuild()
    {
        if (_rebuildTimer == null)
        {
            _rebuildTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(120) };
            _rebuildTimer.Tick += (_, _) =>
            {
                _rebuildTimer?.Stop();
                RebuildNow();
            };
        }
        _rebuildTimer.Stop();
        _rebuildTimer.Start();
    }

    private void RebuildNow()
    {
        var size = _pageArea.Bounds.Size;
        if (size.Width < 80 || size.Height < 80)
        {
            return;
        }

        var gap = 28.0;
        var two = _settings.TwoPage && size.Width >= 560;
        var colW = two ? Math.Max(120, (size.Width - gap) / 2) : size.Width;
        var colH = Math.Max(80, size.Height);
        var textSize = _settings.TextSize;

        var key = $"{Math.Round(colW)}x{Math.Round(colH)}|{textSize}|{(two ? 2 : 1)}|{_paras.Count}";
        if (key == _builtKey && _pages.Count > 0)
        {
            return;
        }
        _builtKey = key;
        _two = two;
        _colW = colW;
        _colH = Math.Max(80, colH - 4); // малко място за дъхане

        // Височината за пагинация е точно височината на страницата (_colH) —
        // измереното с TextLayout съвпада с нарисуваното от SelectableTextBlock.
        _pages = BookPaginator.Paginate(_paras, textSize, _colW, _colH);
        if (_pos >= SpreadCount)
        {
            _pos = Math.Max(0, SpreadCount - 1);
        }
        Render();
    }

    private void Render()
    {
        _pageHost.Children.Clear();
        _pageHost.RowDefinitions.Clear();
        _pageHost.ColumnDefinitions.Clear();

        var total = _pages.Count;
        _emptyText.IsVisible = total == 0;
        _counter.Text = CounterText();
        _prevButton.IsEnabled = _pos > 0;
        _nextButton.IsEnabled = _pos < SpreadCount - 1;

        if (total == 0)
        {
            return;
        }

        var columns = Columns;
        var gap = _two ? 28.0 : 0.0;
        _pageHost.ColumnDefinitions.Add(new ColumnDefinition(new GridLength(_colW, GridUnitType.Pixel)));
        if (columns == 2)
        {
            _pageHost.ColumnDefinitions.Add(new ColumnDefinition(new GridLength(gap, GridUnitType.Pixel)));
            _pageHost.ColumnDefinitions.Add(new ColumnDefinition(new GridLength(_colW, GridUnitType.Pixel)));
        }

        for (var c = 0; c < columns; c++)
        {
            var pageIndex = _pos * columns + c;
            if (pageIndex >= _pages.Count)
            {
                break;
            }
            var pageView = BuildPage(_pages[pageIndex]);
            Grid.SetColumn(pageView, c * 2);
            _pageHost.Children.Add(pageView);
        }
    }

    private Control BuildPage(BookPage page)
    {
        var host = new Grid
        {
            Width = _colW,
            Height = _colH,
            ClipToBounds = true,
            VerticalAlignment = VerticalAlignment.Top
        };

        if (page.Image != null)
        {
            host.Children.Add(new Image
            {
                Source = page.Image,
                Stretch = Stretch.Uniform,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
                MaxWidth = _colW,
                MaxHeight = _colH
            });
            return host;
        }

        var stack = new StackPanel
        {
            Width = _colW,
            Orientation = Orientation.Vertical,
            VerticalAlignment = VerticalAlignment.Top,
            // Малък горен отстъп — текстът не е залепен за горния ръб (пагинацията го е отчела).
            Margin = new Thickness(0, BookPaginator.PageTopPad, 0, 0)
        };
        foreach (var b in page.Blocks)
        {
            var tb = new SelectableTextBlock
            {
                Text = b.Text,
                FontFamily = BookPaginator.BookFontFamily,
                FontSize = b.FontSize,
                LineHeight = b.LineHeight,
                FontWeight = b.Bold ? FontWeight.SemiBold : FontWeight.Normal,
                TextWrapping = TextWrapping.Wrap,
                TextAlignment = BookPaginator.Align(b.Kind),
                Width = _colW,
                Margin = new Thickness(0, 0, 0, b.GapAfter),
                // Завършващият ред на беседата е по-сив.
                Opacity = b.Kind == BookParaKind.Closing ? 0.55 : 1.0
            };
            stack.Children.Add(tb);
        }
        host.Children.Add(stack);
        return host;
    }

    private string CounterText()
    {
        var total = _pages.Count;
        if (total == 0)
        {
            return "";
        }
        var columns = Columns;
        if (columns == 2)
        {
            var first = Math.Min(_pos * 2 + 1, total);
            var second = Math.Min(_pos * 2 + 2, total);
            return first == second ? $"{first} / {total}" : $"{first}–{second} / {total}";
        }
        return $"{Math.Min(_pos + 1, total)} / {total}";
    }

    private CancellationTokenSource? _turnAnim;

    /// <summary>
    /// Плавно преливане при прелистване: новата страница изплува от прозрачност
    /// (Avalonia 11 няма 3D перспектива/curl и не анимира RenderTransform по ключови
    /// кадри, затова е кратък fade — 160 ms, който не бави четенето).
    /// </summary>
    private async void PlayTurnAnimation(int delta)
    {
        _turnAnim?.Cancel();
        var cts = new CancellationTokenSource();
        _turnAnim = cts;

        var anim = new Avalonia.Animation.Animation
        {
            Duration = TimeSpan.FromMilliseconds(160),
            Easing = new Avalonia.Animation.Easings.CubicEaseOut(),
            FillMode = Avalonia.Animation.FillMode.Forward,
            Children =
            {
                new Avalonia.Animation.KeyFrame
                {
                    Cue = new Avalonia.Animation.Cue(0d),
                    Setters = { new Avalonia.Styling.Setter(Visual.OpacityProperty, 0.0) }
                },
                new Avalonia.Animation.KeyFrame
                {
                    Cue = new Avalonia.Animation.Cue(1d),
                    Setters = { new Avalonia.Styling.Setter(Visual.OpacityProperty, 1.0) }
                }
            }
        };

        try
        {
            // Начално състояние още преди първия кадър — иначе страницата примигва.
            _pageHost.Opacity = 0.0;
            await anim.RunAsync(_pageHost, cts.Token);
        }
        catch (OperationCanceledException)
        {
            // прекъснато от ново прелистване — новата анимация поема нещата
        }
        finally
        {
            if (ReferenceEquals(_turnAnim, cts))
            {
                _pageHost.Opacity = 1.0;
            }
        }
    }

    private void Turn(int delta)
    {
        var next = _pos + delta;
        if (next < 0 || next >= SpreadCount)
        {
            return;
        }
        _pos = next;
        Render();
        PlayTurnAnimation(delta);
        Focus();
    }

    private void GoTo(int pos)
    {
        if (SpreadCount == 0)
        {
            return;
        }
        var next = Math.Clamp(pos, 0, SpreadCount - 1);
        if (next == _pos)
        {
            return;
        }
        var delta = next > _pos ? 1 : -1;
        _pos = next;
        Render();
        PlayTurnAnimation(delta);
        Focus();
    }

    private void OnKeyDown(object? sender, KeyEventArgs e)
    {
        if (e.Source is TextBox or ComboBox)
        {
            return;
        }
        switch (e.Key)
        {
            case Key.Left:
            case Key.PageUp:
            case Key.Up:
                Turn(-1);
                e.Handled = true;
                break;
            case Key.Right:
            case Key.PageDown:
            case Key.Down:
            case Key.Space:
                Turn(1);
                e.Handled = true;
                break;
            case Key.Home:
                GoTo(0);
                e.Handled = true;
                break;
            case Key.End:
                GoTo(SpreadCount - 1);
                e.Handled = true;
                break;
        }
    }

    private void OnPointerPressed(object? sender, PointerPressedEventArgs e)
    {
        Focus();
        if (e.Source is SelectableTextBlock)
        {
            _pressPoint = null;
            return;
        }
        _pressPoint = e.GetPosition(this);
    }

    private void OnPointerReleased(object? sender, PointerReleasedEventArgs e)
    {
        if (_pressPoint == null)
        {
            return;
        }
        var start = _pressPoint.Value;
        _pressPoint = null;
        var end = e.GetPosition(this);
        var dx = end.X - start.X;
        var dy = end.Y - start.Y;
        if (Math.Abs(dx) > 60 && Math.Abs(dx) > Math.Abs(dy) * 1.5)
        {
            Turn(dx < 0 ? 1 : -1);
        }
    }

    /// <summary>
    /// Колелце/тракпад: вертикално — надолу/нагоре; хоризонтално (Magic Mouse, тракпад) —
    /// надясно (Delta.X > 0) → следваща, наляво (Delta.X < 0) → предишна. При две посоки
    /// наведнъж се гледа по-голямата компонента. Малките делти се натрупват до праг,
    /// за да не се прелиства от всеки микро-жест.
    /// </summary>
    private void OnWheel(object? sender, PointerWheelEventArgs e)
    {
        var dx = e.Delta.X;
        var dy = e.Delta.Y;
        if (Math.Abs(dx) > Math.Abs(dy))
        {
            _wheelY = 0;
            _wheelX += dx;
            if (Math.Abs(_wheelX) >= WheelThreshold)
            {
                var dir = _wheelX > 0 ? 1 : -1;
                _wheelX = 0;
                Turn(dir);
            }
        }
        else if (dy != 0)
        {
            _wheelX = 0;
            _wheelY += dy;
            if (Math.Abs(_wheelY) >= WheelThreshold)
            {
                var dir = _wheelY > 0 ? -1 : 1; // надолу (Y < 0) → напред
                _wheelY = 0;
                Turn(dir);
            }
        }
        e.Handled = true;
    }
}
