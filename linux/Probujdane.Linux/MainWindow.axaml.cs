using Avalonia.Controls;
using Avalonia.Interactivity;

namespace Probujdane.Linux;

public partial class MainWindow : Window
{
    /// <summary>Настройки (размер на шрифта и др.).</summary>
    public Probujdane.Core.AppSettings Settings { get; } = Probujdane.Core.AppSettings.Load();

    private readonly Stack<(Control View, string Title)> _history = new();
    private Control? _current;

    public MainWindow()
    {
        InitializeComponent();
        Show(new HomePage(this), "Пробуждане", push: false);
    }

    public void Show(Control view, string title, bool push = true)
    {
        if (push && _current != null)
        {
            _history.Push((_current, TitleText.Text ?? "Пробуждане"));
        }
        _current = view;
        ContentHost.Content = view;
        TitleText.Text = title;
        Title = title == "Пробуждане" ? "Пробуждане" : $"{title} — Пробуждане";
        BackButton.IsVisible = _history.Count > 0;
    }

    public void Back()
    {
        if (_history.Count == 0)
        {
            return;
        }
        var (view, title) = _history.Pop();
        _current = view;
        ContentHost.Content = view;
        TitleText.Text = title;
        Title = title == "Пробуждане" ? "Пробуждане" : $"{title} — Пробуждане";
        BackButton.IsVisible = _history.Count > 0;
    }

    private void OnBackClick(object? sender, RoutedEventArgs e) => Back();
}
