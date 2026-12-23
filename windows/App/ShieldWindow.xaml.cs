using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;

namespace KeyboardCleaner;

/// <summary>The black screen over one monitor.</summary>
internal partial class ShieldWindow : Window
{
    [DllImport("user32.dll")] private static extern bool SetWindowPos(nint hwnd, nint after, int x, int y, int w, int h, uint flags);

    private readonly LockController.Rect _screen;
    private bool _allowClose;

    public ShieldWindow(LockController.Rect screen, bool showButton, Action<bool> onButton)
    {
        InitializeComponent();
        _screen = screen;
        HoldButton.Visibility = showButton ? Visibility.Visible : Visibility.Collapsed;
        HoldButton.MouseLeftButtonDown += (_, _) => { HoldButton.CaptureMouse(); HoldButton.Background = Brush(0x59); onButton(true); };
        HoldButton.LostMouseCapture += (_, _) => { HoldButton.Background = Brush(0x26); onButton(false); };
        HoldButton.MouseLeftButtonUp += (_, _) => HoldButton.ReleaseMouseCapture();
        Closing += (_, e) => e.Cancel = !_allowClose;
        if (!showButton) Cursor = Cursors.None;
        Update(0, true, null);
    }

    private static SolidColorBrush Brush(byte alpha) => new(Color.FromArgb(alpha, 255, 255, 255));

    protected override void OnSourceInitialized(EventArgs e) { base.OnSourceInitialized(e); ToFront(); }
    protected override void OnDpiChanged(DpiScale oldDpi, DpiScale newDpi) { base.OnDpiChanged(oldDpi, newDpi); ToFront(); }

    /// <summary>Covers the whole monitor (in real pixels), above everything, without taking focus.</summary>
    public void ToFront() => SetWindowPos(new WindowInteropHelper(this).Handle, -1, _screen.Left, _screen.Top,
        _screen.Right - _screen.Left, _screen.Bottom - _screen.Top, 0x10);

    public void CloseShield() { _allowClose = true; Close(); }

    public void Update(double progress, bool hint, string? message)
    {
        Hint.Visibility = hint ? Visibility.Visible : Visibility.Collapsed;
        if (HoldButton.IsVisible || HoldButton.Visibility == Visibility.Visible) Cursor = hint ? Cursors.Arrow : Cursors.None;
        Message.Text = message ?? "";
        Message.Visibility = message is null ? Visibility.Collapsed : Visibility.Visible;
        Ring.Visibility = progress > 0 ? Visibility.Visible : Visibility.Collapsed;
        if (progress <= 0) return;
        double a = Math.Min(progress, 0.9999) * 2 * Math.PI;
        var figure = new PathFigure { StartPoint = new Point(39, 3) };
        figure.Segments.Add(new ArcSegment(new Point(39 + 36 * Math.Sin(a), 39 - 36 * Math.Cos(a)), new Size(36, 36), 0, progress > 0.5, SweepDirection.Clockwise, true));
        Ring.Data = new PathGeometry([figure]);
    }

    public void ShowReleasing() => Update(0, false, "Unlocked. Release the keys.");
}
