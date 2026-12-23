#if SELFTEST
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media.Imaging;
using HBit.AboutKit;

namespace KeyboardCleaner;

/// <summary>
/// Built only with -p:SelfTest=true. `--self-test result.txt` locks for a few seconds at a time, sends
/// key presses and mouse moves, checks that none get through, checks each way to unlock, and saves pictures.
/// Start it from Explorer or a console: Task Scheduler can leave a program's first window hidden.
/// </summary>
internal static class SelfTest
{
    [StructLayout(LayoutKind.Sequential)] private struct KeyIn { public ushort Vk, Scan; public uint Flags, Time; public nint Extra; }
    [StructLayout(LayoutKind.Sequential)] private struct MouseIn { public int X, Y; public uint Data, Flags, Time; public nint Extra; }
    [StructLayout(LayoutKind.Explicit)] private struct Union { [FieldOffset(0)] public KeyIn Key; [FieldOffset(0)] public MouseIn Mouse; }
    [StructLayout(LayoutKind.Sequential)] private struct Input { public uint Type; public Union U; }
    [StructLayout(LayoutKind.Sequential)] private struct Pt { public int X, Y; }
    [DllImport("user32.dll", SetLastError = true)] private static extern uint SendInput(uint n, Input[] inputs, int size);
    [DllImport("user32.dll")] private static extern short GetAsyncKeyState(int vk);
    [DllImport("user32.dll")] private static extern bool GetCursorPos(out Pt p);
    [DllImport("user32.dll")] private static extern bool GetWindowRect(nint hwnd, out LockController.Rect r);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(nint hwnd);
    [DllImport("user32.dll")] private static extern bool IsIconic(nint hwnd);
    [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(nint hwnd, int attribute, out int value, int size);
    [DllImport("user32.dll")] private static extern nint GetDC(nint hwnd);
    [DllImport("gdi32.dll")] private static extern nint CreateCompatibleDC(nint dc);
    [DllImport("gdi32.dll")] private static extern nint CreateCompatibleBitmap(nint dc, int w, int h);
    [DllImport("gdi32.dll")] private static extern nint SelectObject(nint dc, nint obj);
    [DllImport("gdi32.dll")] private static extern bool BitBlt(nint d, int x, int y, int w, int h, nint s, int sx, int sy, uint op);

    private static void Key(int vk, bool down) => SendInput(1, [new Input { Type = 1, U = new Union { Key = new KeyIn { Vk = (ushort)vk, Flags = (down ? 0u : 2u) | (vk == 0xA3 ? 1u : 0u) } } }], Marshal.SizeOf<Input>());
    private static void Move(int dx) => SendInput(1, [new Input { Type = 0, U = new Union { Mouse = new MouseIn { X = dx, Flags = 1 } } }], Marshal.SizeOf<Input>());
    private static bool Down(int vk) => (GetAsyncKeyState(vk) & 0x8000) != 0;

    private static void Shot(Window w, string file)
    {
        GetWindowRect(new WindowInteropHelper(w).Handle, out var r);
        nint screen = GetDC(0), mem = CreateCompatibleDC(screen), bmp = CreateCompatibleBitmap(screen, r.Right - r.Left, r.Bottom - r.Top);
        SelectObject(mem, bmp);
        BitBlt(mem, 0, 0, r.Right - r.Left, r.Bottom - r.Top, screen, r.Left, r.Top, 0x00CC0020);
        var enc = new PngBitmapEncoder();
        enc.Frames.Add(BitmapFrame.Create(Imaging.CreateBitmapSourceFromHBitmap(bmp, 0, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions())));
        using var f = File.Create(file);
        enc.Save(f);
    }

    public static async void Run(StartWindow w, string result)
    {
        var log = new List<string>();
        void Check(string name, bool ok) { log.Add($"{(ok ? "PASS" : "FAIL")} {name}"); File.WriteAllLines(result, log); }
        string dir = Path.GetDirectoryName(Path.GetFullPath(result))!;
        var c = w.Controller;
        string? notice = "none";
        c.Unlocked += n => notice = n;
        async Task<double> UntilUnlocked(double max) { var t = System.Diagnostics.Stopwatch.StartNew(); while (c.IsLocked && t.Elapsed.TotalSeconds < max) await Task.Delay(20); return t.Elapsed.TotalSeconds; }
        try
        {
            var drawn = new TaskCompletionSource(); w.ContentRendered += (_, _) => drawn.TrySetResult();
            var start = System.Diagnostics.Process.GetCurrentProcess().StartTime;
            await Task.WhenAny(drawn.Task, Task.Delay(40000));
            log.Add($"first draw {(DateTime.Now - start).TotalSeconds:0.0} s after starting");
            Check("the start window is drawn", drawn.Task.IsCompleted);
            w.Topmost = true; w.Activate(); await Task.Delay(1500); nint h = new WindowInteropHelper(w).Handle;
            DwmGetWindowAttribute(h, 14, out int cloaked, 4); GetWindowRect(h, out var wr);
            log.Add($"start window: {wr.Left},{wr.Top},{wr.Right},{wr.Bottom} state={w.WindowState} minimised={IsIconic(h)} cloaked={cloaked} loaded={w.IsLoaded}");
            Check("the start window is on screen", IsWindowVisible(h) && !IsIconic(h) && cloaked == 0);
            Shot(w, Path.Combine(dir, "start.png")); w.Topmost = false;
            Key(0x87, true); await Task.Delay(100);
            Check("control: an F24 press is seen while unlocked", Down(0x87));
            Check("lock starts", c.Lock(true, 30) is null && c.IsLocked);
            Key(0x87, false); await Task.Delay(150);
            Check("a key held since before the lock is released, not stuck", !Down(0x87));
            await Task.Delay(700); Shot(Application.Current.Windows.OfType<ShieldWindow>().First(), Path.Combine(dir, "shield.png"));
            foreach (int k in new[] { 0x41, 0x0D, 0x5B, 0x12, 0x09, 0x73, 0xAF, 0xAD }) { Key(k, true); await Task.Delay(40); Check($"key {k:X2} blocked", !Down(k)); Key(k, false); }
            GetCursorPos(out var a); Move(60); await Task.Delay(100); GetCursorPos(out var b);
            Check("mouse move blocked", a.X == b.X && a.Y == b.Y);
            Key(0xA2, true); Key(0x51, true); await Task.Delay(1000);
            Check("still locked after holding Ctrl+Q for 1 s", c.IsLocked);
            Shot(Application.Current.Windows.OfType<ShieldWindow>().First(), Path.Combine(dir, "progress.png"));
            await Task.Delay(1300);
            Check("stays blocked until the keys are let go", c.IsLocked);
            Key(0x51, false); Key(0xA2, false); await UntilUnlocked(1);
            Check("Ctrl+Q for 2 s unlocks", !c.IsLocked && notice is null);
            Key(0x87, true); await Task.Delay(100); Check("keys work again", Down(0x87)); Key(0x87, false);
            GetCursorPos(out a); Move(40); await Task.Delay(100); GetCursorPos(out b); Check("mouse works again", a.X != b.X);

            c.Lock(false, 30); await Task.Delay(300);
            GetCursorPos(out a); Move(-40); await Task.Delay(100); GetCursorPos(out b);
            Check("mouse stays free when it isn't locked", a.X != b.X);
            Key(0xA2, true); Key(0xA3, true); await Task.Delay(2200); Key(0xA2, false); Key(0xA3, false); await UntilUnlocked(1);
            Check("both Ctrl keys for 2 s unlock", !c.IsLocked);

            c.Lock(true, 3); double t = await UntilUnlocked(6);
            Check($"the timer unlocks (3 s, took {t:0.0} s)", !c.IsLocked && t is > 2.7 and < 3.6);

            var about = new AboutWindow(StartWindow.Version) { Topmost = true }; about.Show(); await Task.Delay(1200); Shot(about, Path.Combine(dir, "about.png")); about.Close();
            log.Add("DONE");
        }
        catch (Exception e) { log.Add("FAIL " + e); }
        c.Unlock();
        File.WriteAllLines(result, log);
        Application.Current.Shutdown();
    }
}
#endif
