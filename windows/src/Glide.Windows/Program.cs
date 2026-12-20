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
            if (args.ExceptionObject is Exception error) ShowCrash(error);
        };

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
    }

    static void ShowCrash(Exception error)
    {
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
    StatusForm? menu;

    public AppHost()
    {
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
        tray.MouseUp += (_, e) =>
        {
            if (e.Button == MouseButtons.Left) ToggleMenu();
        };

        hud.MicClicked += () => session.ToggleMic();
        hud.TypeClicked += OpenTyper;
        hud.StopClicked += () =>
        {
            if (session.OnCall) session.HangUp();
            else Begin();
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
        session.Caption += text =>
        {
            if (cursor.IsHandleCreated) cursor.BeginInvoke(() => cursor.ShowCaption(text));
            if (hud.IsHandleCreated) hud.BeginInvoke(() => hud.SetStatus(text, session.Phase == SessionPhase.Live, !session.MicMuted, session.OnCall));
        };
        session.CaptionCleared += () =>
        {
            if (!cursor.IsHandleCreated) return;
            cursor.BeginInvoke(() => cursor.HideCaption());
        };
        session.Failed += message =>
        {
            if (!hud.IsHandleCreated) return;
            hud.BeginInvoke(() =>
            {
                if (message.Contains("key", StringComparison.OrdinalIgnoreCase)) AskForKey(message);
                else MessageBox.Show(message, "Glide");
            });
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
        Begin();
    }

    void Begin()
    {
        if (Preferences.ApiKey == null)
        {
            hud.SetStatus("Add a key", false, false, false);
            AskForKey();
            return;
        }
        if (!PermissionsForm.MicrophoneAllowed())
        {
            hud.SetStatus("Allow the mic", false, false, false);
            AskForMic();
            return;
        }
        hud.SetStatus("Connecting…", false, false, false);
        _ = session.Start();
    }

    void AskForKey(string? error = null)
    {
        var form = new SetupForm(error);
        form.Saved += _ => Begin();
        form.ShowDialog();
    }

    void AskForMic()
    {
        var form = new PermissionsForm();
        form.Granted += () =>
        {
            form.Close();
            Begin();
        };
        form.ShowDialog();
    }

    void OpenTyper()
    {
        var form = new TypeForm(session);
        form.Submitted += text => _ = session.Submit(text);
        form.ConnectClicked += Begin;
        form.MicClicked += () => session.ToggleMic();
        form.Show();
    }

    void ToggleMenu()
    {
        if (menu is { IsDisposed: false, Visible: true })
        {
            menu.Close();
            menu = null;
            return;
        }
        menu = new StatusForm(session, () => AskForKey(), Begin, OpenTyper, ExitThread);
        menu.Show();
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
        menu?.Close();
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
    bool control;
    bool shift;

    public KeyboardHook() => proc = Callback;

    public void Start()
    {
        hook = SetWindowsHookEx(13, proc, GetModuleHandle(null), 0);
    }

    IntPtr Callback(int code, IntPtr wParam, IntPtr lParam)
    {
        if (code >= 0)
        {
            var vk = Marshal.ReadInt32(lParam);
            var down = wParam == 0x0100 || wParam == 0x0104;
            var up = wParam == 0x0101 || wParam == 0x0105;
            if (vk is 0x11 or 0xA2 or 0xA3)
            {
                if (down) control = true;
                if (up) control = false;
            }
            if (vk is 0x10 or 0xA0 or 0xA1)
            {
                if (down) shift = true;
                if (up) shift = false;
            }
            if (down && vk == (int)Keys.Escape) EscapePressed?.Invoke();
            if (down && vk == (int)Keys.Space && control && shift) TypePressed?.Invoke();
        }
        return CallNextHookEx(hook, code, wParam, lParam);
    }

    public void Dispose()
    {
        if (hook != IntPtr.Zero) UnhookWindowsHookEx(hook);
    }

    [DllImport("user32.dll")] static extern IntPtr SetWindowsHookEx(int idHook, HookProc lpfn, IntPtr hMod, uint threadId);
    [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr hhk);
    [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
    [DllImport("kernel32.dll")] static extern IntPtr GetModuleHandle(string? name);
}
