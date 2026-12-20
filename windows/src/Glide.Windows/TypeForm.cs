using System.Drawing.Drawing2D;

namespace Glide.Windows;

sealed class TypeForm : Form
{
    readonly TextBox input = new();
    readonly Label hint = new();
    readonly SessionController session;
    readonly Button mic = new();
    readonly Button send = new();
    public event Action<string>? Submitted;
    public event Action? ConnectClicked;
    public event Action? MicClicked;

    public TypeForm(SessionController session)
    {
        this.session = session;
        Text = "Ask Glide";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        TopMost = true;
        AutoScaleMode = AutoScaleMode.None;
        ClientSize = new Size(560, 86);
        BackColor = Color.FromArgb(18, 18, 28);
        DoubleBuffered = true;
        ShowInTaskbar = false;
        KeyPreview = true;

        input.SetBounds(50, 16, 392, 30);
        input.Font = new Font("Segoe UI", 16, GraphicsUnit.Pixel);
        input.BorderStyle = BorderStyle.None;
        input.BackColor = BackColor;
        input.ForeColor = Color.White;
        input.PlaceholderText = "What should Glide do?";

        hint.SetBounds(50, 52, 460, 20);
        hint.Font = new Font("Segoe UI", 12, GraphicsUnit.Pixel);
        hint.ForeColor = Look.Muted;
        hint.BackColor = BackColor;

        StyleRound(mic, 456, 16, Color.FromArgb(36, 255, 255, 255));
        StyleRound(send, 500, 16, Look.Blue);
        mic.Paint += (_, e) => Look.DrawMic(e.Graphics, new RectangleF(7, 7, 18, 18), session.MicMuted ? Look.Muted : Color.White, session.MicMuted);
        send.Text = "↑";
        send.Font = new Font("Segoe UI", 13, FontStyle.Bold);
        mic.Click += (_, _) => { MicClicked?.Invoke(); mic.Invalidate(); };
        send.Click += (_, _) => Submit();
        input.KeyDown += (_, args) =>
        {
            if (args.KeyCode == Keys.Enter)
            {
                args.SuppressKeyPress = true;
                Submit();
            }
            if (args.KeyCode == Keys.Escape) Close();
        };
        KeyDown += (_, args) => { if (args.KeyCode == Keys.Escape) Close(); };
        Controls.AddRange([input, hint, mic, send]);
        Paint += Draw;
        Load += (_, _) =>
        {
            using var path = Look.RoundRect(new RectangleF(0, 0, Width, Height), 22);
            Region = new Region(path);
            Place();
            RefreshHint();
            if (input.Visible) input.Focus();
        };
    }

    public void RefreshHint()
    {
        hint.Text = session.Phase switch
        {
            SessionPhase.Live => session.MicMuted ? "The mic is off. Replies appear as text under the pointer." : "The mic is on, so you can also just talk.",
            SessionPhase.Connecting => "Connecting… You can already type.",
            SessionPhase.Failed => session.StatusText,
            _ => "Press Enter to connect.",
        };
        input.Visible = session.OnCall;
        mic.Visible = session.OnCall;
        send.Visible = session.OnCall;
        if (!session.OnCall) hint.Text = "Glide isn't connected. Press Enter to connect.";
        Invalidate();
    }

    void Place()
    {
        var area = Screen.FromPoint(Cursor.Position).WorkingArea;
        Left = area.Left + (area.Width - Width) / 2;
        Top = area.Top + (int)(area.Height * 0.16);
    }

    void Draw(object? sender, PaintEventArgs e)
    {
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        Look.DrawMark(e.Graphics, new RectangleF(18, 20, 18, 18), PointerMood.Listening, 1.5f);
        using var pen = new Pen(Color.FromArgb(50, 255, 255, 255));
        using var path = Look.RoundRect(new RectangleF(0.5f, 0.5f, Width - 1, Height - 1), 22);
        e.Graphics.DrawPath(pen, path);
        if (!session.OnCall)
        {
            using var font = new Font("Segoe UI", 16, GraphicsUnit.Pixel);
            using var brush = new SolidBrush(Look.Muted);
            e.Graphics.DrawString("Glide isn't connected", font, brush, 48, 18);
        }
    }

    static void StyleRound(Button button, int x, int y, Color fill)
    {
        button.Left = x;
        button.Top = y;
        button.Width = 32;
        button.Height = 32;
        button.FlatStyle = FlatStyle.Flat;
        button.FlatAppearance.BorderSize = 0;
        button.BackColor = fill;
        button.ForeColor = Color.White;
        button.TabStop = false;
        using var path = new GraphicsPath();
        path.AddEllipse(0, 0, 32, 32);
        button.Region = new Region(path);
    }

    void Submit()
    {
        if (!session.OnCall)
        {
            ConnectClicked?.Invoke();
            RefreshHint();
            return;
        }
        var text = input.Text.Trim();
        if (text.Length == 0) return;
        Submitted?.Invoke(text);
        Close();
    }
}
