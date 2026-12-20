using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace Glide.Windows;

enum PointerMood { Offline, Listening, Hearing, Working }

static class Look
{
    public static readonly Color Cyan = Color.FromArgb(77, 214, 255);
    public static readonly Color Blue = Color.FromArgb(61, 143, 255);
    public static readonly Color Violet = Color.FromArgb(125, 92, 255);
    public static readonly Color Ink = Color.FromArgb(18, 18, 26);
    public static readonly Color Panel = Color.FromArgb(28, 28, 36);
    public static readonly Color Muted = Color.FromArgb(176, 180, 196);
    public static readonly Color Window = Color.FromArgb(32, 32, 38);
    public static readonly Color Field = Color.FromArgb(44, 44, 52);

    public static Color[] MoodColors(PointerMood mood) => mood switch
    {
        PointerMood.Hearing => [Color.FromArgb(89, 242, 191), Cyan],
        PointerMood.Working => [Violet, Color.FromArgb(242, 102, 217)],
        PointerMood.Offline => [Color.FromArgb(168, 168, 176), Color.FromArgb(112, 112, 122)],
        _ => [Cyan, Blue],
    };

    public static GraphicsPath Capsule(RectangleF bounds)
    {
        var path = new GraphicsPath();
        var diameter = Math.Min(bounds.Width, bounds.Height);
        path.AddArc(bounds.X, bounds.Y, diameter, diameter, 90, 180);
        path.AddArc(bounds.Right - diameter, bounds.Y, diameter, diameter, 270, 180);
        path.CloseFigure();
        return path;
    }

    public static GraphicsPath RoundRect(RectangleF bounds, float radius)
    {
        var path = new GraphicsPath();
        var d = radius * 2;
        path.AddArc(bounds.X, bounds.Y, d, d, 180, 90);
        path.AddArc(bounds.Right - d, bounds.Y, d, d, 270, 90);
        path.AddArc(bounds.Right - d, bounds.Bottom - d, d, d, 0, 90);
        path.AddArc(bounds.X, bounds.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }

    public static GraphicsPath GlideMark(RectangleF rect)
    {
        PointF At(float x, float y) => new(rect.X + x * rect.Width, rect.Y + y * rect.Height);
        var corners = new[] { At(0f, 0f), At(1f, 0.37f), At(0.53f, 0.53f), At(0.37f, 1f) };
        var radii = new[] { 0.10f, 0.09f, 0.07f, 0.09f }.Select(value => value * Math.Min(rect.Width, rect.Height)).ToArray();
        var path = new GraphicsPath();
        var starts = new PointF[4];
        var ends = new PointF[4];
        for (var i = 0; i < 4; i++)
        {
            var prev = corners[(i + 3) % 4];
            var curr = corners[i];
            var next = corners[(i + 1) % 4];
            var inLen = Distance(prev, curr);
            var outLen = Distance(curr, next);
            var cut = Math.Min(radii[i], Math.Min(inLen, outLen) * 0.45f);
            starts[i] = Lerp(curr, prev, cut / Math.Max(0.001f, inLen));
            ends[i] = Lerp(curr, next, cut / Math.Max(0.001f, outLen));
        }
        path.StartFigure();
        path.AddLine(ends[3], starts[0]);
        for (var i = 0; i < 4; i++)
        {
            path.AddBezier(starts[i], corners[i], corners[i], ends[i]);
            path.AddLine(ends[i], starts[(i + 1) % 4]);
        }
        path.CloseFigure();
        return path;
    }

    public static void DrawMark(Graphics g, RectangleF rect, PointerMood mood, float stroke = 1.6f)
    {
        var colors = MoodColors(mood);
        using var path = GlideMark(rect);
        using var fill = new LinearGradientBrush(rect, colors[0], colors[1], 45f);
        using var outline = new Pen(Color.White, stroke) { LineJoin = LineJoin.Round };
        g.FillPath(fill, path);
        g.DrawPath(outline, path);
    }

    public static Bitmap RenderMark(int size, PointerMood mood)
    {
        var bitmap = new Bitmap(size, size, PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Color.Transparent);
        DrawMark(g, new RectangleF(1.5f, 1.5f, size - 4f, size - 4f), mood, Math.Max(1.4f, size / 16f));
        return bitmap;
    }

    public static void DrawMic(Graphics g, RectangleF rect, Color color, bool muted) =>
        DrawSymbol(g, rect, color, muted ? "\uF781" : "\uE720");

    public static void DrawKeyboard(Graphics g, RectangleF rect, Color color) =>
        DrawSymbol(g, rect, color, "\uE765");

    static void DrawSymbol(Graphics g, RectangleF rect, Color color, string glyph)
    {
        var family = SymbolFamily();
        using var font = new Font(family, Math.Max(11f, rect.Height * 0.92f), FontStyle.Regular, GraphicsUnit.Pixel);
        using var brush = new SolidBrush(color);
        using var format = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        var previous = g.TextRenderingHint;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        g.DrawString(glyph, font, brush, rect, format);
        g.TextRenderingHint = previous;
    }

    static string SymbolFamily()
    {
        foreach (var name in new[] { "Segoe Fluent Icons", "Segoe MDL2 Assets" })
        {
            try
            {
                using var family = new FontFamily(name);
                return family.Name;
            }
            catch
            {
                // Try the next installed icon font.
            }
        }
        return FontFamily.GenericSansSerif.Name;
    }

    public static void DrawLock(Graphics g, RectangleF rect, Color color)
    {
        using var pen = new Pen(color, 1.4f);
        using var fill = new SolidBrush(color);
        g.DrawArc(pen, rect.X + 2, rect.Y, rect.Width - 4, rect.Height * 0.7f, 200, 140);
        g.FillRectangle(fill, rect.X + 1, rect.Y + rect.Height * 0.42f, rect.Width - 2, rect.Height * 0.52f);
    }

    static float Distance(PointF a, PointF b)
    {
        var dx = a.X - b.X;
        var dy = a.Y - b.Y;
        return MathF.Sqrt(dx * dx + dy * dy);
    }

    static PointF Lerp(PointF from, PointF to, float t) =>
        new(from.X + (to.X - from.X) * t, from.Y + (to.Y - from.Y) * t);
}

static class Native
{
    public const int GwlExStyle = -20;
    public const int WsExLayered = 0x00080000;
    public const int WsExTransparent = 0x00000020;
    public const int WsExToolWindow = 0x00000080;
    public const int WsExTopmost = 0x00000008;
    public const int WsExNoActivate = 0x08000000;
    public const int UlwAlpha = 0x02;
    public const byte AcSrcOver = 0x00;
    public const byte AcSrcAlpha = 0x01;

    [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr hwnd, IntPtr hdc);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr hdc);
    [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr hdc);
    [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr hdc, IntPtr hgdi);
    [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr hObject);
    [DllImport("user32.dll")] public static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, ref POINT pptDst, ref SIZE psize, IntPtr hdcSrc, ref POINT pptSrc, int crKey, ref BLENDFUNCTION pblend, int dwFlags);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT
    {
        public int X, Y;
        public POINT(int x, int y) { X = x; Y = y; }
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct SIZE
    {
        public int Width, Height;
        public SIZE(int width, int height) { Width = width; Height = height; }
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct BLENDFUNCTION
    {
        public byte BlendOp, BlendFlags, SourceConstantAlpha, AlphaFormat;
    }

    public static void Present(Form form, Bitmap bitmap)
    {
        var screenDc = GetDC(IntPtr.Zero);
        var memDc = CreateCompatibleDC(screenDc);
        var hBitmap = IntPtr.Zero;
        var old = IntPtr.Zero;
        try
        {
            hBitmap = bitmap.GetHbitmap(Color.FromArgb(0));
            old = SelectObject(memDc, hBitmap);
            var size = new SIZE(bitmap.Width, bitmap.Height);
            var source = new POINT(0, 0);
            var dest = new POINT(form.Left, form.Top);
            var blend = new BLENDFUNCTION
            {
                BlendOp = AcSrcOver,
                SourceConstantAlpha = 255,
                AlphaFormat = AcSrcAlpha,
            };
            UpdateLayeredWindow(form.Handle, screenDc, ref dest, ref size, memDc, ref source, 0, ref blend, UlwAlpha);
        }
        finally
        {
            if (old != IntPtr.Zero) SelectObject(memDc, old);
            if (hBitmap != IntPtr.Zero) DeleteObject(hBitmap);
            DeleteDC(memDc);
            ReleaseDC(IntPtr.Zero, screenDc);
        }
    }
}

class LayeredForm : Form
{
    protected virtual bool ClickThrough => false;
    protected bool NoActivate { get; init; } = true;

    public LayeredForm()
    {
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        TopMost = true;
        DoubleBuffered = true;
    }

    protected override bool ShowWithoutActivation => NoActivate;

    protected override CreateParams CreateParams
    {
        get
        {
            var cp = base.CreateParams;
            cp.ExStyle |= Native.WsExLayered | Native.WsExToolWindow | Native.WsExTopmost;
            if (ClickThrough) cp.ExStyle |= Native.WsExTransparent;
            if (NoActivate) cp.ExStyle |= Native.WsExNoActivate;
            return cp;
        }
    }
}
