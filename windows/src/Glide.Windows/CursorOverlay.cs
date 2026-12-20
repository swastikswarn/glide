using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace Glide.Windows;

sealed class CursorOverlay : LayeredForm
{
    readonly System.Windows.Forms.Timer timer = new() { Interval = 16 };
    PointerMood mood = PointerMood.Offline;
    float level;
    float spin;
    float pulse;
    PointF follow;

    protected override bool ClickThrough => true;

    public CursorOverlay()
    {
        Width = 84;
        Height = 56;
        timer.Tick += (_, _) => Step();
    }

    public void SetMood(PointerMood next, float nextLevel = 0)
    {
        mood = next;
        level = Math.Clamp(nextLevel, 0, 1);
    }

    public void Pulse() => pulse = 1;

    public void ShowPointer()
    {
        if (!Visible) Show();
        timer.Start();
        Step();
    }

    void Step()
    {
        var mouse = Cursor.Position;
        var target = new PointF(mouse.X, mouse.Y);
        follow = target;
        Left = (int)Math.Round(follow.X) - 2;
        Top = (int)Math.Round(follow.Y) - 2;
        spin = (spin + 8) % 360;
        if (pulse > 0) pulse = Math.Max(0, pulse - 0.08f);
        Render();
    }

    void Render()
    {
        if (!IsHandleCreated) return;
        using var bitmap = new Bitmap(Width, Height, PixelFormat.Format32bppPArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Color.Transparent);

        var colors = Look.MoodColors(mood);
        if (pulse > 0)
        {
            using var ring = new Pen(Color.FromArgb((int)(180 * pulse), colors[0]), 2.2f);
            var radius = 10 + (1 - pulse) * 16;
            g.DrawEllipse(ring, 8 - radius / 2, 8 - radius / 2, radius, radius);
        }

        using (var glow = new SolidBrush(Color.FromArgb(mood == PointerMood.Offline ? 0 : 70, colors[1])))
            g.FillEllipse(glow, 6, 4, 28, 28);

        Look.DrawMark(g, new RectangleF(2, 2, 22, 22), mood, 1.7f);

        if (mood == PointerMood.Hearing) DrawMeter(g, 28, 22);
        if (mood == PointerMood.Working) DrawSpinner(g, 30, 24, colors[0]);

        Native.Present(this, bitmap);
    }

    void DrawMeter(Graphics g, float x, float y)
    {
        using var back = new SolidBrush(Color.FromArgb(170, 0, 0, 0));
        using var capsule = Look.Capsule(new RectangleF(x, y, 26, 16));
        g.FillPath(back, capsule);
        var weights = new[] { 0.45f, 0.8f, 1f, 0.7f, 0.5f };
        for (var i = 0; i < weights.Length; i++)
        {
            var h = 3 + 9 * Math.Max(0.18f, level) * weights[i];
            using var bar = new SolidBrush(Color.White);
            g.FillRectangle(bar, x + 4 + i * 4, y + 13 - h, 2.2f, h);
        }
    }

    void DrawSpinner(Graphics g, float x, float y, Color color)
    {
        using var fill = new SolidBrush(color);
        g.FillEllipse(fill, x, y, 16, 16);
        using var pen = new Pen(Color.White, 1.8f) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        g.DrawArc(pen, x + 3.5f, y + 3.5f, 9, 9, spin, 250);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) timer.Dispose();
        base.Dispose(disposing);
    }
}

static class CursorSkin
{
    const uint SpiSetCursors = 0x0057;
    const int OcrNormal = 32512;
    static bool applied;

    public static void Apply()
    {
        if (applied) return;
        try
        {
            var blank = BlankCursor();
            if (blank != IntPtr.Zero) SetSystemCursor(blank, OcrNormal);
            applied = true;
        }
        catch
        {
            Restore();
        }
    }

    public static void Restore()
    {
        try { SystemParametersInfo(SpiSetCursors, 0, IntPtr.Zero, 0); } catch { }
        applied = false;
    }

    static IntPtr BlankCursor()
    {
        var and = new byte[128];
        var xor = new byte[128];
        Array.Fill(and, (byte)0xFF);
        return CreateCursor(IntPtr.Zero, 0, 0, 32, 32, and, xor);
    }

    [DllImport("user32.dll")] static extern IntPtr CreateCursor(IntPtr hInst, int xHotSpot, int yHotSpot, int nWidth, int nHeight, byte[] pvANDPlane, byte[] pvXORPlane);
    [DllImport("user32.dll")] static extern bool SetSystemCursor(IntPtr cursor, int id);
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint action, uint param, IntPtr data, uint winIni);
}
