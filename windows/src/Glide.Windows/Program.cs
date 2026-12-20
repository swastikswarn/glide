using System.Runtime.InteropServices;

namespace Glide.Windows;

static class Program
{
    [STAThread]
    static void Main()
    {
        try { Native.SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }
        Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
        Application.ThreadException += (_, args) => ShowCrash(args.Exception);
        AppDomain.CurrentDomain.UnhandledException += (_, args) =>
        {
            CursorSkin.Restore();
            if (args.ExceptionObject is Exception error) ShowCrash(error);
        };
        AppDomain.CurrentDomain.ProcessExit += (_, _) => CursorSkin.Restore();

        try
        {
            ApplicationConfiguration.Initialize();
            using var mutex = new Mutex(true, "Glide.Windows.SingleInstance", out var created);
            if (!created)
            {
                MessageBox.Show("Glide is already running. Look for the listening bar at the top of the screen, or the Glide icon in the tray.", "Glide");
                return;
            }
            Application.Run(new AppHost());
        }
        catch (Exception error)
        {
            ShowCrash(error);
        }
        finally
        {
            CursorSkin.Restore();
        }
    }

    static void ShowCrash(Exception error)
    {
        CursorSkin.Restore();
        try
        {
            var path = Path.Combine(Path.GetTempPath(), "Glide-startup.log");
            File.WriteAllText(path, error.ToString());
            MessageBox.Show("Glide could not start.\n\n" + error.Message + "\n\nDetails were saved to:\n" + path, "Glide");
        }
        catch
        {
            MessageBox.Show("Glide could not start.\n\n" + error.Message, "Glide");
        }
    }
}

sealed class AppHost : ApplicationContext
{
    readonly SessionController session = new();
    readonly HudForm hud = new();
    readonly CursorOverlay cursor = new();
    readonly NotifyIcon tray = new();
    readonly KeyboardHook hook = new();

    public AppHost()
    {
        CursorSkin.Apply();
        InputDriver.BeforePointer = point =>
        {
            if (!hud.IsHandleCreated) return;
            if (hud.InvokeRequired) hud.Invoke(() => hud.YieldIfHit(point));
            else hud.YieldIfHit(point);
        };

        tray.Text = "Glide";
        tray.Visible = true;
        tray.Icon = LoadIcon();
        tray.ContextMenuStrip = new ContextMenuStrip();
        tray.ContextMenuStrip.Items.Add("Show Glide", null, (_, _) => hud.Show());
        tray.ContextMenuStrip.Items.Add("Change API key", null, (_, _) => AskForKey());
        tray.ContextMenuStrip.Items.Add("Quit", null, (_, _) => ExitThread());
        tray.DoubleClick += (_, _) => hud.Show();

        hud.MicClicked += () => session.ToggleMic();
        hud.TypeClicked += OpenTyper;
        hud.StopClicked += () =>
        {
            if (session.OnCall) session.Stop();
            else _ = session.Start();
        };
        session.Status += (text, live) =>
        {
            if (!hud.IsHandleCreated) return;
            hud.BeginInvoke(() =>
            {
                hud.SetStatus(text, live, live && !session.MicMuted, session.OnCall);
                cursor.SetMood(session.Mood, session.Level);
            });
        };
        session.Pointer += () =>
        {
            if (!cursor.IsHandleCreated) return;
            cursor.BeginInvoke(() => cursor.SetMood(session.Mood, session.Level));
        };
        session.Failed += message =>
        {
            if (!hud.IsHandleCreated) return;
            hud.BeginInvoke(() => MessageBox.Show(message, "Glide"));
        };

        try
        {
            hook.EscapePressed += () => session.UserStopped();
            hook.TypePressed += OpenTyper;
            hook.Start();
        }
        catch
        {
            // The listening bar still opens if the keyboard hook is unavailable.
        }

        hud.Show();
        cursor.ShowPointer();
        hud.SetStatus(Preferences.ApiKey == null ? "Add a key" : "Connecting…", false, false, false);
        if (Preferences.ApiKey == null) AskForKey();
        else _ = session.Start();
    }

    void AskForKey(string? error = null)
    {
        var form = new SetupForm(error);
        form.Saved += key => { _ = session.Start(); };
        form.ShowDialog();
    }

    void OpenTyper()
    {
        var form = new TypeForm();
        form.Submitted += text => _ = session.Submit(text);
        form.Show();
    }

    static Icon LoadIcon()
    {
        try
        {
            var path = Path.Combine(AppContext.BaseDirectory, "Assets", "glide.ico");
            if (File.Exists(path)) return new Icon(path);
        }
        catch
        {
            // Fall back to the default icon if the bundled icon cannot be loaded.
        }
        return SystemIcons.Application;
    }

    protected override void ExitThreadCore()
    {
        hook.Dispose();
        tray.Visible = false;
        session.Dispose();
        cursor.Close();
        hud.Close();
        CursorSkin.Restore();
        base.ExitThreadCore();
    }
}

sealed class KeyboardHook : IDisposable
{
    public event Action? EscapePressed;
    public event Action? TypePressed;
    delegate IntPtr HookProc(int code, IntPtr wParam, IntPtr lParam);
    readonly HookProc proc;
    IntPtr hook;

    public KeyboardHook() => proc = Callback;

    public void Start()
    {
        hook = SetWindowsHookEx(13, proc, GetModuleHandle(null), 0);
    }

    IntPtr Callback(int code, IntPtr wParam, IntPtr lParam)
    {
        if (code >= 0 && wParam == 0x0100)
        {
            var vk = Marshal.ReadInt32(lParam);
            if (vk == (int)Keys.Escape) EscapePressed?.Invoke();
            if (vk == (int)Keys.Space && Control.ModifierKeys == (Keys.Control | Keys.Shift)) TypePressed?.Invoke();
        }
        return CallNextHookEx(hook, code, wParam, lParam);
    }

    public void Dispose()
    {
        if (hook != IntPtr.Zero) UnhookWindowsHookEx(hook);
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr SetWindowsHookEx(int idHook, HookProc lpfn, IntPtr hMod, uint threadId);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr hhk);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern IntPtr GetModuleHandle(string? name);
}
