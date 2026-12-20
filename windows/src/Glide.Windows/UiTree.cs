using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

namespace Glide.Windows;

static class UiTree
{
    public static Dictionary<string, object?> Read(Rectangle bounds)
    {
        var elements = new List<string>();
        var app = "";
        var window = "";
        try
        {
            var handle = GetForegroundWindow();
            GetWindowThreadProcessId(handle, out var pid);
            try { app = Process.GetProcessById((int)pid).ProcessName; } catch { }
            window = TextOf(handle);
            Add(handle, bounds, elements);
            EnumChildWindows(handle, (child, _) =>
            {
                Add(child, bounds, elements);
                return elements.Count < 80;
            }, IntPtr.Zero);
        }
        catch { }
        return new Dictionary<string, object?>
        {
            ["app"] = app,
            ["window"] = window,
            ["focused"] = window,
            ["elements"] = elements,
        };
    }

    static void Add(IntPtr handle, Rectangle bounds, List<string> found)
    {
        if (found.Count >= 80 || !IsWindowVisible(handle)) return;
        if (!GetWindowRect(handle, out var rect)) return;
        var width = rect.Right - rect.Left;
        var height = rect.Bottom - rect.Top;
        if (width < 4 || height < 4) return;
        var name = TextOf(handle);
        if (string.IsNullOrWhiteSpace(name)) return;
        var center = new Point(rect.Left + width / 2, rect.Top + height / 2);
        if (!bounds.Contains(center)) return;
        var (x, y) = ScreenGrabber.Normalize(center, bounds);
        found.Add($"Control \"{(name.Length <= 60 ? name : name[..60])}\" @{x},{y}");
    }

    static string TextOf(IntPtr handle)
    {
        var length = GetWindowTextLength(handle);
        if (length <= 0) return "";
        var buffer = new StringBuilder(length + 1);
        GetWindowText(handle, buffer, buffer.Capacity);
        return buffer.ToString();
    }

    delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int maxCount);
    [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr hWnd, EnumProc callback, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hWnd);

    struct RECT
    {
        public int Left, Top, Right, Bottom;
    }
}
