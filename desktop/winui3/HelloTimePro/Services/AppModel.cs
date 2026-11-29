// ============================================================
// 应用级状态（单例）：API 客户端与各状态、导航（菜单 + 详情页栈）、需要登录的拦截、轻提示、导出预填。
// 菜单、快捷键、跳转列表、托盘都经由 AppModel.Shared 进来。对照 swiftui 的 AppModel.swift。
// ============================================================

using CommunityToolkit.Mvvm.ComponentModel;
using HelloTime.Core;
using Windows.ApplicationModel.DataTransfer;

namespace HelloTimePro.Services;

public enum Section { Home, Plaza, Create, Open, About, Mine, Favs, Settings }

public static class SectionInfo
{
    public static string Title(this Section s) => s switch
    {
        Section.Home => "首页",
        Section.Plaza => "胶囊广场",
        Section.Create => "写一枚",
        Section.Open => "开启胶囊",
        Section.About => "关于",
        Section.Mine => "我创建的",
        Section.Favs => "我收藏的",
        _ => "账号设置",
    };

    public static bool NeedsLogin(this Section s) => s is Section.Create or Section.Mine or Section.Favs or Section.Settings;
}

public sealed partial class AppModel : ObservableObject
{
    public static AppModel Shared { get; private set; } = null!;

    public ApiClient Api { get; }
    public Session Session { get; }
    public PlazaStore Plaza { get; }
    public HealthMonitor Health { get; }
    public CreateModel Draft { get; }
    public MyStatsStore MyStats { get; }
    public string TokenStorage { get; }
    public Prefs Prefs { get; } = Prefs.Load();

    /// 当前菜单项
    [ObservableProperty] private Section _section = Section.Home;
    /// 当前打开的详情页（导出预填用）
    public string? ViewingCode { get; set; }
    /// 刚封存的回执（导出预填用）
    public string? LastReceiptCode { get; set; }
    /// 托盘里的「即将开启」（我创建的 · 我收藏的）
    [ObservableProperty] private IReadOnlyList<CapsuleListItem> _upcoming = [];

    private static MainWindow W => App.Main!;

    private AppModel()
    {
        var env = Environment.GetEnvironmentVariable("HELLO_API_BASE");
        var baseUrl = Uri.TryCreate(env, UriKind.Absolute, out var u) ? u : new Uri("http://127.0.0.1:9080");
        var (store, label) = VaultTokenStore.Preferred();
        TokenStorage = label;
        Api = new ApiClient(baseUrl, store);
        Session = new Session(Api, store);
        Plaza = new PlazaStore(Api);
        Health = new HealthMonitor(Api);
        Draft = new CreateModel(Api);
        MyStats = new MyStatsStore(Api);

        Session.UserChanged += async (old, now) =>
        {
            if (old is not null) Draft.Reset();   // 草稿属于写它的人
            MyStats.Clear();
            await Plaza.RefreshAll();              // favoritedByMe 随登录态变
            if (now is null && Section.NeedsLogin()) Go(Section.Home);
            await RefreshUpcoming();
        };
    }

    public static void Create() => Shared = new AppModel();

    // ---------- 导航 ----------

    public void Go(Section s)
    {
        if (s.NeedsLogin() && !Session.IsLoggedIn)
        {
            if (s == Section.Create)
                _ = Dialogs.LoginPrompt("登录后才能写胶囊", "胶囊会存在你的账号下：之后在「我的」里随时能找到它、复制胶囊码，或者删除它。", Section.Create);
            else
                _ = Dialogs.Login(s);
            return;
        }
        Section = s;
        W.ShowSection(s);
    }

    public void OpenCapsule(string code, bool play = false) => W.PushDetail(code, play);

    public void RequestExport() => _ = Dialogs.Export();

    public void Say(string text) => W.Toast(text);

    public void Copy(string code)
    {
        var p = new DataPackage();
        p.SetText(code);
        Clipboard.SetContent(p);
        Say($"已复制胶囊码 {code}");
    }

    /// 写信页有未封存的内容（导出会离开写信页）
    public bool DraftWouldBeLost => Section == Section.Create && ViewingCode is null;

    // ---------- 本机设置 ----------

    public void SetPaneOpen(bool open) { Prefs.PaneOpen = open; Prefs.Save(); }

    public void SetShowTray(bool on)
    {
        Prefs.ShowTray = on;
        Prefs.Save();
        TrayService.Apply();
    }

    public void ToggleAppearance()
    {
        Prefs.Appearance = W.IsDark ? "light" : "dark";
        Prefs.Save();
        W.ApplyAppearance();
    }

    // ---------- 托盘里的「即将开启」 ----------

    public async Task RefreshUpcoming()
    {
        if (!Session.IsLoggedIn) { Upcoming = []; return; }
        static async Task<IReadOnlyList<CapsuleListItem>> Try(Task<PaginatedCapsules> t)
        {
            try { return (await t).Items; } catch { return []; }
        }
        var mine = Try(Api.MyCapsules(1, 20));
        var favs = Try(Api.MyFavorites(1, 20));
        var all = (await mine).Concat(await favs);
        var seen = new HashSet<string>();
        Upcoming = all.Where(c => !c.IsOpened && c.OpenAt > DateTimeOffset.Now && seen.Add(c.Id))
            .OrderBy(c => c.OpenAt).Take(4).ToList();
    }
}
