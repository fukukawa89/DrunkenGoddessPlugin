using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Text;
using System.Text.Json;
using System.Windows.Data;
using System.Windows.Markup;
using System.Windows.Media;

namespace DrunkenGoddessPanel;

public sealed class LanguageOption : INotifyPropertyChanged
{
    private string _displayName;

    public string Code { get; }
    public string DisplayName
    {
        get => _displayName;
        set
        {
            if (_displayName != value)
            {
                _displayName = value;
                PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(DisplayName)));
            }
        }
    }

    public LanguageOption(string code, string displayName)
    {
        Code = code;
        _displayName = displayName;
    }

    public event PropertyChangedEventHandler? PropertyChanged;
    public override string ToString() => DisplayName;
}

public sealed class LocalizationManager : INotifyPropertyChanged
{
    public const string AutoCode = "auto";

    // Exact 15 languages supported by PUKEY GODDESS SHOT TRICK
    // (Matches /Script/Bacchus.Default__BCS_DeveloperSettings_UserSettings.SupportedLanguages)
    public static readonly (string Code, string NativeName)[] SupportedLanguages =
    {
        ("en",      "English"),
        ("ja",      "日本語"),
        ("zh-Hans", "简体中文"),
        ("zh-Hant", "繁體中文"),
        ("ko",      "한국어"),
        ("ru",      "Русский"),
        ("fr",      "Français"),
        ("de",      "Deutsch"),
        ("es-ES",   "Español (España)"),
        ("es-419",  "Español (Latinoamérica)"),
        ("it",      "Italiano"),
        ("pt-BR",   "Português (Brasil)"),
        ("pl",      "Polski"),
        ("tr",      "Türkçe"),
        ("th",      "ไทย"),
    };

    private static readonly HashSet<string> SupportedSet =
        new(SupportedLanguages.Select(x => x.Code), StringComparer.OrdinalIgnoreCase);

    public static LocalizationManager Instance { get; } = new();

    private readonly Dictionary<string, Dictionary<string, string>> _cache = new(StringComparer.OrdinalIgnoreCase);
    private Dictionary<string, string> _fallbackEn = new();
    private Dictionary<string, string> _activeDict = new();

    private string _selectionMode = AutoCode; // "auto" or one of the 15 culture codes
    private string _lastGameCulture = "";
    private string _currentCulture = "en";
    private readonly string _settingsFile;

    public ObservableCollection<LanguageOption> LanguageOptions { get; } = new();

    public event PropertyChangedEventHandler? PropertyChanged;
    public event Action<string>? LanguageChanged;

    public string SelectionMode => _selectionMode;
    public string CurrentCulture => _currentCulture;

    public string this[string key]
    {
        get
        {
            if (key.StartsWith("title:", StringComparison.Ordinal))
                return CleanSectionTitle(Get(key[6..]));
            if (key.StartsWith("label:", StringComparison.Ordinal))
                return TrimTrailingColon(Get(key[6..]));
            return Get(key);
        }
    }

    public static string CleanSectionTitle(string text)
    {
        if (string.IsNullOrEmpty(text)) return text;
        int i = 0;
        while (i < text.Length && ((text[i] >= '\u2460' && text[i] <= '\u2473') || char.IsWhiteSpace(text[i])))
            i++;
        return i > 0 ? text[i..].TrimStart() : text;
    }

    public static string TrimTrailingColon(string text)
    {
        if (string.IsNullOrEmpty(text)) return text;
        return text.TrimEnd(' ', ':', '：');
    }

    public FontFamily PreferredFontFamily => _currentCulture switch
    {
        "th"      => new FontFamily("Leelawadee UI, Segoe UI, Microsoft YaHei UI"),
        "ko"      => new FontFamily("Malgun Gothic, Segoe UI, Microsoft YaHei UI"),
        "ja"      => new FontFamily("Yu Gothic UI, Meiryo UI, Segoe UI, Microsoft YaHei UI"),
        "zh-Hant" => new FontFamily("Microsoft JhengHei UI, Segoe UI, Microsoft YaHei UI"),
        "zh-Hans" => new FontFamily("Microsoft YaHei UI, Segoe UI"),
        _         => new FontFamily("Segoe UI, Microsoft YaHei UI, Yu Gothic UI, Malgun Gothic, Leelawadee UI"),
    };

    private LocalizationManager()
    {
        string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        _settingsFile = Path.Combine(localAppData, "DrunkenGoddessPanel", "settings.json");

        _fallbackEn = LoadCultureDictionary("en");
        _cache["en"] = _fallbackEn;

        LanguageOptions.Add(new LanguageOption(AutoCode, "Auto (Game)"));
        foreach (var (code, nativeName) in SupportedLanguages)
        {
            LanguageOptions.Add(new LanguageOption(code, nativeName));
        }

        string savedMode = LoadSavedLanguageMode();
        _selectionMode = savedMode;

        string initialCulture = _selectionMode == AutoCode
            ? NormalizeCulture(CultureInfo.CurrentUICulture.Name)
            : NormalizeCulture(_selectionMode);

        ApplyCulture(initialCulture, notify: false);
        UpdateAutoOptionLabel();
    }

    public string Get(string key)
    {
        if (string.IsNullOrEmpty(key)) return "";
        if (_activeDict.TryGetValue(key, out var val) && !string.IsNullOrEmpty(val))
            return val;
        if (_fallbackEn.TryGetValue(key, out var enVal) && !string.IsNullOrEmpty(enVal))
            return enVal;
        return key;
    }

    public string Format(string key, params object?[] args)
    {
        string template = Get(key);
        if (args == null || args.Length == 0) return template;
        try
        {
            return string.Format(CultureInfo.InvariantCulture, template, args);
        }
        catch (FormatException)
        {
            return template;
        }
    }

    public void SetSelectionMode(string mode, bool persist = true)
    {
        string normalizedMode = string.Equals(mode, AutoCode, StringComparison.OrdinalIgnoreCase)
            ? AutoCode
            : NormalizeCulture(mode);

        _selectionMode = normalizedMode;
        if (persist) SaveLanguageMode(_selectionMode);

        string targetCulture = _selectionMode == AutoCode
            ? (!string.IsNullOrWhiteSpace(_lastGameCulture)
                ? NormalizeCulture(_lastGameCulture)
                : NormalizeCulture(CultureInfo.CurrentUICulture.Name))
            : _selectionMode;

        ApplyCulture(targetCulture, notify: true);
    }

    public void SyncGameCulture(string? gameCulture)
    {
        if (string.IsNullOrWhiteSpace(gameCulture)) return;
        string normalized = NormalizeCulture(gameCulture);
        if (string.Equals(_lastGameCulture, normalized, StringComparison.OrdinalIgnoreCase))
            return;

        _lastGameCulture = normalized;
        if (_selectionMode == AutoCode)
        {
            ApplyCulture(normalized, notify: true);
        }
    }

    public static string NormalizeCulture(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "en";
        string s = raw.Trim().Replace('_', '-');

        // Exact match against the 15 supported codes
        foreach (var (code, _) in SupportedLanguages)
        {
            if (string.Equals(code, s, StringComparison.OrdinalIgnoreCase))
                return code;
        }

        string low = s.ToLowerInvariant();

        // Steam language names or common aliases
        switch (low)
        {
            case "english": return "en";
            case "japanese": return "ja";
            case "schinese": return "zh-Hans";
            case "tchinese": return "zh-Hant";
            case "koreana":
            case "korean": return "ko";
            case "russian": return "ru";
            case "french": return "fr";
            case "german": return "de";
            case "spanish": return "es-ES";
            case "latam": return "es-419";
            case "italian": return "it";
            case "brazilian":
            case "portuguese": return "pt-BR";
            case "polish": return "pl";
            case "turkish": return "tr";
            case "thai": return "th";
        }

        // Chinese script/region disambiguation
        if (low.StartsWith("zh"))
        {
            if (low.Contains("hant") || low.Contains("-tw") || low.Contains("-hk") || low.Contains("-mo") || low.Contains("cht"))
                return "zh-Hant";
            return "zh-Hans";
        }

        // Spanish Spain vs Latin America disambiguation
        if (low.StartsWith("es"))
        {
            if (low == "es" || low.StartsWith("es-es"))
                return "es-ES";
            return "es-419";
        }

        // Portuguese -> pt-BR
        if (low.StartsWith("pt")) return "pt-BR";

        // Match primary language subtag (en-US -> en, ja-JP -> ja, ko-KR -> ko, etc.)
        int dash = low.IndexOf('-');
        string primary = dash > 0 ? low[..dash] : low;
        if (SupportedSet.Contains(primary))
        {
            return SupportedLanguages.First(x => string.Equals(x.Code, primary, StringComparison.OrdinalIgnoreCase)).Code;
        }

        return "en";
    }

    private void ApplyCulture(string culture, bool notify)
    {
        string target = NormalizeCulture(culture);
        if (string.Equals(_currentCulture, target, StringComparison.OrdinalIgnoreCase) && _activeDict.Count > 0)
        {
            UpdateAutoOptionLabel();
            return;
        }

        if (!_cache.TryGetValue(target, out var dict))
        {
            dict = LoadCultureDictionary(target);
            _cache[target] = dict;
        }

        _currentCulture = target;
        _activeDict = dict;
        UpdateAutoOptionLabel();

        if (notify)
        {
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(Binding.IndexerName));
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(CurrentCulture)));
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(PreferredFontFamily)));
            LanguageChanged?.Invoke(_currentCulture);
        }
    }

    private void UpdateAutoOptionLabel()
    {
        if (LanguageOptions.Count > 0 && LanguageOptions[0].Code == AutoCode)
        {
            LanguageOptions[0].DisplayName = Get("lang_auto_label");
        }
    }

    private Dictionary<string, string> LoadCultureDictionary(string culture)
    {
        // 1. Optional external override next to the panel exe: panel/locales/<culture>.json
        try
        {
            string externalPath = Path.Combine(AppContext.BaseDirectory, "locales", $"{culture}.json");
            if (File.Exists(externalPath))
            {
                string raw = File.ReadAllText(externalPath, Encoding.UTF8);
                var parsed = JsonSerializer.Deserialize<Dictionary<string, string>>(raw);
                if (parsed != null && parsed.Count > 0) return parsed;
            }
        }
        catch { }

        // 2. Embedded resource built into DrunkenGoddessPanel.dll
        try
        {
            var asm = Assembly.GetExecutingAssembly();
            string suffix = $".Locales.{culture}.json";
            string? resName = asm.GetManifestResourceNames()
                .FirstOrDefault(n => n.EndsWith(suffix, StringComparison.OrdinalIgnoreCase));
            if (resName != null)
            {
                using var stream = asm.GetManifestResourceStream(resName);
                if (stream != null)
                {
                    using var reader = new StreamReader(stream, Encoding.UTF8);
                    string raw = reader.ReadToEnd();
                    var parsed = JsonSerializer.Deserialize<Dictionary<string, string>>(raw);
                    if (parsed != null && parsed.Count > 0) return parsed;
                }
            }
        }
        catch { }

        return _fallbackEn.Count > 0 ? new Dictionary<string, string>(_fallbackEn) : new Dictionary<string, string>();
    }

    private string LoadSavedLanguageMode()
    {
        try
        {
            if (File.Exists(_settingsFile))
            {
                string raw = File.ReadAllText(_settingsFile, Encoding.UTF8);
                var doc = JsonSerializer.Deserialize<Dictionary<string, string>>(raw);
                if (doc != null && doc.TryGetValue("language", out var saved) && !string.IsNullOrWhiteSpace(saved))
                {
                    if (string.Equals(saved, AutoCode, StringComparison.OrdinalIgnoreCase))
                        return AutoCode;
                    return NormalizeCulture(saved);
                }
            }
        }
        catch { }
        return AutoCode;
    }

    private void SaveLanguageMode(string mode)
    {
        try
        {
            string? dir = Path.GetDirectoryName(_settingsFile);
            if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
            var payload = new Dictionary<string, string> { ["language"] = mode };
            string json = JsonSerializer.Serialize(payload, new JsonSerializerOptions { WriteIndented = true });
            File.WriteAllText(_settingsFile, json, new UTF8Encoding(false));
        }
        catch { }
    }
}

[MarkupExtensionReturnType(typeof(object))]
public sealed class LocExtension : MarkupExtension
{
    public string Key { get; set; } = "";
    public bool CleanTitle { get; set; }
    public bool TrimColon { get; set; }

    public LocExtension() { }
    public LocExtension(string key) => Key = key;

    public override object ProvideValue(IServiceProvider serviceProvider)
    {
        string pathKey = CleanTitle ? $"title:{Key}" : (TrimColon ? $"label:{Key}" : Key);
        var binding = new Binding($"[{pathKey}]")
        {
            Source = LocalizationManager.Instance,
            Mode = BindingMode.OneWay
        };
        return binding.ProvideValue(serviceProvider);
    }
}
