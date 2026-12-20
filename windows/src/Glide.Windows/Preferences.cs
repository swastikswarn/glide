using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Glide.Windows;

static class Preferences
{
    static readonly string Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Glide");
    static readonly string KeyPath = Path.Combine(Folder, "gemini.key");
    static readonly string SettingsPath = Path.Combine(Folder, "settings.json");

    public static string? ApiKey
    {
        get
        {
            try
            {
                if (!File.Exists(KeyPath)) return null;
                var protectedBytes = File.ReadAllBytes(KeyPath);
                var plain = ProtectedData.Unprotect(protectedBytes, null, DataProtectionScope.CurrentUser);
                var key = Encoding.UTF8.GetString(plain).Trim();
                return key.Length == 0 ? null : key;
            }
            catch
            {
                return null;
            }
        }
    }

    public static bool SpeaksReplies
    {
        get => Load().SpeaksReplies;
        set
        {
            var settings = Load();
            settings.SpeaksReplies = value;
            Save(settings);
        }
    }

    public static void SaveApiKey(string key)
    {
        Directory.CreateDirectory(Folder);
        var protectedBytes = ProtectedData.Protect(Encoding.UTF8.GetBytes(key.Trim()), null, DataProtectionScope.CurrentUser);
        File.WriteAllBytes(KeyPath, protectedBytes);
    }

    static Settings Load()
    {
        try
        {
            if (!File.Exists(SettingsPath)) return new Settings();
            return JsonSerializer.Deserialize<Settings>(File.ReadAllText(SettingsPath)) ?? new Settings();
        }
        catch
        {
            return new Settings();
        }
    }

    static void Save(Settings settings)
    {
        Directory.CreateDirectory(Folder);
        File.WriteAllText(SettingsPath, JsonSerializer.Serialize(settings));
    }

    sealed class Settings
    {
        public bool SpeaksReplies { get; set; } = true;
    }
}
