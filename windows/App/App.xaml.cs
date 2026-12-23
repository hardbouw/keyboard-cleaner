using System.Windows;

namespace KeyboardCleaner;

public partial class App : Application
{
    private Mutex? _single;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        _single = new Mutex(true, @"Local\za.co.hbit.KeyboardCleaner", out bool first);
        if (!first) { Shutdown(); return; }
        var window = new StartWindow();
        MainWindow = window;
        window.Show();
#if SELFTEST
        if (e.Args.Length == 2 && e.Args[0] == "--self-test") SelfTest.Run(window, e.Args[1]);
#endif
    }
}
