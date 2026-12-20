using System.Drawing.Drawing2D;

namespace Glide.Setup;

sealed class SetupForm : Form
{
    readonly Label status = new();
    readonly Button action = new();
    readonly CheckBox launch = new();
    readonly bool uninstall;
    bool finished;

    public SetupForm(bool uninstall)
    {
        this.uninstall = uninstall;
        Text = uninstall ? "Glide Setup — Uninstall" : "Glide Setup";
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(540, 360);
        BackColor = Color.FromArgb(28, 28, 34);
        ForeColor = Color.White;
        Font = new Font("Segoe UI", 10);
        DoubleBuffered = true;

        var title = new Label
        {
            Text = uninstall ? "Uninstall Glide" : "Install Glide",
            Font = new Font("Segoe UI", 22, FontStyle.Bold),
            AutoSize = true,
            Left = 132,
            Top = 36,
        };
        var lead = new Label
        {
            Text = uninstall
                ? "This installer package will remove Glide from Program Files."
                : "This installer package puts Glide in Program Files.",
            ForeColor = Color.FromArgb(176, 180, 196),
            AutoSize = false,
            Left = 132,
            Top = 78,
            Width = 372,
            Height = 52,
        };
        var path = new Label
        {
            Text = uninstall ? Installer.InstallDir : "Install location: " + Installer.InstallDir,
            ForeColor = Color.FromArgb(176, 180, 196),
            AutoSize = false,
            Left = 36,
            Top = 158,
            Width = 468,
            Height = 24,
        };
        status.SetBounds(36, 192, 468, 48);
        status.ForeColor = Color.FromArgb(176, 180, 196);
        status.Text = uninstall
            ? "Click Uninstall to remove the installed Glide package."
            : "Click Install to copy Glide into Program Files and add Start menu shortcuts.";

        launch.Text = "Open Glide when setup finishes";
        launch.Checked = true;
        launch.AutoSize = true;
        launch.Left = 36;
        launch.Top = 252;
        launch.ForeColor = Color.White;
        launch.Visible = !uninstall;

        action.Text = uninstall ? "Uninstall" : "Install";
        action.SetBounds(36, 298, 468, 40);
        action.FlatStyle = FlatStyle.Flat;
        action.FlatAppearance.BorderSize = 0;
        action.BackColor = Color.FromArgb(61, 143, 255);
        action.ForeColor = Color.White;
        action.Font = new Font("Segoe UI", 11, FontStyle.Bold);
        action.Click += async (_, _) => await Run();

        Controls.AddRange([title, lead, path, status, launch, action]);
        Paint += DrawIcon;
        try
        {
            using var stream = typeof(SetupForm).Assembly.GetManifestResourceStream("glide.ico");
            if (stream != null) Icon = new Icon(stream);
        }
        catch { }
    }

    void DrawIcon(object? sender, PaintEventArgs e)
    {
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        try
        {
            using var stream = typeof(SetupForm).Assembly.GetManifestResourceStream("icon.png");
            if (stream != null)
            {
                using var image = Image.FromStream(stream);
                e.Graphics.DrawImage(image, new Rectangle(36, 32, 80, 80));
            }
        }
        catch { }
    }

    async Task Run()
    {
        if (finished)
        {
            if (!uninstall && launch.Checked) Installer.Launch();
            Close();
            return;
        }

        action.Enabled = false;
        launch.Enabled = false;
        try
        {
            await Task.Run(() =>
            {
                void Report(string text) => BeginInvoke(() => status.Text = text);
                if (uninstall) Installer.Uninstall(Report);
                else Installer.Install(Report);
            });
            finished = true;
            action.Text = "Close";
            action.Enabled = true;
            status.Text = uninstall
                ? "Glide has been removed from Program Files."
                : "Glide is installed in Program Files. You can open it from the Start menu.";
        }
        catch (Exception error)
        {
            action.Enabled = true;
            launch.Enabled = true;
            status.Text = error.Message;
        }
    }
}
