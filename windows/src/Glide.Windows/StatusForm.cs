using System.Drawing.Drawing2D;

namespace Glide.Windows;

sealed class StatusForm : Form
{
    readonly SessionController session;
    readonly Action changeKey;
    readonly Action connect;
    readonly Action type;
    readonly Action quit;
    bool speaks = Preferences.SpeaksReplies;
    bool wake = Preferences.ListensForName;
    SpokenVoice voice = Preferences.Voice;

    public StatusForm(SessionController session, Action changeKey, Action connect, Action type, Action quit)
    {
        this.session = session;
        this.changeKey = changeKey;
        this.connect = connect;
        this.type = type;
        this.quit = quit;
        Text = "Glide";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        TopMost = true;
        AutoScaleMode = AutoScaleMode.None;
        ClientSize = new Size(304, 292);
        BackColor = Color.FromArgb(28, 28, 34);
        DoubleBuffered = true;
        KeyPreview = true;
        Paint += Draw;
        Deactivate += (_, _) => Close();
        KeyDown += (_, e) => { if (e.KeyCode == Keys.Escape) Close(); };
        Load += (_, _) =>
        {
            using var path = Look.RoundRect(new RectangleF(0, 0, Width, Height), 24);
            Region = new Region(path);
            Place();
        };
        MouseClick += OnClick;
    }

    void Place()
    {
        var area = Screen.PrimaryScreen?.WorkingArea ?? Screen.FromPoint(Cursor.Position).WorkingArea;
        Left = area.Right - Width - 12;
        Top = area.Bottom - Height - 12;
    }

    void Draw(object? sender, PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(BackColor);
        try
        {
            var path = Path.Combine(AppContext.BaseDirectory, "Assets", "icon.png");
            if (File.Exists(path))
            {
                using var icon = Image.FromFile(path);
                g.DrawImage(icon, 16, 16, 42, 42);
            }
        }
        catch { Look.DrawMark(g, new RectangleF(20, 20, 28, 28), PointerMood.Listening, 1.6f); }

        using var title = new Font("Segoe UI", 13, FontStyle.Bold);
        using var small = new Font("Segoe UI", 10);
        using var white = new SolidBrush(Color.White);
        using var muted = new SolidBrush(Look.Muted);
        g.DrawString("Glide", title, white, 68, 16);
        using var dot = new SolidBrush(session.Phase == SessionPhase.Live ? Color.FromArgb(52, 199, 89) : Color.FromArgb(255, 159, 10));
        g.FillEllipse(dot, 68, 42, 7, 7);
        g.DrawString(StatusLine(), small, muted, 80, 38);

        DrawCard(g, 12, 72, 280, speaks ? 118 : 78);
        DrawRow(g, 24, 84, "Replies", speaks ? "Voice" : "Text");
        if (speaks) DrawRow(g, 24, 118, "Voice", voice.Title() + " · " + voice.Character());
        DrawRow(g, 24, speaks ? 152 : 118, "“Hey Glide”", wake ? "Keeps the mic on" : "Off");

        DrawCard(g, 12, speaks ? 200 : 160, 280, 44);
        DrawRow(g, 24, speaks ? 210 : 170, "Gemini API key", Preferences.ApiKey == null ? "Add" : "Change");

        using var foot = new Font("Segoe UI", 10);
        g.DrawString("esc stops     ctrl shift space types", foot, muted, 18, Height - 28);
        g.DrawString("Quit", foot, muted, Width - 52, Height - 28);
    }

    string StatusLine()
    {
        if (Preferences.ApiKey == null) return "Add your Gemini key";
        return session.Phase switch
        {
            SessionPhase.Live => session.MicMuted ? "Connected, mic off" : "Connected",
            SessionPhase.Connecting => "Connecting…",
            SessionPhase.HungUp => Preferences.ListensForName ? "Say “Hey Glide”" : "Disconnected",
            SessionPhase.Failed => session.StatusText,
            _ => "Disconnected",
        };
    }

    static void DrawCard(Graphics g, int x, int y, int w, int h)
    {
        using var path = Look.RoundRect(new RectangleF(x, y, w, h), 14);
        using var fill = new SolidBrush(Color.FromArgb(28, 255, 255, 255));
        g.FillPath(fill, path);
    }

    static void DrawRow(Graphics g, int x, int y, string title, string value)
    {
        using var font = new Font("Segoe UI", 11);
        using var white = new SolidBrush(Color.White);
        using var muted = new SolidBrush(Look.Muted);
        g.DrawString(title, font, white, x, y);
        var size = g.MeasureString(value, font);
        g.DrawString(value, font, muted, 276 - size.Width, y);
    }

    void OnClick(object? sender, MouseEventArgs e)
    {
        if (e.Y > Height - 36 && e.X > Width - 60) { quit(); Close(); return; }
        if (e.Y > Height - 36 && e.X < 180) { type(); Close(); return; }
        if (Hit(e, 72, 110))
        {
            speaks = !speaks;
            Preferences.SpeaksReplies = speaks;
            Height = speaks ? 292 : 252;
            Invalidate();
            return;
        }
        if (speaks && Hit(e, 110, 148))
        {
            var all = Enum.GetValues<SpokenVoice>();
            voice = all[(Array.IndexOf(all, voice) + 1) % all.Length];
            Preferences.Voice = voice;
            Invalidate();
            return;
        }
        if (Hit(e, speaks ? 148 : 114, speaks ? 186 : 152))
        {
            wake = !wake;
            Preferences.ListensForName = wake;
            session.WakeSettingChanged();
            Invalidate();
            return;
        }
        if (Hit(e, speaks ? 200 : 160, speaks ? 244 : 204))
        {
            changeKey();
            Close();
            return;
        }
        if (e.Y < 64 && e.X > 200)
        {
            connect();
            Close();
        }
    }

    static bool Hit(MouseEventArgs e, int top, int bottom) => e.Y >= top && e.Y <= bottom;
}
