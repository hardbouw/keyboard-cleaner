using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Threading;
using Microsoft.Win32;
using UnlockCore;

namespace KeyboardCleaner;

/// <summary>Locks and unlocks. The same behaviour as the Mac app's LockController.swift.</summary>
internal sealed class LockController
{
    [StructLayout(LayoutKind.Sequential)] internal struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] private struct Pt { public int X, Y; }
    private delegate bool MonitorProc(nint monitor, nint dc, ref Rect rect, nint data);
    [DllImport("user32.dll")] private static extern bool EnumDisplayMonitors(nint dc, nint clip, MonitorProc proc, nint data);
    [DllImport("user32.dll")] private static extern bool GetCursorPos(out Pt p);
    [DllImport("user32.dll")] private static extern nint GetForegroundWindow();
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(nint hwnd, out uint pid);
    [DllImport("kernel32.dll")] private static extern uint SetThreadExecutionState(uint flags);

    private readonly InputBlocker _blocker = new();
    private readonly UnlockDetector _detector = new();   // guarded by lock (_detector): the hooks have their own thread
    private readonly DispatcherTimer _timer = new(DispatcherPriority.Send) { Interval = TimeSpan.FromMilliseconds(33) };
    private List<ShieldWindow> _windows = [];
    private double _deadline, _hintUntil, _nextFrontCheck;
    private double? _releaseDeadline;
    private Pt _lastMouse;

    private static double Now => Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency;
    public bool IsLocked { get; private set; }
    public bool LocksPointer { get; private set; }
    /// <summary>Raised on the window's thread with a message to show, or null.</summary>
    public event Action<string?>? Unlocked;

    public LockController()
    {
        _blocker.OnKey = (key, down) => { lock (_detector) { if (down) _detector.KeyDown(key, Now); else _detector.KeyUp(key, Now); } };
        _blocker.OnInterrupted = () => { lock (_detector) _detector.Reset(); };
        _timer.Tick += (_, _) => Tick();
        var ui = Dispatcher.CurrentDispatcher;
        // Never leave input blocked at the Windows lock screen or after sleep.
        SystemEvents.SessionSwitch += (_, e) =>
        {
            if (e.Reason is not SessionSwitchReason.SessionUnlock) ui.BeginInvoke(() => Unlock("Unlocked because Windows locked or switched user."));
        };
        SystemEvents.PowerModeChanged += (_, e) =>
        {
            if (e.Mode != PowerModes.StatusChange) ui.BeginInvoke(() => Unlock("Unlocked because the PC slept."));
        };
        SystemEvents.DisplaySettingsChanged += (_, _) => ui.BeginInvoke(() => { if (IsLocked) ShowWindows(); });
    }

    public string? Lock(bool pointer, double seconds)
    {
        if (IsLocked) return null;
        lock (_detector) _detector.Reset();
        if (!_blocker.Start(pointer)) return "Windows refused the input lock. Close Keyboard Cleaner, open it and try again.";
        IsLocked = true;
        LocksPointer = pointer;
        _deadline = Now + seconds;
        _hintUntil = Now + 5;
        _nextFrontCheck = 0;
        _releaseDeadline = null;
        GetCursorPos(out _lastMouse);
        SetThreadExecutionState(0x80000003);                    // keep the PC and screen awake
        ShowWindows();
        _timer.Start();
        return null;
    }

    public void Unlock(string? notice = null)
    {
        if (!IsLocked) return;
        IsLocked = false;
        _blocker.Stop();
        _timer.Stop();
        SetThreadExecutionState(0x80000000);
        foreach (var w in _windows) w.CloseShield();
        _windows = [];
        Unlocked?.Invoke(notice);
    }

    private void Tick()
    {
        double now = Now, progress;
        bool idle, ctrl;
        lock (_detector) { progress = _detector.Progress(now); idle = _detector.IsIdle; ctrl = _detector.IsCtrlDown; }
        if (_releaseDeadline is { } release)
        {
            // Keep blocking until the keys are let go, or their repeats would reach an app.
            if (idle || now >= release) Unlock();
            return;
        }
        if (progress >= 1)
        {
            _releaseDeadline = now + 5;
            foreach (var w in _windows) w.ShowReleasing();
            return;
        }
        double remaining = _deadline - now;
        if (remaining <= 0) { Unlock("Unlocked by the timer."); return; }
        if (!LocksPointer && GetCursorPos(out var p) && (p.X != _lastMouse.X || p.Y != _lastMouse.Y)) { _lastMouse = p; _hintUntil = now + 3; }
        if (ctrl) _hintUntil = Math.Max(_hintUntil, now + 1);
        string? message = remaining <= 10 ? $"Unlocking in {Math.Ceiling(remaining)}" : null;
        foreach (var w in _windows) w.Update(progress, now < _hintUntil, message);
        if (now >= _nextFrontCheck)
        {
            _nextFrontCheck = now + 0.5;
            GetWindowThreadProcessId(GetForegroundWindow(), out uint pid);
            if (pid != Environment.ProcessId) { foreach (var w in _windows) w.ToFront(); _windows.FirstOrDefault()?.Activate(); }
        }
    }

    private void ShowWindows()
    {
        var old = _windows;
        var screens = new List<Rect>();
        EnumDisplayMonitors(0, 0, (nint _, nint _, ref Rect r, nint _) => { screens.Add(r); return true; }, 0);
        _windows = screens.Select(r => new ShieldWindow(r, !LocksPointer, down => { lock (_detector) _detector.SetButton(down, Now); })).ToList();
        foreach (var w in _windows) w.Show();
        _windows.FirstOrDefault()?.Activate();
        foreach (var w in old) w.CloseShield();
    }
}
