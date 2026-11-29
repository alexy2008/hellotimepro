// ============================================================
// 本机设置：导航是否收起、托盘图标、明暗。
// 非打包应用没有包标识，用不了 ApplicationData.LocalSettings，存到 %LOCALAPPDATA%\HelloTime Pro\prefs.json。
// ============================================================

using System.Text.Json;

namespace HelloTimePro.Services;

public sealed class Prefs
{
    public bool PaneOpen { get; set; } = true;
    public bool ShowTray { get; set; } = true;
    /// system / light / dark
    public string Appearance { get; set; } = "system";

    public static string Dir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "HelloTime Pro");
    private static string File => Path.Combine(Dir, "prefs.json");

    public static Prefs Load()
    {
        try { return JsonSerializer.Deserialize<Prefs>(System.IO.File.ReadAllText(File)) ?? new(); }
        catch { return new(); }
    }

    public void Save()
    {
        try
        {
            Directory.CreateDirectory(Dir);
            System.IO.File.WriteAllText(File, JsonSerializer.Serialize(this));
        }
        catch { }
    }
}
