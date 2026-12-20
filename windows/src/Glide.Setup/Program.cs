namespace Glide.Setup;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        var uninstall = args.Any(arg => arg.Equals("/uninstall", StringComparison.OrdinalIgnoreCase)
            || arg.Equals("--uninstall", StringComparison.OrdinalIgnoreCase));
        Application.Run(new SetupForm(uninstall));
    }
}
