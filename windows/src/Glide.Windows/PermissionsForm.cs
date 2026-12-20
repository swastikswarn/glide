using System.Diagnostics;
using System.Drawing.Drawing2D;
using NAudio.Wave;

namespace Glide.Windows;

sealed class PermissionsForm : Form
{
    readonly System.Windows.Forms.Timer timer = new() { Interval = 1000 };
    bool microphone;
    public event Action? Granted;

    public PermissionsForm()
    {
        Text = "Glide";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.None;
        ClientSize = new Size(420, 430);
        BackColor = Look.Window;
        DoubleBuffered = true;
        TopMost = true;
        ShowInTaskbar = true;
        Paint += Draw;
        MouseClick += OnClick;
        MouseDown += (_, e) => { if (e.Y < 48) Drag(); };
        Load += (_, _) =>
        {
            using var path = Look.RoundRect(new RectangleF(0, 0, Width, Height), 18);
            Region = new Region(path);
            RefreshMic();
        };
        timer.Tick += (_, _) => RefreshMic();
        timer.Start();
    }

    public static bool MicrophoneAllowed()
    {
        try
        {
            using var mic = new WaveInEvent { BufferMilliseconds = 40 };
            mic.StartRecording();
            mic.StopRecording();
            return true;
        }
        catch
        {
            return false;
        }
    }

    void RefreshMic()
    {
        microphone = MicrophoneAllowed();
        Invalidate();
        if (microphone)
        {
            timer.Stop();
            Granted?.Invoke();
        }
    }

    void Draw(object? sender, PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        try
        {
            var path = Path.Combine(AppContext.BaseDirectory, "Assets", "icon.png");
            if (File.Exists(path))
            {
                using var icon = Image.FromFile(path);
                g.DrawImage(icon, 164, 36, 92, 92);
            }
        }
        catch { }

        using var titleFont = new Font("Segoe UI", 22, FontStyle.Bold);
        using var leadFont = new Font("Segoe UI", 11);
        using var white = new SolidBrush(Color.White);
        using var muted = new SolidBrush(Look.Muted);
        var title = "A quick permission";
        var titleSize = g.MeasureString(title, titleFont);
        g.DrawString(title, titleFont, white, (Width - titleSize.Width) / 2, 140);
        var lead = "Glide needs to hear you so it can\ncarry out what you ask.";
        var leadSize = g.MeasureString(lead, leadFont);
        g.DrawString(lead, leadFont, muted, (Width - leadSize.Width) / 2, 180);

        using var card = Look.RoundRect(new RectangleF(34, 236, 352, 64), 14);
        using var fill = new SolidBrush(Color.FromArgb(24, 255, 255, 255));
        g.FillPath(fill, card);
        using var iconFill = new SolidBrush(Color.FromArgb(52, 199, 89));
        g.FillEllipse(iconFill, 50, 250, 36, 36);
        Look.DrawMic(g, new RectangleF(58, 258, 20, 20), Color.White, false);
        using var row = new Font("Segoe UI", 11, FontStyle.Bold);
        using var detail = new Font("Segoe UI", 10);
        g.DrawString("Microphone", row, white, 98, 246);
        g.DrawString("Hears what you ask for", detail, muted, 98, 266);
        if (microphone)
        {
            using var ok = new SolidBrush(Color.FromArgb(52, 199, 89));
            g.FillEllipse(ok, 344, 256, 22, 22);
        }
        else
        {
            using var allow = Look.Capsule(new RectangleF(312, 252, 60, 28));
            using var allowFill = new SolidBrush(Color.FromArgb(40, 255, 255, 255));
            g.FillPath(allowFill, allow);
            g.DrawString("Allow", detail, white, 324, 258);
        }

        using var note = new Font("Segoe UI", 10);
        g.DrawString("If Windows already shows the mic as on,\nopen Privacy settings and allow desktop apps.", note, muted, 48, 320);
        using var link = new SolidBrush(Look.Blue);
        g.DrawString("Open microphone settings", note, link, 118, 372);
    }

    void OnClick(object? sender, MouseEventArgs e)
    {
        if (e.Y >= 248 && e.Y <= 284 && e.X >= 300)
        {
            Process.Start(new ProcessStartInfo("ms-settings:privacy-microphone") { UseShellExecute = true });
            try
            {
                using var mic = new WaveInEvent();
                mic.StartRecording();
                mic.StopRecording();
            }
            catch { }
        }
        if (e.Y >= 368) Process.Start(new ProcessStartInfo("ms-settings:privacy-microphone") { UseShellExecute = true });
    }

    void Drag()
    {
        ReleaseCapture();
        SendMessage(Handle, 0xA1, 2, 0);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) timer.Dispose();
        base.Dispose(disposing);
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ReleaseCapture();
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);
}
