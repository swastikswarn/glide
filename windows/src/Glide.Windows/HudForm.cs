using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace Glide.Windows;

sealed class HudForm : LayeredForm
{
    public static HudForm? Current { get; private set; }

    readonly System.Windows.Forms.Timer restore = new() { Interval = 900 };
    string status = "Disconnected";
    bool live;
    bool micOn;
    bool onCall;
    int hover = -1;
    int pressed = -1;
    float scale = 1f;

    public event Action? MicClicked;
    public event Action? TypeClicked;
    public event Action? StopClicked;

    public HudForm()
    {
        Current = this;
        Text = "Glide";
        Width = 432;
        Height = 64;
        restore.Tick += (_, _) =>
        {
            restore.Stop();
            PassThrough(false);
        };
        Place();
    }

    public void SetStatus(string text, bool isLive, bool micEnabled, bool callActive)
    {
        status = text;
        live = isLive;
        micOn = micEnabled;
        onCall = callActive;
        Render();
    }

    public void Place()
    {
        scale = Math.Max(1f, DeviceDpi / 96f);
        Width = (int)Math.Round(432 * scale);
        Height = (int)Math.Round(64 * scale);
        var screen = Screen.FromPoint(Cursor.Position).WorkingArea;
        Left = screen.Left + (screen.Width - Width) / 2;
        Top = screen.Top + (int)Math.Round(10 * scale);
        Render();
    }

    public void YieldIfHit(Point screenPoint)
    {
        if (!Bounds.Contains(screenPoint)) return;
        PassThrough(true);
        restore.Stop();
        restore.Start();
    }

    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        Place();
    }

    protected override void OnDpiChanged(DpiChangedEventArgs e)
    {
        base.OnDpiChanged(e);
        Place();
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        var next = Hit(e.Location);
        if (next != hover)
        {
            hover = next;
            Render();
        }
        base.OnMouseMove(e);
    }

    protected override void OnMouseLeave(EventArgs e)
    {
        hover = -1;
        pressed = -1;
        Render();
        base.OnMouseLeave(e);
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        pressed = Hit(e.Location);
        Render();
        base.OnMouseDown(e);
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        var hit = Hit(e.Location);
        if (hit >= 0 && hit == pressed)
        {
            if (hit == 0) MicClicked?.Invoke();
            if (hit == 1) TypeClicked?.Invoke();
            if (hit == 2) StopClicked?.Invoke();
        }
        pressed = -1;
        Render();
        base.OnMouseUp(e);
    }

    void PassThrough(bool on)
    {
        if (!IsHandleCreated) return;
        var style = Native.GetWindowLong(Handle, Native.GwlExStyle);
        style = on ? style | Native.WsExTransparent : style & ~Native.WsExTransparent;
        Native.SetWindowLong(Handle, Native.GwlExStyle, style);
    }

    int Hit(Point point)
    {
        for (var i = 0; i < 3; i++)
            if (ButtonRect(i).Contains(point)) return i;
        return -1;
    }

    RectangleF ButtonRect(int index)
    {
        var size = 32 * scale;
        var top = (Height - size) / 2f;
        var right = Width - 16 * scale;
        if (index == 2)
        {
            var width = 62 * scale;
            return new RectangleF(right - width, top, width, size);
        }
        var x = right - 62 * scale - 10 * scale - size - (1 - index) * (size + 8 * scale);
        return new RectangleF(x, top, size, size);
    }

    void Render()
    {
        if (!IsHandleCreated) return;
        using var bitmap = new Bitmap(Width, Height, PixelFormat.Format32bppPArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
        g.Clear(Color.Transparent);

        var pill = new RectangleF(4 * scale, 6 * scale, Width - 8 * scale, Height - 12 * scale);
        using (var path = Look.Capsule(pill))
        using (var fill = new SolidBrush(Color.FromArgb(214, 8, 8, 12)))
        using (var stroke = new Pen(Color.FromArgb(48, 255, 255, 255), 1f))
        {
            g.FillPath(fill, path);
            g.DrawPath(stroke, path);
        }

        Look.DrawMark(g, new RectangleF(18 * scale, 22 * scale, 18 * scale, 18 * scale), live ? PointerMood.Listening : PointerMood.Offline, 1.3f * scale);

        using (var dot = new SolidBrush(live && micOn ? Color.FromArgb(80, 220, 140) : Color.FromArgb(255, 176, 72)))
            g.FillEllipse(dot, 44 * scale, Height / 2f - 4 * scale, 8 * scale, 8 * scale);

        using var font = new Font("Segoe UI", 13f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
        using var text = new SolidBrush(Color.White);
        var label = status.Length > 28 ? status[..28] + "…" : status;
        g.DrawString(label, font, text, 58 * scale, Height / 2f - 9 * scale);

        DrawIconButton(g, 0, micOn ? Look.Blue : Color.FromArgb(40, 255, 255, 255), micOn ? "mic" : "mute");
        DrawIconButton(g, 1, Color.FromArgb(40, 255, 255, 255), "type");
        DrawStop(g);

        Native.Present(this, bitmap);
    }

    void DrawIconButton(Graphics g, int index, Color fill, string kind)
    {
        var rect = ButtonRect(index);
        if (hover == index) fill = Color.FromArgb(Math.Min(255, fill.A + 30), fill);
        using var brush = new SolidBrush(fill);
        g.FillEllipse(brush, rect);
        using var pen = new Pen(Color.White, 1.6f * scale) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        var cx = rect.X + rect.Width / 2;
        var cy = rect.Y + rect.Height / 2;
        if (kind == "type")
        {
            g.DrawRectangle(pen, cx - 8 * scale, cy - 5 * scale, 16 * scale, 10 * scale);
            g.DrawLine(pen, cx - 5 * scale, cy + 1 * scale, cx + 5 * scale, cy + 1 * scale);
        }
        else
        {
            g.DrawArc(pen, cx - 4 * scale, cy - 7 * scale, 8 * scale, 10 * scale, 200, 140);
            g.DrawLine(pen, cx, cy + 3 * scale, cx, cy + 7 * scale);
            g.DrawLine(pen, cx - 4 * scale, cy + 7 * scale, cx + 4 * scale, cy + 7 * scale);
            if (kind == "mute") g.DrawLine(pen, cx - 7 * scale, cy - 7 * scale, cx + 7 * scale, cy + 7 * scale);
        }
    }

    void DrawStop(Graphics g)
    {
        var rect = ButtonRect(2);
        var fill = onCall ? Color.FromArgb(hover == 2 ? 230 : 210, 220, 64, 64) : Color.FromArgb(hover == 2 ? 255 : 230, Look.Blue);
        using var path = Look.Capsule(rect);
        using var brush = new SolidBrush(fill);
        g.FillPath(brush, path);
        using var font = new Font("Segoe UI", 12.5f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
        using var text = new SolidBrush(Color.White);
        var label = onCall ? "Stop" : "Start";
        var size = g.MeasureString(label, font);
        g.DrawString(label, font, text, rect.X + (rect.Width - size.Width) / 2, rect.Y + (rect.Height - size.Height) / 2);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            restore.Dispose();
            if (Current == this) Current = null;
        }
        base.Dispose(disposing);
    }
}
