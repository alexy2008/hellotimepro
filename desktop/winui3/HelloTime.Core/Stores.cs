// ============================================================
// 状态层（CommunityToolkit.Mvvm 的 ObservableObject）：对照 react-ts 的 zustand stores 与 hooks、
// swiftui 的 Stores.swift。
// - Session      ← stores/auth.ts
// - PlazaStore   ← stores/plaza.ts + hooks/usePlazaHome.ts
// - MyListStore  ← hooks/useAccount.tsx 的 useMyList（加载更多、从实际条数续页）
// - CapsuleLoader← hooks/useCapsule.ts（倒数归零后等服务端确认开启）
// - HealthMonitor← components/shared.tsx 的 useHealth
// 这些类都在 UI 线程上使用：界面在 UI 线程 await 它们，续体回到 UI 线程，属性变化直接驱动绑定。
// 「序号」(seq) 防止旧请求晚到覆盖新结果（与 Web 版同一招）。
// ============================================================

using CommunityToolkit.Mvvm.ComponentModel;

namespace HelloTime.Core;

// ---------- 登录态 ----------

public sealed partial class Session : ObservableObject
{
    public ApiClient Api { get; }
    private readonly SynchronizationContext? _ui;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsLoggedIn))]
    private User? _user;

    /// 用户换了（登录 / 登出 / 失效）：(旧, 新)。草稿清空、刷新广场等挂在这里
    public event Action<User?, User?>? UserChanged;

    public Session(ApiClient api, ITokenStore store)
    {
        Api = api;
        _ui = SynchronizationContext.Current;
        _user = store.Load()?.User;
        api.OnAuthLost = () =>
        {
            if (_ui is null) SetUser(null); else _ui.Post(_ => SetUser(null), null);
            return Task.CompletedTask;
        };
    }

    public bool IsLoggedIn => User is not null;

    private void SetUser(User? u)
    {
        var old = User;
        User = u;
        if (old?.Id != u?.Id) UserChanged?.Invoke(old, u);
    }

    public async Task Login(string email, string password)
    {
        var t = await Api.Login(email, password);
        Api.Adopt(t);
        SetUser(t.User);
    }

    public async Task Register(string email, string password, string nickname, string avatarId)
    {
        var t = await Api.Register(email, password, nickname, avatarId);
        Api.Adopt(t);
        SetUser(t.User);
    }

    public async Task Logout(bool callServer = true)
    {
        var rt = Api.CurrentRefreshToken;
        Api.Forget();
        SetUser(null);
        if (callServer) await Api.Logout(rt);
    }

    /// 改完资料后取最新的自己
    public async Task RefreshMe()
    {
        try
        {
            var u = await Api.Me();
            Api.RememberUser(u);
            SetUser(u);
        }
        catch (Exception) { }
    }
}

// ---------- 广场 ----------

public sealed partial class PlazaStore(ApiClient api) : ObservableObject
{
    public const int PageSize = 9;

    [ObservableProperty] private PlazaSort _sort = PlazaSort.New;
    [ObservableProperty] private PlazaFilter _filter = PlazaFilter.All;
    [ObservableProperty] private string _q = "";
    [ObservableProperty] private int _page = 1;

    [ObservableProperty] private IReadOnlyList<CapsuleListItem> _items = [];
    [ObservableProperty] private Pagination? _pagination;
    [ObservableProperty] private bool _loading;
    [ObservableProperty] private string? _error;
    /// 筛选标签上的数量（随搜索词变化）
    [ObservableProperty] private PlazaCounts? _counts;
    /// 首页概览（不带 q）
    [ObservableProperty] private PlazaStats? _overview;
    /// 「广场上最受期待的一枚」：最热的未开启胶囊
    [ObservableProperty] private CapsuleListItem? _featured;
    /// 首页「广场上的新胶囊」：最新 3 枚
    [ObservableProperty] private IReadOnlyList<CapsuleListItem> _latest = [];

    private int _listSeq, _countSeq;

    public void SetSort(PlazaSort s) { if (s == Sort) return; Sort = s; Page = 1; _ = Fetch(); }
    public void SetFilter(PlazaFilter f) { if (f == Filter) return; Filter = f; Page = 1; _ = Fetch(); }
    public void SetQ(string text)
    {
        if (text == Q) return;
        Q = text; Page = 1;
        _ = Fetch();
        _ = FetchCounts();
    }
    public void SetPage(int p) { Page = p; _ = Fetch(); }

    /// 热度榜前三（只在最热、第一页、没有搜索词时标出）
    public int Rank(int index) => Sort == PlazaSort.Hot && Page == 1 && string.IsNullOrWhiteSpace(Q) && index < 3 ? index + 1 : 0;

    public async Task Fetch()
    {
        var my = ++_listSeq;
        Loading = true;
        Error = null;
        var text = Q.Trim();
        try
        {
            var r = await api.Plaza(Sort, Filter, text.Length == 0 ? null : text, Page, PageSize);
            if (my != _listSeq) return;
            Items = r.Items;
            Pagination = r.Pagination;
            Loading = false;
        }
        catch (Exception e)
        {
            if (my != _listSeq) return;
            Loading = false;
            Error = ApiError.MessageOf(e, "加载失败");
        }
    }

    private async Task FetchCounts()
    {
        var my = ++_countSeq;
        var text = Q.Trim();
        try
        {
            var s = await api.PlazaStats(text.Length == 0 ? null : text);
            if (my == _countSeq) Counts = s.Counts;
        }
        catch (Exception) { }
    }

    private static async Task<T?> Try<T>(Task<T> t) where T : class
    {
        try { return await t; } catch (Exception) { return null; }
    }

    /// 进入页面、登录态变化、有胶囊到点时：列表、数量、概览、精选、最新一起刷新
    public async Task RefreshAll()
    {
        var a = Fetch();
        var b = FetchCounts();
        var c = Try(api.PlazaStats());
        var d = Try(api.Plaza(PlazaSort.Hot, PlazaFilter.Unopened, null, 1, 1));
        var e = Try(api.Plaza(PlazaSort.New, PlazaFilter.All, null, 1, 3));
        await Task.WhenAll(a, b);
        if (await c is { } s) Overview = s;
        if (await d is { } f) Featured = f.Items.FirstOrDefault();
        if (await e is { } l) Latest = l.Items;
    }

    /// 页面上有胶囊过了开启时刻（卡片当场「启封」）
    public bool HasDue(DateTimeOffset now) =>
        Items.Concat(Latest).Concat(Featured is null ? [] : [Featured]).Any(c => !c.IsOpened && c.OpenAt <= now);

    public void PatchFavorited(string id, bool favorited, int count)
    {
        CapsuleListItem P(CapsuleListItem it) => it.Id == id ? it with { FavoritedByMe = favorited, FavoriteCount = count } : it;
        if (Items.Any(i => i.Id == id)) Items = Items.Select(P).ToList();
        if (Latest.Any(i => i.Id == id)) Latest = Latest.Select(P).ToList();
        if (Featured?.Id == id) Featured = P(Featured);
    }
}

// ---------- 我创建的 / 我收藏的 ----------

public enum MyListKind { Created, Favorites }

public sealed partial class MyListStore(MyListKind kind, ApiClient api) : ObservableObject
{
    public const int PageSize = 20;
    public MyListKind Kind { get; } = kind;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasMore))]
    private IReadOnlyList<CapsuleListItem>? _items;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasMore))]
    private int _total;

    [ObservableProperty] private bool _failed;
    [ObservableProperty] private bool _moreBusy;
    private int _seq;

    public bool HasMore => (Items?.Count ?? 0) < Total;

    private Task<PaginatedCapsules> FetchPage(int n) =>
        Kind == MyListKind.Created ? api.MyCapsules(n, PageSize) : api.MyFavorites(n, PageSize);

    public async Task Load()
    {
        var my = ++_seq;
        try
        {
            var r = await FetchPage(1);
            if (my != _seq) return;
            Items = r.Items;
            Total = r.Pagination.Total;
            Failed = false;
        }
        catch (Exception)
        {
            if (my == _seq) Failed = true;
        }
    }

    /// 下一页从已显示的条数推算：删掉几条后，边界页会重读，补上前移的记录（去重）
    public int NextPage() => (Items?.Count ?? 0) / PageSize + 1;

    public async Task LoadMore()
    {
        if (MoreBusy) return;
        var my = _seq;
        MoreBusy = true;
        try
        {
            var r = await FetchPage(NextPage());
            if (my != _seq) return;
            var have = (Items ?? []).Select(i => i.Id).ToHashSet();
            Items = [.. Items ?? [], .. r.Items.Where(i => !have.Contains(i.Id))];
            Total = r.Pagination.Total;
        }
        catch (Exception) { }
        finally
        {
            if (my == _seq) MoreBusy = false;
        }
    }

    /// 本地拿掉一条（删除成功 / 取消收藏后）
    public void Drop(string id)
    {
        _seq++;
        MoreBusy = false;
        Items = (Items ?? []).Where(i => i.Id != id).ToList();
        Total = Math.Max(0, Total - 1);
        // 当前页删空但后面还有：重新载入
        if (Items.Count == 0 && Total > 0) _ = Load();
    }

    public async Task Delete(CapsuleListItem c) { await api.DeleteMine(c.Id); Drop(c.Id); }
    public async Task Unfavorite(CapsuleListItem c) { await api.Unfavorite(c.Id); Drop(c.Id); }
}

// ---------- 「我的」页头统计 ----------

public sealed partial class MyStatsStore(ApiClient api) : ObservableObject
{
    [ObservableProperty] private MyStats? _stats;
    public async Task Refresh() { try { Stats = await api.MyStats(); } catch (Exception) { } }
    public void Clear() => Stats = null;
}

// ---------- 单枚胶囊 ----------

public enum LoadStatus { Loading, Ok, Missing, Error }

public sealed partial class CapsuleLoader(string code, ApiClient api) : ObservableObject
{
    public string Code { get; } = code;
    [ObservableProperty] private CapsuleDetail? _capsule;
    [ObservableProperty] private LoadStatus _status = LoadStatus.Loading;
    private int _gen;

    public async Task Load()
    {
        var my = ++_gen;
        try
        {
            var d = await api.Capsule(Code);
            if (my != _gen) return;
            Capsule = d;
            Status = LoadStatus.Ok;
        }
        catch (Exception e)
        {
            if (my != _gen) return;
            Status = e is ApiError { IsNotFound: true } ? LoadStatus.Missing : LoadStatus.Error;
        }
    }

    public void Set(CapsuleDetail c) => Capsule = c;

    /// 倒数归零后取正文：以服务端 isOpened 为准，本机时钟快几秒时隔 1s、2s…最多 5s 再问；
    /// 取消（离开页面）或 404（已被删除）时返回 null
    public async Task<CapsuleDetail?> AwaitOpened(CancellationToken ct, Func<int, TimeSpan>? backoff = null)
    {
        backoff ??= i => TimeSpan.FromSeconds(Math.Min(i, 5));
        int i = 0;
        while (!ct.IsCancellationRequested)
        {
            try
            {
                var d = await api.Capsule(Code);
                if (ct.IsCancellationRequested) return null;
                if (d.IsOpened) { Capsule = d; return d; }
            }
            catch (ApiError e) when (e.IsNotFound)
            {
                Status = LoadStatus.Missing;
                return null;
            }
            catch (Exception) { }
            i++;
            try { await Task.Delay(backoff(i), ct); } catch (TaskCanceledException) { return null; }
        }
        return null;
    }
}

// ---------- 后端连接 ----------

public sealed partial class HealthMonitor(ApiClient api) : ObservableObject
{
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(BackendName))]
    private HealthData? _health;

    /// null = 还没探过
    [ObservableProperty] private bool? _online;

    public async Task Check()
    {
        try
        {
            Health = await api.Health();
            Online = true;
        }
        catch (Exception)
        {
            Online = false;
        }
    }

    /// 后端名：stack 里 role=framework 的那一项
    public string? BackendName =>
        Health?.Stack.Items.FirstOrDefault(i => i.Role == "framework")?.Name ?? Health?.Stack.Items.FirstOrDefault()?.Name;
}
