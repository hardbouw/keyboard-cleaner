using System.Runtime.InteropServices;

namespace KeyboardCleaner;

/// <summary>
/// System-wide hooks that discard input before any app sees it. Nothing is recorded: keys are only
/// passed to <see cref="OnKey"/> for unlock detection. If this process ends, Windows removes the
/// hooks and input works again. The hooks have their own thread, so a busy window can't delay them
/// (Windows drops hooks that answer too slowly).
/// </summary>
internal sealed class InputBlocker
{
    private delegate nint HookProc(int code, nint message, nint data);
    private delegate void WinEventProc(nint hook, uint ev, nint hwnd, int obj, int child, uint thread, uint time);

    [StructLayout(LayoutKind.Sequential)] private struct KeyData { public uint Vk, Scan, Flags, Time; public nint Extra; }
    [StructLayout(LayoutKind.Sequential)] private struct Msg { public nint Hwnd; public uint Message; public nint W, L; public uint Time; public int X, Y; public uint Private; }

    [DllImport("user32.dll", SetLastError = true)] private static extern nint SetWindowsHookExW(int id, HookProc proc, nint module, uint thread);
    [DllImport("user32.dll")] private static extern bool UnhookWindowsHookEx(nint hook);
    [DllImport("user32.dll")] private static extern nint CallNextHookEx(nint hook, int code, nint message, nint data);
    [DllImport("user32.dll")] private static extern nint SetWinEventHook(uint min, uint max, nint module, WinEventProc proc, uint pid, uint thread, uint flags);
    [DllImport("user32.dll")] private static extern bool UnhookWinEvent(nint hook);
    [DllImport("user32.dll")] private static extern int GetMessageW(out Msg msg, nint hwnd, uint min, uint max);
    [DllImport("user32.dll")] private static extern bool PostThreadMessageW(uint thread, uint msg, nint w, nint l);
    [DllImport("kernel32.dll")] private static extern uint GetCurrentThreadId();
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern nint GetModuleHandleW(string? name);

    private const int KeyboardHook = 13, MouseHook = 14;
    private const uint DesktopSwitch = 0x20, Quit = 0x12;

    // Kept in fields so the garbage collector can't free them while Windows calls them.
    private readonly HookProc _keyboard, _mouse;
    private readonly WinEventProc _desktop;
    private readonly HashSet<uint> _keys = [];
    private readonly HashSet<int> _buttons = [];
    private Thread? _thread;
    private uint _threadId;

    /// <summary>Called on the hook thread: key, is down.</summary>
    public Action<int, bool>? OnKey;
    /// <summary>Called on the hook thread after Ctrl+Alt+Del or the lock screen, when key-ups were missed.</summary>
    public Action? OnInterrupted;

    public InputBlocker() { _keyboard = Keyboard; _mouse = Mouse; _desktop = (_, _, _, _, _, _, _) => { _keys.Clear(); _buttons.Clear(); OnInterrupted?.Invoke(); }; }

    public bool Start(bool lockPointer)
    {
        Stop();
        _keys.Clear(); _buttons.Clear();
        using var ready = new ManualResetEventSlim();
        bool ok = false;
        _thread = new Thread(() =>
        {
            _threadId = GetCurrentThreadId();
            nint module = GetModuleHandleW(null);
            nint keyboard = SetWindowsHookExW(KeyboardHook, _keyboard, module, 0);
            nint mouse = lockPointer ? SetWindowsHookExW(MouseHook, _mouse, module, 0) : 0;
            nint desktop = SetWinEventHook(DesktopSwitch, DesktopSwitch, 0, _desktop, 0, 0, 0);
            ok = keyboard != 0 && (!lockPointer || mouse != 0);
            ready.Set();
            if (ok) while (GetMessageW(out _, 0, 0, 0) > 0) { }
            if (keyboard != 0) UnhookWindowsHookEx(keyboard);
            if (mouse != 0) UnhookWindowsHookEx(mouse);
            if (desktop != 0) UnhookWinEvent(desktop);
        }) { IsBackground = true, Priority = ThreadPriority.Highest, Name = "Input hooks" };
        _thread.Start();
        ready.Wait();
        if (!ok) Stop();
        return ok;
    }

    public void Stop()
    {
        if (_thread is null) return;
        PostThreadMessageW(_threadId, Quit, 0, 0);
        _thread.Join(1000);
        _thread = null;
    }

    private nint Keyboard(int code, nint message, nint data)
    {
        if (code < 0) return CallNextHookEx(0, code, message, data);
        var key = Marshal.PtrToStructure<KeyData>(data);
        bool down = (key.Flags & 0x80) == 0;
        if (down) _keys.Add(key.Vk);
        // A key that was already down when the lock started: apps saw it go down, so let them see it come up.
        else if (!_keys.Remove(key.Vk)) return CallNextHookEx(0, code, message, data);
        OnKey?.Invoke((int)key.Vk, down);
        return 1;
    }

    private nint Mouse(int code, nint message, nint data)
    {
        if (code < 0) return CallNextHookEx(0, code, message, data);
        int m = (int)message;                                   // left 201/202, right 204/205, middle 207/208, side 20B/20C (hex)
        if (m is 0x201 or 0x204 or 0x207 or 0x20B) _buttons.Add(m);
        else if (m is 0x202 or 0x205 or 0x208 or 0x20C && !_buttons.Remove(m - 1)) return CallNextHookEx(0, code, message, data);
        return 1;
    }
}
