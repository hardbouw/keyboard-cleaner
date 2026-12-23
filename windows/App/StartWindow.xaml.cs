using System.Windows;
using System.Windows.Threading;
using HBit.AboutKit;
using Microsoft.Win32;

namespace KeyboardCleaner;

internal partial class StartWindow : Window
{
    private const string Settings = @"HKEY_CURRENT_USER\Software\KeyboardCleaner";
    private static readonly int[] Choices = [1, 2, 5, 10, 15];
    private readonly DispatcherTimer _second = new() { Interval = TimeSpan.FromSeconds(1) };
    private int _count;
    internal readonly LockController Controller = new();
    internal static string Version => typeof(StartWindow).Assembly.GetName().Version?.ToString(2) ?? "";

    public StartWindow()
    {
        InitializeComponent();
        Minutes.ItemsSource = Choices.Select(m => $"{m} min").ToList();
        Minutes.SelectedIndex = Math.Max(0, Array.IndexOf(Choices, Registry.GetValue(Settings, "AutoUnlockMinutes", 5) as int? ?? 5));
        LockPointer.IsChecked = Registry.GetValue(Settings, "LockPointer", 0) is 1;
        _second.Tick += (_, _) => Tick();
        Controller.Unlocked += notice => { ShowNotice(notice); Activate(); };
        Closing += (_, e) => e.Cancel = Controller.IsLocked;
    }

    private void ShowNotice(string? text)
    {
        Notice.Text = text ?? "";
        Notice.Visibility = text is null ? Visibility.Collapsed : Visibility.Visible;
    }

    private void Start_Click(object sender, RoutedEventArgs e)
    {
        if (_second.IsEnabled) { SetCounting(false); return; }
        ShowNotice(null);
        Registry.SetValue(Settings, "AutoUnlockMinutes", Choices[Minutes.SelectedIndex]);
        Registry.SetValue(Settings, "LockPointer", LockPointer.IsChecked == true ? 1 : 0);
        _count = 3;
        SetCounting(true);
    }

    private void SetCounting(bool on)
    {
        _second.IsEnabled = on;
        StartButton.Content = on ? "Cancel" : "Start cleaning";
        Countdown.Text = on ? $"Locking in {_count}…" : "";
        LockPointer.IsEnabled = Minutes.IsEnabled = AboutLink.IsEnabled = !on;
    }

    private void Tick()
    {
        if (--_count > 0) { Countdown.Text = $"Locking in {_count}…"; return; }
        SetCounting(false);
        if (Controller.Lock(LockPointer.IsChecked == true, Choices[Minutes.SelectedIndex] * 60) is { } error) ShowNotice(error);
    }

    private void About_Click(object sender, RoutedEventArgs e) => AboutWindow.Show(this, Version);
}
