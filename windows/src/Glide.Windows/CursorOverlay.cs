using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

namespace Glide.Windows;

sealed class CursorOverlay : LayeredForm
{
    public static CursorOverlay? Current { get; private set; }

    readonly System.Windows.Forms.Timer timer = new() { Interval = 16 };
    readonly CaptionForm caption = new();
    readonly HighlightForm highlight = new();
    PointerMood mood = PointerMood.Offline;
    float level;
    float spin;
    PointF follow;
    DateTime lastStep = DateTime.UtcNow;

    protected override bool ClickThrough => true;

    public CursorOverlay()
    {
        Current = this;
        Width = 84;
        Height = 56;
        timer.Tick += (_, _) => Step();
    }

    public void SetMood(PointerMood next, float nextLevel = 0)
    {
        mood = next;
        level = Math.Clamp(nextLevel, 0, 1);
    }

    public void ShowCaption(string text)
    {
        caption.ShowText(text);
        PlaceCaption();
    }

    public void HideCaption() => caption.HideText();

    public void Highlight(Rectangle rect, string? label) => highlight.ShowBox(rect, label);

    public void ShowPointer()
    {
        if (!Visible) Show();
        timer.Start();
        Step();
    }

    void Step()
    {
        var mouse = Cursor.Position;
        var target = new PointF(mouse.X + 10, mouse.Y + 12);
        var now = DateTime.UtcNow;
        var part = CatchUp((now - lastStep).TotalSeconds);
        lastStep = now;
        if (follow == PointF.Empty) follow = target;
        follow = new PointF(follow.X + (target.X - follow.X) * part, follow.Y + (target.Y - follow.Y) * part);
        Left = (int)Math.Round(follow.X);
        Top = (int)Math.Round(follow.Y);
        spin = (spin + 8) % 360;
        Render();
        PlaceCaption();
    }

    internal static float CatchUp(double seconds) => (float)(1 - Math.Exp(-Math.Clamp(seconds, 1 / 120.0, 0.2) / 0.025));

    internal static string Tail(string text, int limit = 280)
    {
        var trimmed = text.Trim();
        if (trimmed.Length <= limit) return trimmed;
        var end = trimmed[^limit..];
        var space = end.IndexOf(' ');
        return "…" + (space >= 0 ? end[(space + 1)..] : end);
    }

    void PlaceCaption()
    {
        if (!caption.Visible) return;
        var area = Screen.FromPoint(Cursor.Position).WorkingArea;
        var x = Math.Clamp((int)follow.X, area.Left, area.Right - caption.Width);
        var y = (int)follow.Y + Height - 8;
        if (y + caption.Height > area.Bottom) y = Cursor.Position.Y - caption.Height - 8;
        caption.Location = new Point(x, y);
    }

    void Render()
    {
        if (!IsHandleCreated) return;
        using var bitmap = new Bitmap(Width, Height, PixelFormat.Format32bppPArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Color.Transparent);

        var colors = Look.MoodColors(mood);
        using (var glow = new SolidBrush(Color.FromArgb(mood == PointerMood.Offline ? 0 : 70, colors[1])))
            g.FillEllipse(glow, 10, 8, 28, 28);

        Look.DrawMark(g, new RectangleF(12, 10, 19, 19), mood, 1.75f);

        if (mood == PointerMood.Hearing) DrawMeter(g, 36, 28);
        if (mood == PointerMood.Working) DrawSpinner(g, 36, 28, colors[0]);

        Native.Present(this, bitmap);
    }

    void DrawMeter(Graphics g, float x, float y)
    {
        using var back = new SolidBrush(Color.FromArgb(158, 0, 0, 0));
        using var capsule = Look.Capsule(new RectangleF(x, y, 24, 17));
        g.FillPath(back, capsule);
        var weights = new[] { 0.55f, 1f, 0.75f, 0.45f };
        for (var i = 0; i < weights.Length; i++)
        {
            var h = 3 + 10 * Math.Max(0.18f, level) * weights[i];
            using var bar = new SolidBrush(Color.White);
            g.FillRectangle(bar, x + 4 + i * 5, y + 14 - h, 2.5f, h);
        }
    }

    void DrawSpinner(Graphics g, float x, float y, Color color)
    {
        using var fill = new SolidBrush(color);
        g.FillEllipse(fill, x, y, 17, 17);
        using var pen = new Pen(Color.White, 2f) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        g.DrawArc(pen, x + 4, y + 4, 9, 9, spin, 250);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            timer.Dispose();
            caption.Dispose();
            highlight.Dispose();
            if (Current == this) Current = null;
        }
        base.Dispose(disposing);
    }
}

sealed class CaptionForm : LayeredForm
{
    string text = "";
    protected override bool ClickThrough => true;

    public CaptionForm()
    {
        Width = 220;
        Height = 48;
    }

    public void ShowText(string next)
    {
        text = CursorOverlay.Tail(next);
        if (string.IsNullOrWhiteSpace(text))
        {
            HideText();
            return;
        }
        using var font = new Font("Segoe UI", 12, FontStyle.Bold, GraphicsUnit.Pixel);
        var size = TextRenderer.MeasureText(text, font, new Size(290, 200), TextFormatFlags.WordBreak);
        Width = Math.Max(80, size.Width + 28);
        Height = Math.Max(36, size.Height + 20);
        if (!Visible) Show();
        Render();
    }

    public void HideText()
    {
        if (Visible) Hide();
    }

    void Render()
    {
        if (!IsHandleCreated) return;
        using var bitmap = new Bitmap(Width, Height, PixelFormat.Format32bppPArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Color.Transparent);
        var box = new RectangleF(1, 1, Width - 2, Height - 2);
        using var path = Look.RoundRect(box, 15);
        using var fill = new SolidBrush(Color.FromArgb(235, 18, 18, 28));
        using var stroke = new Pen(Color.FromArgb(50, 255, 255, 255));
        g.FillPath(fill, path);
        g.DrawPath(stroke, path);
        using var font = new Font("Segoe UI", 12, FontStyle.Bold, GraphicsUnit.Pixel);
        using var brush = new SolidBrush(Color.White);
        g.DrawString(text, font, brush, new RectangleF(13, 9, Width - 26, Height - 16));
        Native.Present(this, bitmap);
    }
}

sealed class HighlightForm : LayeredForm
{
    readonly System.Windows.Forms.Timer hide = new() { Interval = 6000 };
    string? label;
    protected override bool ClickThrough => true;

    public HighlightForm()
    {
        hide.Tick += (_, _) =>
        {
            hide.Stop();
            Hide();
        };
    }

    public void ShowBox(Rectangle rect, string? next)
    {
        label = next;
        Bounds = Rectangle.Inflate(rect, 10, 10);
        if (!Visible) Show();
        Render();
        hide.Stop();
        hide.Start();
    }

    void Render()
    {
        if (!IsHandleCreated) return;
        using var bitmap = new Bitmap(Math.Max(1, Width), Math.Max(1, Height), PixelFormat.Format32bppPArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Color.Transparent);
        using var path = Look.RoundRect(new RectangleF(4, 10, Width - 8, Height - 14), 11);
        using var pen = new Pen(Look.Blue, 3);
        g.DrawPath(pen, path);
        if (!string.IsNullOrWhiteSpace(label))
        {
            using var font = new Font("Segoe UI", 11, FontStyle.Bold, GraphicsUnit.Pixel);
            var size = g.MeasureString(label, font);
            var chip = new RectangleF((Width - size.Width) / 2 - 8, 0, size.Width + 16, 20);
            using var fill = new SolidBrush(Look.Blue);
            using var capsule = Look.Capsule(chip);
            g.FillPath(fill, capsule);
            using var text = new SolidBrush(Color.White);
            g.DrawString(label, font, text, chip.X + 8, 3);
        }
        Native.Present(this, bitmap);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) hide.Dispose();
        base.Dispose(disposing);
    }
}
