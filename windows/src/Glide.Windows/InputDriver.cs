using System.Diagnostics;
using System.Runtime.InteropServices;

namespace Glide.Windows;

sealed class InputDriver
{
    readonly HashSet<Keys> held = [];
    public static Action<Point>? BeforePointer;

    public void Move(Point point) => Glide(point);

    public void Glide(Point point)
    {
        Prepare(point);
        var start = Cursor.Position;
        var distance = Math.Sqrt(Math.Pow(point.X - start.X, 2) + Math.Pow(point.Y - start.Y, 2));
        var duration = Math.Min(0.18, distance / 5000.0);
        if (duration < 0.02)
        {
            Jump(point);
            return;
        }
        var began = Stopwatch.StartNew();
        while (true)
        {
            var progress = Math.Min(1, began.Elapsed.TotalSeconds / duration);
            var eased = progress * progress * (3 - 2 * progress);
            Jump(new Point(
                start.X + (int)Math.Round((point.X - start.X) * eased),
                start.Y + (int)Math.Round((point.Y - start.Y) * eased)));
            if (progress >= 1) break;
            Thread.Sleep(8);
        }
        Jump(point);
    }

    public void Click(Point point, MouseButtons button = MouseButtons.Left, int count = 1)
    {
        Glide(point);
        Focus(point);
        Thread.Sleep(30);
        Jump(point);
        for (var i = 0; i < count; i++)
        {
            Mouse(button, true);
            Thread.Sleep(28);
            Mouse(button, false);
            if (i < count - 1) Thread.Sleep(70);
        }
    }

    public void MouseDown(Point? point, MouseButtons button = MouseButtons.Left)
    {
        if (point != null) Glide(point.Value);
        Mouse(button, true);
    }

    public void MouseUp(Point? point, MouseButtons button = MouseButtons.Left)
    {
        if (point != null) Jump(point.Value);
        Mouse(button, false);
    }

    public void Scroll(Point point, string direction, int amount)
    {
        Glide(point);
        Focus(point);
        Thread.Sleep(20);
        var notches = Math.Max(1, Math.Abs(amount) / 120);
        var step = direction is "down" or "left" ? -120 : 120;
        var flag = direction is "left" or "right" ? 0x01000u : 0x0800u;
        if (direction is "right") step = 120;
        if (direction is "left") step = -120;
        if (direction is "up") step = 120;
        if (direction is "down") step = -120;
        for (var i = 0; i < notches; i++)
        {
            SendMouse(0, 0, step, flag);
            Thread.Sleep(12);
        }
    }

    public void TypeText(string text)
    {
        foreach (var ch in text)
        {
            var inputs = new INPUT[2];
            inputs[0] = KeyInput(0, ch, KEYEVENTF_UNICODE);
            inputs[1] = KeyInput(0, ch, KEYEVENTF_UNICODE | KEYEVENTF_KEYUP);
            Send(inputs);
        }
    }

    public void Hotkey(string chord)
    {
        var parts = chord.ToLowerInvariant().Split('+', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        var modifiers = new List<Keys>();
        Keys? key = null;
        foreach (var part in parts)
        {
            var mapped = Map(part);
            if (mapped is Keys.ControlKey or Keys.ShiftKey or Keys.Menu or Keys.LWin) modifiers.Add(mapped.Value);
            else key = mapped;
        }
        foreach (var modifier in modifiers) Key(modifier, true);
        if (key != null)
        {
            Key(key.Value, true);
            Key(key.Value, false);
        }
        for (var i = modifiers.Count - 1; i >= 0; i--) Key(modifiers[i], false);
    }

    public void KeyDown(string name)
    {
        var key = Map(name) ?? throw new InvalidOperationException("Unknown key " + name);
        Key(key, true);
        held.Add(key);
    }

    public void KeyUp(string name)
    {
        var key = Map(name) ?? throw new InvalidOperationException("Unknown key " + name);
        Key(key, false);
        held.Remove(key);
    }

    public void ReleaseAll()
    {
        foreach (var key in held.ToList()) Key(key, false);
        held.Clear();
    }

    public string OpenApp(string name)
    {
        var query = name.Trim();
        var candidates = new[]
        {
            query,
            query + ".exe",
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), query, query + ".exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "System32", query + ".exe"),
        };
        foreach (var candidate in candidates)
        {
            try
            {
                Process.Start(new ProcessStartInfo(candidate) { UseShellExecute = true });
                return "Opened " + query;
            }
            catch { }
        }
        var start = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.StartMenu), "Programs");
        var common = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu), "Programs");
        foreach (var root in new[] { start, common })
        {
            if (!Directory.Exists(root)) continue;
            var match = Directory.EnumerateFiles(root, "*.lnk", SearchOption.AllDirectories)
                .FirstOrDefault(path => Path.GetFileNameWithoutExtension(path).Contains(query, StringComparison.OrdinalIgnoreCase));
            if (match != null)
            {
                Process.Start(new ProcessStartInfo(match) { UseShellExecute = true });
                return "Opened " + Path.GetFileNameWithoutExtension(match);
            }
        }
        throw new InvalidOperationException("Couldn't open " + query);
    }

    public string OpenUrl(string url)
    {
        if (!url.StartsWith("http://", StringComparison.OrdinalIgnoreCase) && !url.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            url = "https://" + url;
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri) || (uri.Scheme != "http" && uri.Scheme != "https"))
            throw new InvalidOperationException("Only web links can be opened.");
        Process.Start(new ProcessStartInfo(uri.ToString()) { UseShellExecute = true });
        return "Opened " + uri;
    }

    public void ShowDesktop() => Hotkey("win+d");

    static void Prepare(Point point) => BeforePointer?.Invoke(point);

    static void Jump(Point point)
    {
        var vx = GetSystemMetrics(76);
        var vy = GetSystemMetrics(77);
        var vw = Math.Max(1, GetSystemMetrics(78));
        var vh = Math.Max(1, GetSystemMetrics(79));
        var ax = (int)Math.Round((point.X - vx) * 65535.0 / Math.Max(1, vw - 1));
        var ay = (int)Math.Round((point.Y - vy) * 65535.0 / Math.Max(1, vh - 1));
        SendMouse(ax, ay, 0, MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK);
        SetCursorPos(point.X, point.Y);
    }

    static void Focus(Point point)
    {
        var hwnd = WindowFromPoint(new POINT { X = point.X, Y = point.Y });
        if (hwnd == IntPtr.Zero) return;
        var root = GetAncestor(hwnd, 2);
        if (root == IntPtr.Zero) root = hwnd;
        GetWindowThreadProcessId(root, out var pid);
        if (pid == (uint)Environment.ProcessId) return;
        var foreground = GetForegroundWindow();
        if (root == foreground) return;
        var foregroundThread = GetWindowThreadProcessId(foreground, out _);
        var currentThread = GetCurrentThreadId();
        AttachThreadInput(currentThread, foregroundThread, true);
        SetForegroundWindow(root);
        AttachThreadInput(currentThread, foregroundThread, false);
    }

    static Keys? Map(string name) => name.ToLowerInvariant() switch
    {
        "ctrl" or "control" or "cmd" or "command" => Keys.ControlKey,
        "win" or "meta" => Keys.LWin,
        "shift" => Keys.ShiftKey,
        "alt" or "option" => Keys.Menu,
        "enter" or "return" => Keys.Enter,
        "tab" => Keys.Tab,
        "escape" or "esc" => Keys.Escape,
        "backspace" => Keys.Back,
        "delete" => Keys.Delete,
        "space" or " " => Keys.Space,
        "left" => Keys.Left,
        "right" => Keys.Right,
        "up" => Keys.Up,
        "down" => Keys.Down,
        "home" => Keys.Home,
        "end" => Keys.End,
        "pageup" => Keys.PageUp,
        "pagedown" => Keys.PageDown,
        "f1" => Keys.F1, "f2" => Keys.F2, "f3" => Keys.F3, "f4" => Keys.F4,
        "f5" => Keys.F5, "f6" => Keys.F6, "f7" => Keys.F7, "f8" => Keys.F8,
        "f9" => Keys.F9, "f10" => Keys.F10, "f11" => Keys.F11, "f12" => Keys.F12,
        _ when name.Length == 1 => (Keys)char.ToUpperInvariant(name[0]),
        _ => null,
    };

    static void Mouse(MouseButtons button, bool down)
    {
        uint flag = button switch
        {
            MouseButtons.Right => down ? 0x0008u : 0x0010u,
            MouseButtons.Middle => down ? 0x0020u : 0x0040u,
            _ => down ? 0x0002u : 0x0004u,
        };
        SendMouse(0, 0, 0, flag);
    }

    static void Key(Keys key, bool down)
    {
        var flags = down ? 0u : KEYEVENTF_KEYUP;
        if (Extended(key)) flags |= KEYEVENTF_EXTENDEDKEY;
        Send([KeyInput((ushort)key, '\0', flags)]);
    }

    static bool Extended(Keys key) => key is Keys.Left or Keys.Right or Keys.Up or Keys.Down
        or Keys.Home or Keys.End or Keys.PageUp or Keys.PageDown or Keys.Insert or Keys.Delete
        or Keys.LWin or Keys.RWin or Keys.RControlKey or Keys.RMenu;

    static void SendMouse(int dx, int dy, int data, uint flags)
    {
        Send(
        [
            new INPUT
            {
                type = 0,
                U = new InputUnion { mi = new MOUSEINPUT { dx = dx, dy = dy, mouseData = data, dwFlags = flags } },
            },
        ]);
    }

    static void Send(INPUT[] inputs)
    {
        var size = Marshal.SizeOf<INPUT>();
        if (SendInput((uint)inputs.Length, inputs, size) == 0)
        {
            foreach (var input in inputs)
            {
                if (input.type == 0) mouse_event(input.U.mi.dwFlags, (uint)input.U.mi.dx, (uint)input.U.mi.dy, unchecked((uint)input.U.mi.mouseData), UIntPtr.Zero);
            }
        }
    }

    static INPUT KeyInput(ushort vk, char scan, uint flags) => new()
    {
        type = 1,
        U = new InputUnion { ki = new KEYBDINPUT { wVk = vk, wScan = scan, dwFlags = flags } },
    };

    const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
    const uint KEYEVENTF_KEYUP = 0x0002;
    const uint KEYEVENTF_UNICODE = 0x0004;
    const uint MOUSEEVENTF_MOVE = 0x0001;
    const uint MOUSEEVENTF_ABSOLUTE = 0x8000;
    const uint MOUSEEVENTF_VIRTUALDESK = 0x4000;

    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
    [DllImport("user32.dll")] static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int index);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT point);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr hwnd, uint flags);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();

    [StructLayout(LayoutKind.Sequential)]
    struct POINT
    {
        public int X, Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct INPUT
    {
        public uint type;
        public InputUnion U;
    }

    [StructLayout(LayoutKind.Explicit)]
    struct InputUnion
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct MOUSEINPUT
    {
        public int dx, dy, mouseData;
        public uint dwFlags, time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct KEYBDINPUT
    {
        public ushort wVk, wScan;
        public uint dwFlags, time;
        public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct HARDWAREINPUT
    {
        public uint uMsg;
        public ushort wParamL;
        public ushort wParamH;
    }
}
