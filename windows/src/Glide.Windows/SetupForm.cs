using System.Diagnostics;
using System.Drawing.Drawing2D;

namespace Glide.Windows;

sealed class SetupForm : Form
{
    readonly TextBox key = new();
    readonly Label error = new();
    readonly Button save = new();
    readonly Button paste = new();
    public event Action<string>? Saved;

    public SetupForm(string? message = null)
    {
        Text = "Meet Glide";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.None;
        ClientSize = new Size(420, 468);
        BackColor = Look.Window;
        ForeColor = Color.White;
        Font = new Font("Segoe UI", 10);
        DoubleBuffered = true;
        ShowInTaskbar = true;
        TopMost = true;

        key.SetBounds(52, 278, 270, 24);
        key.UseSystemPasswordChar = true;
        key.BorderStyle = BorderStyle.None;
        key.BackColor = Look.Field;
        key.ForeColor = Color.White;
        key.Font = new Font("Segoe UI", 12);
        key.PlaceholderText = "Paste your Gemini API key";
        key.KeyDown += (_, e) => { if (e.KeyCode == Keys.Enter) _ = Save(); };

        paste.Text = "Paste";
        paste.SetBounds(328, 276, 50, 28);
        paste.FlatStyle = FlatStyle.Flat;
        paste.FlatAppearance.BorderSize = 0;
        paste.BackColor = Look.Field;
        paste.ForeColor = Look.Blue;
        paste.Font = new Font("Segoe UI", 9, FontStyle.Bold);
        paste.Click += (_, _) =>
        {
            if (Clipboard.ContainsText()) key.Text = Clipboard.GetText();
        };

        error.SetBounds(34, 318, 352, 36);
        error.ForeColor = Color.FromArgb(255, 138, 138);
        error.BackColor = Look.Window;
        error.Text = message ?? "";

        save.Text = "Continue";
        save.SetBounds(34, 358, 352, 40);
        save.FlatStyle = FlatStyle.Flat;
        save.FlatAppearance.BorderSize = 0;
        save.BackColor = Look.Blue;
        save.ForeColor = Color.White;
        save.Font = new Font("Segoe UI", 11, FontStyle.Bold);
        save.Click += async (_, _) => await Save();

        var close = new Button
        {
            Text = "",
            FlatStyle = FlatStyle.Flat,
            BackColor = Color.FromArgb(88, 88, 96),
            Left = 16,
            Top = 16,
            Width = 14,
            Height = 14,
        };
        close.FlatAppearance.BorderSize = 0;
        close.Click += (_, _) => Close();

        Controls.AddRange([key, paste, error, save, close]);
        Paint += DrawChrome;
        MouseDown += (_, e) => { if (e.Y < 56) Drag(); };
        Load += (_, _) =>
        {
            ApplyRound();
            key.Focus();
        };
        Resize += (_, _) => ApplyRound();
    }

    void DrawChrome(object? sender, PaintEventArgs e)
    {
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using (var wash = new LinearGradientBrush(new Rectangle(40, -40, 340, 180), Color.FromArgb(70, Look.Cyan), Color.FromArgb(0, Look.Violet), 90f))
            e.Graphics.FillEllipse(wash, 40, -50, 340, 180);

        try
        {
            var path = Path.Combine(AppContext.BaseDirectory, "Assets", "icon.png");
            if (File.Exists(path))
            {
                using var icon = Image.FromFile(path);
                e.Graphics.DrawImage(icon, new Rectangle(164, 44, 92, 92));
            }
            else Look.DrawMark(e.Graphics, new RectangleF(176, 56, 68, 68), PointerMood.Listening, 2.2f);
        }
        catch
        {
            Look.DrawMark(e.Graphics, new RectangleF(176, 56, 68, 68), PointerMood.Listening, 2.2f);
        }

        using var titleFont = new Font("Segoe UI", 23, FontStyle.Bold);
        using var leadFont = new Font("Segoe UI", 11);
        using var titleBrush = new SolidBrush(Color.White);
        using var leadBrush = new SolidBrush(Look.Muted);
        var title = "Meet Glide";
        var titleSize = e.Graphics.MeasureString(title, titleFont);
        e.Graphics.DrawString(title, titleFont, titleBrush, (Width - titleSize.Width) / 2, 148);
        var lead = "Talk to your PC and it does the work.\nConnect your Gemini API key to begin.";
        var leadSize = e.Graphics.MeasureString(lead, leadFont);
        e.Graphics.DrawString(lead, leadFont, leadBrush, (Width - leadSize.Width) / 2, 188);

        using var field = Look.RoundRect(new RectangleF(34, 268, 352, 42), 12);
        using var fieldFill = new SolidBrush(Look.Field);
        using var fieldStroke = new Pen(key.Focused ? Look.Blue : Color.FromArgb(40, 255, 255, 255), key.Focused ? 1.6f : 1f);
        e.Graphics.FillPath(fieldFill, field);
        e.Graphics.DrawPath(fieldStroke, field);

        using var lockBrush = new SolidBrush(Look.Muted);
        Look.DrawLock(e.Graphics, new RectangleF(118, 416, 11, 13), Look.Muted);
        using var foot = new Font("Segoe UI", 10);
        e.Graphics.DrawString("Kept on this PC.", foot, lockBrush, 134, 414);
        using var link = new SolidBrush(Look.Blue);
        e.Graphics.DrawString("Get a key", foot, link, 248, 414);

        using var pen = new Pen(Color.FromArgb(40, 255, 255, 255));
        using var border = Look.RoundRect(new RectangleF(0.5f, 0.5f, Width - 1, Height - 1), 18);
        e.Graphics.DrawPath(pen, border);
    }

    protected override void OnMouseClick(MouseEventArgs e)
    {
        if (e.Y >= 410 && e.X >= 240)
            Process.Start(new ProcessStartInfo("https://aistudio.google.com/apikey") { UseShellExecute = true });
        base.OnMouseClick(e);
    }

    void ApplyRound()
    {
        using var path = Look.RoundRect(new RectangleF(0, 0, Width, Height), 18);
        Region = new Region(path);
        using var closePath = new GraphicsPath();
        closePath.AddEllipse(16, 16, 14, 14);
        if (Controls.Count > 0) Controls[^1].Region = new Region(closePath);
    }

    async Task Save()
    {
        var candidate = key.Text.Trim();
        if (candidate.Length == 0) return;
        save.Enabled = false;
        error.Text = "Checking the key…";
        var problem = await GeminiLive.CheckKey(candidate);
        save.Enabled = true;
        if (problem != null)
        {
            error.Text = problem;
            return;
        }
        Preferences.SaveApiKey(candidate);
        Saved?.Invoke(candidate);
        Close();
    }

    void Drag()
    {
        ReleaseCapture();
        SendMessage(Handle, 0xA1, 2, 0);
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool ReleaseCapture();
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);
}
