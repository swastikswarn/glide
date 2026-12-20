using System.Drawing.Drawing2D;

namespace Glide.Windows;

sealed class TypeForm : Form
{
    readonly TextBox input = new();
    public event Action<string>? Submitted;

    public TypeForm()
    {
        Text = "Ask Glide";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.CenterScreen;
        TopMost = true;
        ClientSize = new Size(480, 72);
        BackColor = Look.Ink;
        DoubleBuffered = true;
        ShowInTaskbar = false;

        input.SetBounds(52, 20, 320, 32);
        input.Font = new Font("Segoe UI", 12);
        input.BorderStyle = BorderStyle.None;
        input.BackColor = Look.Ink;
        input.ForeColor = Color.White;
        input.PlaceholderText = "Ask Glide anything";
        var send = new Button
        {
            Text = "Send",
            Left = 384,
            Top = 16,
            Width = 76,
            Height = 40,
            FlatStyle = FlatStyle.Flat,
            BackColor = Look.Blue,
            ForeColor = Color.White,
            Font = new Font("Segoe UI", 10, FontStyle.Bold),
        };
        send.FlatAppearance.BorderSize = 0;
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
        Controls.AddRange([input, send]);
        Paint += (_, e) =>
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            Look.DrawMark(e.Graphics, new RectangleF(18, 24, 22, 22), PointerMood.Listening, 1.5f);
            using var pen = new Pen(Color.FromArgb(50, 255, 255, 255));
            using var path = Look.Capsule(new RectangleF(0.5f, 0.5f, Width - 1, Height - 1));
            e.Graphics.DrawPath(pen, path);
        };
        Load += (_, _) =>
        {
            using var path = Look.Capsule(new RectangleF(0, 0, Width, Height));
            Region = new Region(path);
            input.Focus();
        };
    }

    void Submit()
    {
        var text = input.Text.Trim();
        if (text.Length == 0) return;
        Submitted?.Invoke(text);
        Close();
    }
}
