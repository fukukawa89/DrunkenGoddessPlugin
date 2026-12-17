using System.IO;
using System.Threading;
using System.Windows;

namespace DrunkenGoddessPanel;

public partial class App : Application
{
    private static Mutex? _singleInstanceMutex;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _singleInstanceMutex = new Mutex(true, "Global\\DrunkenGoddessPanel_SingleInstance_v1", out bool createdNew);
        if (!createdNew)
        {
            Shutdown();
            return;
        }

        string ipcDir = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "ipc"));
        string? watchProcess = null;

        for (int i = 0; i < e.Args.Length; i++)
        {
            if (e.Args[i] == "--ipc" && i + 1 < e.Args.Length)
            {
                ipcDir = e.Args[++i];
            }
            else if (e.Args[i] == "--watch" && i + 1 < e.Args.Length)
            {
                watchProcess = e.Args[++i];
            }
        }

        Directory.CreateDirectory(ipcDir);
        var win = new MainWindow(ipcDir, watchProcess);
        MainWindow = win;
        win.Show();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        try
        {
            _singleInstanceMutex?.ReleaseMutex();
            _singleInstanceMutex?.Dispose();
        }
        catch { }
        base.OnExit(e);
    }
}
