using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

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
        status = string.IsNullOrWhiteSpace(text) ? "Listening" : text.Trim();
        live = isLive;
        micOn = micEnabled;
        onCall = callActive;
        Place();
    }

    public void Place()
    {
        scale = Math.Max(1f, DeviceDpi / 96f);
        var label = DisplayLabel();
        using var font = new Font("Segoe UI Semibold", 13f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
        var textWidth = TextRenderer.MeasureText(label, font).Width;
        var width = Math.Clamp(168 + textWidth, 420, 560);
        Width = (int)Math.Round(width * scale);
        Height = (int)Math.Round(64 * scale);
        var screen = Screen.FromPoint(Cursor.Position).WorkingArea;
        Left = screen.Left + (screen.Width - Width) / 2;
        Top = screen.Top + (int)Math.Round(10 * scale);
        Render();
    }

    string DisplayLabel()
    {
        if (status.Length <= 42) return status;
        return status[..41] + "…";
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
        var right = Width - 18 * scale;
        if (index == 2)
        {
            var width = 64 * scale;
            return new RectangleF(right - width, top, width, size);
        }
        var x = right - 64 * scale - 10 * scale - size - (1 - index) * (size + 8 * scale);
        return new RectangleF(x, top, size, size);
    }

    void Render()
    {
        if (!IsHandleCreated) return;
        using var bitmap = new Bitmap(Width, Height, PixelFormat.Format32bppPArgb);
        using var g = Graphics.FromImage(bitmap);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
        g.Clear(Color.Transparent);

        var pill = new RectangleF(6 * scale, 6 * scale, Width - 12 * scale, Height - 12 * scale);
        using (var path = Look.Capsule(pill))
        using (var fill = new SolidBrush(Color.FromArgb(220, 12, 12, 16)))
        using (var stroke = new Pen(Color.FromArgb(48, 255, 255, 255), 1.2f))
        {
            g.FillPath(fill, path);
            g.DrawPath(stroke, path);
        }

        using (var dot = new SolidBrush(live && micOn ? Color.FromArgb(48, 209, 88) : Color.FromArgb(255, 159, 10)))
            g.FillEllipse(dot, 20 * scale, Height / 2f - 4.5f * scale, 9 * scale, 9 * scale);

        using var font = new Font("Segoe UI Semibold", 13f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
        using var text = new SolidBrush(Color.White);
        var label = DisplayLabel();
        var textTop = (Height - font.GetHeight(g)) / 2f;
        g.DrawString(label, font, text, 38 * scale, textTop);

        DrawRoundButton(g, 0, micOn ? Look.Blue : Color.FromArgb(36, 255, 255, 255), true);
        DrawRoundButton(g, 1, Color.FromArgb(36, 255, 255, 255), false);
        DrawStop(g);

        Native.Present(this, bitmap);
    }

    void DrawRoundButton(Graphics g, int index, Color fill, bool mic)
    {
        var rect = ButtonRect(index);
        if (hover == index) fill = Color.FromArgb(Math.Min(255, fill.A + 28), fill.R, fill.G, fill.B);
        if (pressed == index) fill = Color.FromArgb(Math.Min(255, fill.A + 18), fill.R, fill.G, fill.B);
        using var brush = new SolidBrush(fill);
        g.FillEllipse(brush, rect);
        var icon = RectangleF.Inflate(rect, -7.5f * scale, -7.5f * scale);
        if (mic) Look.DrawMic(g, icon, micOn ? Color.White : Color.FromArgb(190, 255, 255, 255), !micOn);
        else Look.DrawKeyboard(g, icon, Color.White);
    }

    void DrawStop(Graphics g)
    {
        var rect = ButtonRect(2);
        var fill = onCall ? Color.FromArgb(hover == 2 ? 240 : 220, 255, 69, 58) : Color.FromArgb(hover == 2 ? 255 : 235, Look.Blue);
        using var path = Look.Capsule(rect);
        using var brush = new SolidBrush(fill);
        g.FillPath(brush, path);
        using var font = new Font("Segoe UI Semibold", 12.5f * scale, FontStyle.Bold, GraphicsUnit.Pixel);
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
