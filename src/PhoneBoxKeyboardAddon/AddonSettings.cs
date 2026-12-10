using System.Text.Json;

namespace PhoneBoxKeyboardAddon;

internal sealed class AddonSettings
{
    public int SchemaVersion { get; set; } = 4;
    public string UiLanguage { get; set; } = "pt-BR";
    public bool ShortcutsEnabled { get; set; } = true;
    public bool StartWithWindows { get; set; }
    public bool ShowTrayIcon { get; set; }
    public string PhoneBoxUrl { get; set; } = "http://127.0.0.1:8765";
    public int NavigationStartPage { get; set; } = 1;
    public List<HotkeyBinding> Bindings { get; set; } = CreatePageDefaults();
    public NavigationHotkey NextPage { get; set; } = CreateNextDefault();
    public NavigationHotkey PreviousPage { get; set; } = CreatePreviousDefault();

    internal static List<HotkeyBinding> CreatePageDefaults() => Enumerable.Range(1, 7)
        .Select(page => new HotkeyBinding
        {
            Page = page,
            Enabled = true,
            Modifiers = ["Ctrl"],
            Key = $"Num{page}"
        }).ToList();

    internal static NavigationHotkey CreateNextDefault() => new()
    {
        Enabled = true,
        Modifiers = ["Ctrl"],
        Key = "NumAdd"
    };

    internal static NavigationHotkey CreatePreviousDefault() => new()
    {
        Enabled = true,
        Modifiers = ["Ctrl"],
        Key = "NumSubtract"
    };

    internal static AddonSettings CreateDefault() => new();

    internal AddonSettings DeepClone() => JsonSerializer.Deserialize<AddonSettings>(
        JsonSerializer.Serialize(this, JsonOptions), JsonOptions) ?? CreateDefault();

    internal static JsonSerializerOptions JsonOptions { get; } = new(JsonSerializerDefaults.Web)
    {
        WriteIndented = true,
        PropertyNameCaseInsensitive = true
    };
}

internal sealed class HotkeyBinding
{
    internal PhoneBoxPage? Resolve(IReadOnlyList<PhoneBoxPage> pages) => PageId is null
        ? pages.FirstOrDefault(p => p.Position == Page)
        : pages.FirstOrDefault(p => p.Id == PageId);

    public string? PageId { get; set; }
    public int Page { get; set; }
    public bool Enabled { get; set; } = true;
    public List<string> Modifiers { get; set; } = ["Ctrl"];
    public string Key { get; set; } = "Num1";
}

internal sealed class NavigationHotkey
{
    public bool Enabled { get; set; } = true;
    public List<string> Modifiers { get; set; } = ["Ctrl"];
    public string Key { get; set; } = "NumAdd";
}

internal sealed class ConfigStore(string? settingsPath = null)
{
    private readonly object _sync = new();

    private readonly string _settingsPath = settingsPath ?? AddonPaths.SettingsFile;

    internal AddonSettings Load()
    {
        lock (_sync)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_settingsPath)!);
            string json;
            try
            {
                json = File.ReadAllText(_settingsPath);
            }
            catch (FileNotFoundException)
            {
                var defaults = AddonSettings.CreateDefault();
                SaveUnsafe(defaults);
                return defaults;
            }

            AddonSettings settings;
            try
            {
                settings = JsonSerializer.Deserialize<AddonSettings>(json, AddonSettings.JsonOptions)
                    ?? throw new JsonException("Configuração vazia.");
            }
            catch (JsonException ex)
            {
                var backup = _settingsPath + ".corrupt-" + Guid.NewGuid().ToString("N");
                File.Copy(_settingsPath, backup);
                AddonLog.Error("JSON inválido. Cópia preservada em " + backup, ex);
                var defaults = AddonSettings.CreateDefault();
                SaveUnsafe(defaults);
                return defaults;
            }

            var original = JsonSerializer.Serialize(settings, AddonSettings.JsonOptions);
            Normalize(settings);
            if (original != JsonSerializer.Serialize(settings, AddonSettings.JsonOptions))
                SaveUnsafe(settings);
            return settings;
        }
    }

    internal void Save(AddonSettings settings)
    {
        lock (_sync)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_settingsPath)!);
            Normalize(settings);
            SaveUnsafe(settings);
        }
    }

    private void SaveUnsafe(AddonSettings settings)
    {
        var temp = _settingsPath + ".tmp";
        var json = JsonSerializer.Serialize(settings, AddonSettings.JsonOptions);
        File.WriteAllText(temp, json, new System.Text.UTF8Encoding(false));
        File.Move(temp, _settingsPath, overwrite: true);
    }

    internal static void Normalize(AddonSettings settings)
    {
        settings.SchemaVersion = 4;
        settings.UiLanguage = string.Equals(settings.UiLanguage, "en", StringComparison.OrdinalIgnoreCase) ? "en" : "pt-BR";
        settings.PhoneBoxUrl = SettingsValidator.TryNormalizePhoneBoxUrl(settings.PhoneBoxUrl, out var normalizedUrl, out _)
            ? normalizedUrl
            : "http://127.0.0.1:8765";
        settings.NavigationStartPage = Math.Clamp(settings.NavigationStartPage, 1, 500);
        settings.Bindings ??= [];
        settings.Bindings.RemoveAll(binding => binding is null || binding.Page < 1);
        foreach (var binding in settings.Bindings)
            NormalizeHotkey(binding);

        settings.NextPage ??= AddonSettings.CreateNextDefault();
        settings.PreviousPage ??= AddonSettings.CreatePreviousDefault();
        NormalizeHotkey(settings.NextPage);
        NormalizeHotkey(settings.PreviousPage);
    }

    private static void NormalizeHotkey(HotkeyBinding binding)
    {
        binding.Key ??= "";
        binding.Modifiers = (binding.Modifiers ?? [])
            .Where(m => HotkeyCatalog.ValidModifiers.Contains(m, StringComparer.OrdinalIgnoreCase))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();
    }

    private static void NormalizeHotkey(NavigationHotkey binding)
    {
        binding.Key ??= "";
        binding.Modifiers = (binding.Modifiers ?? [])
            .Where(m => HotkeyCatalog.ValidModifiers.Contains(m, StringComparer.OrdinalIgnoreCase))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();
    }
}
