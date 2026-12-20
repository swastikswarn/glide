using System.Diagnostics;
using System.Drawing.Drawing2D;

namespace Glide.Windows;

sealed class SetupForm : Form
{
    readonly TextBox key = new();
    readonly Label error = new();
    readonly Button save = new();
    public event Action<string>? Saved;

    public SetupForm(string? message = null)
    {
        Text = "Meet Glide";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(460, 340);
        BackColor = Look.Ink;
        ForeColor = Color.White;
        Font = new Font("Segoe UI", 10);
        DoubleBuffered = true;
        ShowInTaskbar = true;
        TopMost = true;

        key.SetBounds(36, 164, 388, 36);
        key.UseSystemPasswordChar = true;
        key.BorderStyle = BorderStyle.FixedSingle;
        key.BackColor = Color.FromArgb(32, 32, 44);
        key.ForeColor = Color.White;
        key.Font = new Font("Segoe UI", 11);
        error.SetBounds(36, 208, 388, 36);
        error.ForeColor = Color.FromArgb(255, 138, 138);
        error.BackColor = Look.Ink;
        error.Text = message ?? "";
        save.Text = "Continue";
        save.SetBounds(36, 256, 388, 44);
        save.FlatStyle = FlatStyle.Flat;
        save.FlatAppearance.BorderSize = 0;
        save.BackColor = Look.Blue;
        save.ForeColor = Color.White;
        save.Font = new Font("Segoe UI", 11, FontStyle.Bold);
        save.Click += async (_, _) => await Save();

        var link = new LinkLabel
        {
            Text = "Get a key",
            AutoSize = true,
            Left = 36,
            Top = 310,
            LinkColor = Look.Cyan,
            ActiveLinkColor = Color.White,
            BackColor = Look.Ink,
        };
        link.Click += (_, _) => Process.Start(new ProcessStartInfo("https://aistudio.google.com/apikey") { UseShellExecute = true });

        var close = new Button
        {
            Text = "✕",
            FlatStyle = FlatStyle.Flat,
            ForeColor = Look.Muted,
            BackColor = Color.Transparent,
            Left = 412,
            Top = 12,
            Width = 32,
            Height = 28,
        };
        close.FlatAppearance.BorderSize = 0;
        close.Click += (_, _) => Close();

        Controls.AddRange([key, error, save, link, close]);
        Paint += DrawChrome;
        MouseDown += (_, e) =>
        {
            if (e.Y < 48) Drag();
        };
        Load += (_, _) => ApplyRound();
    }

    void DrawChrome(object? sender, PaintEventArgs e)
    {
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using var wash = new LinearGradientBrush(new Rectangle(0, 0, Width, 120), Color.FromArgb(50, Look.Blue), Color.FromArgb(0, Look.Violet), 90f);
        e.Graphics.FillRectangle(wash, 0, 0, Width, 140);
        Look.DrawMark(e.Graphics, new RectangleF(36, 28, 28, 28), PointerMood.Listening, 1.8f);
        using var titleFont = new Font("Segoe UI", 22, FontStyle.Bold);
        using var leadFont = new Font("Segoe UI", 10);
        using var titleBrush = new SolidBrush(Color.White);
        using var leadBrush = new SolidBrush(Look.Muted);
        e.Graphics.DrawString("Meet Glide", titleFont, titleBrush, 34, 74);
        e.Graphics.DrawString("Paste your Gemini API key. It stays on this PC.", leadFont, leadBrush, 36, 122);
        using var pen = new Pen(Color.FromArgb(40, 255, 255, 255));
        using var path = Look.RoundRect(new RectangleF(0.5f, 0.5f, Width - 1, Height - 1), 18);
        e.Graphics.DrawPath(pen, path);
    }

    void ApplyRound()
    {
        using var path = Look.RoundRect(new RectangleF(0, 0, Width, Height), 18);
        Region = new Region(path);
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
