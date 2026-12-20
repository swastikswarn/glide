using System.Diagnostics;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Glide.Setup;

static class Installer
{
    public const string AppName = "Glide";
    public const string Version = "0.6.0";
    public static string InstallDir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), AppName);
    public static string StartMenuDir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu), "Programs", AppName);
    public static string DesktopShortcut => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory), "Glide.lnk");
    const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\Glide";

    public static void Install(Action<string> progress)
    {
        progress("Closing Glide if it is open…");
        StopGlide();

        progress("Installing Glide into Program Files…");
        Directory.CreateDirectory(InstallDir);
        ExtractPayload(InstallDir);

        var setupCopy = Path.Combine(InstallDir, "GlideSetup.exe");
        var self = Environment.ProcessPath ?? Application.ExecutablePath;
        if (!string.Equals(Path.GetFullPath(self), Path.GetFullPath(setupCopy), StringComparison.OrdinalIgnoreCase))
            File.Copy(self, setupCopy, true);

        progress("Creating shortcuts…");
        Directory.CreateDirectory(StartMenuDir);
        CreateShortcut(Path.Combine(StartMenuDir, "Glide.lnk"), Path.Combine(InstallDir, "Glide.exe"), InstallDir);
        CreateShortcut(Path.Combine(StartMenuDir, "Uninstall Glide.lnk"), setupCopy, InstallDir, "/uninstall");
        CreateShortcut(DesktopShortcut, Path.Combine(InstallDir, "Glide.exe"), InstallDir);

        progress("Registering the installer package…");
        using var key = Registry.LocalMachine.CreateSubKey(UninstallKey);
        key.SetValue("DisplayName", "Glide");
        key.SetValue("DisplayVersion", Version);
        key.SetValue("Publisher", "Glide");
        key.SetValue("InstallLocation", InstallDir);
        key.SetValue("DisplayIcon", Path.Combine(InstallDir, "Glide.exe"));
        key.SetValue("UninstallString", $"\"{setupCopy}\" /uninstall");
        key.SetValue("NoModify", 1, RegistryValueKind.DWord);
        key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
        progress("Glide is installed.");
    }

    public static void Uninstall(Action<string> progress)
    {
        progress("Closing Glide if it is open…");
        StopGlide();
        progress("Removing shortcuts…");
        TryDelete(DesktopShortcut);
        TryDeleteDir(StartMenuDir);
        progress("Removing Glide from Program Files…");
        Registry.LocalMachine.DeleteSubKeyTree(UninstallKey, false);
        if (Directory.Exists(InstallDir))
        {
            foreach (var file in Directory.GetFiles(InstallDir, "*", SearchOption.AllDirectories))
            {
                try { File.Delete(file); } catch { }
            }
            try { Directory.Delete(InstallDir, true); } catch { }
        }
        progress("Glide has been removed.");
    }

    public static void Launch()
    {
        var exe = Path.Combine(InstallDir, "Glide.exe");
        if (File.Exists(exe))
            Process.Start(new ProcessStartInfo(exe) { UseShellExecute = true, WorkingDirectory = InstallDir });
    }

    static void ExtractPayload(string destination)
    {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("GlidePayload.zip")
            ?? throw new InvalidOperationException("This installer package is missing the Glide files.");
        using var zip = new ZipArchive(stream, ZipArchiveMode.Read);
        foreach (var entry in zip.Entries)
        {
            var path = Path.Combine(destination, entry.FullName);
            if (string.IsNullOrEmpty(entry.Name))
            {
                Directory.CreateDirectory(path);
                continue;
            }
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            entry.ExtractToFile(path, true);
        }
    }

    static void StopGlide()
    {
        foreach (var process in Process.GetProcessesByName("Glide"))
        {
            try
            {
                process.CloseMainWindow();
                if (!process.WaitForExit(1500)) process.Kill(true);
            }
            catch { }
        }
    }

    static void CreateShortcut(string shortcutPath, string target, string workingDir, string arguments = "")
    {
        var type = Type.GetTypeFromProgID("WScript.Shell") ?? throw new InvalidOperationException("Windows Script Host is unavailable.");
        dynamic shell = Activator.CreateInstance(type)!;
        var shortcut = shell.CreateShortcut(shortcutPath);
        shortcut.TargetPath = target;
        shortcut.WorkingDirectory = workingDir;
        shortcut.Arguments = arguments;
        shortcut.IconLocation = Path.Combine(InstallDir, "Glide.exe");
        shortcut.Save();
        Marshal.FinalReleaseComObject(shortcut);
        Marshal.FinalReleaseComObject(shell);
    }

    static void TryDelete(string path)
    {
        try { if (File.Exists(path)) File.Delete(path); } catch { }
    }

    static void TryDeleteDir(string path)
    {
        try { if (Directory.Exists(path)) Directory.Delete(path, true); } catch { }
    }
}
