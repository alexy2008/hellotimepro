// ============================================================
// API 客户端：拼 URL、解信封、带令牌、401 时单飞刷新并重放。
// 对照 frontends/react-ts/src/api/client.ts 与 swiftui 的 APIClient（actor）：
// - React 用模块级 `refreshing: Promise | null`；这里用一把锁守着一个共享的 Task<string?>，
//   并发的多个 401 都 await 同一个刷新任务，只打一次 /auth/refresh。
// - access token 只在内存；refresh token 与用户信息交给 ITokenStore（app 里是 Windows 凭据保险箱）。
// - 内部 await 一律 ConfigureAwait(false)：客户端不碰界面，调用方（状态层）在 UI 线程上 await 即可。
// ============================================================

using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;

namespace HelloTime.Core;

public sealed class ApiClient
{
    public Uri BaseUrl { get; }
    private readonly HttpClient _http;
    private readonly ITokenStore _store;
    private readonly object _gate = new();

    private string? _accessToken;
    private string? _refreshToken;
    private Task<string?>? _refreshTask;

    /// 刷新失败（refresh token 失效）时通知上层清掉登录态
    public Func<Task>? OnAuthLost { get; set; }

    /// 实际发出的 /auth/refresh 次数（单测用来验证单飞）
    public int RefreshCalls { get; private set; }

    public ApiClient(Uri baseUrl, ITokenStore store, HttpMessageHandler? handler = null)
    {
        BaseUrl = baseUrl;
        _store = store;
        _http = handler is null ? new HttpClient() : new HttpClient(handler);
        _http.Timeout = TimeSpan.FromSeconds(15);
        _refreshToken = store.Load()?.RefreshToken;
    }

    public bool HasRefreshToken { get { lock (_gate) return _refreshToken is not null; } }
    public string? CurrentRefreshToken { get { lock (_gate) return _refreshToken; } }

    // ---------- 令牌 ----------

    public void Adopt(AuthTokens t)
    {
        lock (_gate) { _accessToken = t.AccessToken; _refreshToken = t.RefreshToken; }
        _store.Save(new PersistedAuth(t.User, t.RefreshToken));
    }

    public void RememberUser(User u) => _store.Save(new PersistedAuth(u, CurrentRefreshToken));

    public void Forget()
    {
        lock (_gate) { _accessToken = null; _refreshToken = null; }
        _store.Clear();
    }

    /// 单飞刷新：已有刷新在跑就等同一个
    private Task<string?> Refresh()
    {
        lock (_gate)
        {
            if (_refreshTask is not null) return _refreshTask;
            if (_refreshToken is not { } rt) return Task.FromResult<string?>(null);
            var task = PerformRefresh(rt);
            _refreshTask = task;
            // 任务结束后清掉（无论成败），下一轮 401 会重新发起
            _ = task.ContinueWith(_ => { lock (_gate) { if (_refreshTask == task) _refreshTask = null; } }, TaskScheduler.Default);
            return task;
        }
    }

    private async Task<string?> PerformRefresh(string rt)
    {
        await Task.Yield();   // 先让出去，保证 _refreshTask 已经登记，并发请求才能挂上来
        lock (_gate) RefreshCalls++;
        try
        {
            var t = await Raw<RefreshedTokens>(HttpMethod.Post, "/api/v1/auth/refresh", null, new { refreshToken = rt }, null).ConfigureAwait(false);
            lock (_gate) { _accessToken = t.AccessToken; _refreshToken = t.RefreshToken; }
            _store.Save(new PersistedAuth(_store.Load()?.User, t.RefreshToken));
            return t.AccessToken;
        }
        catch
        {
            Forget();
            if (OnAuthLost is { } h) await h().ConfigureAwait(false);
            return null;
        }
    }

    // ---------- 请求 ----------

    private HttpRequestMessage Make(HttpMethod method, string path, IReadOnlyList<(string, string?)>? query, object? body, string? token)
    {
        var sb = new StringBuilder(BaseUrl.ToString().TrimEnd('/')).Append(path);
        var q = query?.Where(p => p.Item2 is not null).ToList();
        if (q is { Count: > 0 })
            sb.Append('?').Append(string.Join('&', q.Select(p => $"{Uri.EscapeDataString(p.Item1)}={Uri.EscapeDataString(p.Item2!)}")));
        var req = new HttpRequestMessage(method, sb.ToString());
        req.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
        if (body is not null)
            req.Content = new StringContent(JsonSerializer.Serialize(body, Json.Options), Encoding.UTF8, "application/json");
        if (token is not null) req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return req;
    }

    private async Task<(byte[] Body, int Status)> Fetch(HttpRequestMessage req)
    {
        try
        {
            using var resp = await _http.SendAsync(req).ConfigureAwait(false);
            return (await resp.Content.ReadAsByteArrayAsync().ConfigureAwait(false), (int)resp.StatusCode);
        }
        catch (Exception)
        {
            throw ApiError.Network();
        }
    }

    private static T Unwrap<T>(byte[] data, int status)
    {
        bool ok = status is >= 200 and < 300;
        if (ok && (status == (int)HttpStatusCode.NoContent || data.Length == 0)) return default!;
        Envelope<T>? env;
        try
        {
            env = JsonSerializer.Deserialize<Envelope<T>>(data, Json.Options);
        }
        catch (JsonException)
        {
            if (ok) return default!;   // 成功但 data 不合形（如登出的 null）按空处理
            throw new ApiError(status, "INTERNAL_ERROR", "响应解析失败");
        }
        if (env is null || !ok || !env.Success)
            throw new ApiError(status, env?.ErrorCode, env?.Message ?? "请求失败", env?.Details);
        return env.Data!;
    }

    /// 发一次请求、解信封；不做刷新
    private async Task<T> Raw<T>(HttpMethod m, string path, IReadOnlyList<(string, string?)>? query, object? body, string? token)
    {
        var (data, status) = await Fetch(Make(m, path, query, body, token)).ConfigureAwait(false);
        return Unwrap<T>(data, status);
    }

    /// 业务请求：auth 时带令牌；没有 access token 先刷新；401 + UNAUTHORIZED 刷新后重放一次
    internal async Task<T> Send<T>(HttpMethod method, string path, IReadOnlyList<(string, string?)>? query = null, object? body = null, bool auth = true)
    {
        string? token = null;
        if (auth)
        {
            string? a; bool hasRt;
            lock (_gate) { a = _accessToken; hasRt = _refreshToken is not null; }
            token = a ?? (hasRt ? await Refresh().ConfigureAwait(false) : null);
        }
        var (data, status) = await Fetch(Make(method, path, query, body, token)).ConfigureAwait(false);
        try
        {
            return Unwrap<T>(data, status);
        }
        catch (ApiError e) when (e.Status == 401 && e.Code == "UNAUTHORIZED" && auth && HasRefreshToken)
        {
            // 令牌在别处已被刷新过（并发请求先回来的那个），直接用新令牌重放
            string? fresh;
            lock (_gate) fresh = _accessToken is { } cur && cur != token ? cur : null;
            if (fresh is null)
            {
                lock (_gate) _accessToken = null;
                fresh = await Refresh().ConfigureAwait(false);
            }
            if (fresh is null) throw;
            var (d2, s2) = await Fetch(Make(method, path, query, body, fresh)).ConfigureAwait(false);
            return Unwrap<T>(d2, s2);
        }
    }

    /// 取原始响应体（导出 JSON 时把 data 原样写进文件）
    public async Task<byte[]> SendRaw(string path)
    {
        string? token;
        lock (_gate) token = _accessToken;
        var (data, status) = await Fetch(Make(HttpMethod.Get, path, null, null, token)).ConfigureAwait(false);
        if (status is < 200 or >= 300)
        {
            Envelope<JsonElement>? env = null;
            try { env = JsonSerializer.Deserialize<Envelope<JsonElement>>(data, Json.Options); } catch (JsonException) { }
            throw new ApiError(status, env?.ErrorCode, env?.Message ?? "请求失败");
        }
        return data;
    }

    // ---------- 端点 ----------

    private static readonly HttpMethod Patch = HttpMethod.Patch;

    public Task<HealthData> Health() => Send<HealthData>(HttpMethod.Get, "/api/v1/health", auth: false);

    public Task<CapsuleSuggestion> Suggest(string? title)
    {
        var body = new Dictionary<string, string> { ["locale"] = "zh-CN" };
        if (title is not null) body["title"] = title;   // 标题留空就不传（与 Web 一致）
        return Send<CapsuleSuggestion>(HttpMethod.Post, "/api/v1/capsule-suggestion", body: body, auth: false);
    }

    public Task<CapsuleRecommendationList> Recommendations(int count = 4) =>
        Send<CapsuleRecommendationList>(HttpMethod.Get, "/api/v1/capsule-recommendations", [("count", count.ToString())], auth: false);

    public Task<AuthTokens> Register(string email, string password, string nickname, string avatarId) =>
        Send<AuthTokens>(HttpMethod.Post, "/api/v1/auth/register", body: new { email, password, nickname, avatarId }, auth: false);

    public Task<AuthTokens> Login(string email, string password) =>
        Send<AuthTokens>(HttpMethod.Post, "/api/v1/auth/login", body: new { email, password }, auth: false);

    public async Task Logout(string? refreshToken)
    {
        try
        {
            object body = refreshToken is null ? new { } : new { refreshToken };
            await Send<JsonElement?>(HttpMethod.Post, "/api/v1/auth/logout", body: body, auth: false).ConfigureAwait(false);
        }
        catch (Exception) { /* 登出失败不影响本地清理 */ }
    }

    public Task<User> Me() => Send<User>(HttpMethod.Get, "/api/v1/me");

    public Task<User> UpdateProfile(string? nickname, string? avatarId)
    {
        var body = new Dictionary<string, string>();
        if (nickname is not null) body["nickname"] = nickname;
        if (avatarId is not null) body["avatarId"] = avatarId;
        return Send<User>(Patch, "/api/v1/me", body: body);
    }

    public Task ChangePassword(string current, string next) =>
        Send<JsonElement?>(HttpMethod.Post, "/api/v1/me/password", body: new { currentPassword = current, newPassword = next });

    public Task<MyStats> MyStats() => Send<MyStats>(HttpMethod.Get, "/api/v1/me/stats");

    public Task<CapsuleDetail> Create(string title, string content, DateTimeOffset openAt, bool inPlaza) =>
        Send<CapsuleDetail>(HttpMethod.Post, "/api/v1/capsules", body: new { title, content, openAt = Json.Iso(openAt), inPlaza });

    public Task<CapsuleDetail> Capsule(string code) => Send<CapsuleDetail>(HttpMethod.Get, $"/api/v1/capsules/{code}");

    /// 导出用：原始响应体
    public Task<byte[]> CapsuleRawResponse(string code) => SendRaw($"/api/v1/capsules/{code}");

    public Task<PaginatedCapsules> Plaza(PlazaSort sort, PlazaFilter filter, string? q, int page, int pageSize) =>
        Send<PaginatedCapsules>(HttpMethod.Get, "/api/v1/plaza/capsules", [
            ("sort", sort == PlazaSort.Hot ? "hot" : "new"),
            ("filter", filter switch { PlazaFilter.Opened => "opened", PlazaFilter.Unopened => "unopened", _ => "all" }),
            ("q", q), ("page", page.ToString()), ("pageSize", pageSize.ToString()),
        ]);

    public Task<PlazaStats> PlazaStats(string? q = null) =>
        Send<PlazaStats>(HttpMethod.Get, "/api/v1/plaza/stats", [("q", q)], auth: false);

    public Task<PaginatedCapsules> MyCapsules(int page, int pageSize) =>
        Send<PaginatedCapsules>(HttpMethod.Get, "/api/v1/me/capsules", [("page", page.ToString()), ("pageSize", pageSize.ToString())]);

    public Task DeleteMine(string id) => Send<JsonElement?>(HttpMethod.Delete, $"/api/v1/me/capsules/{id}");

    public Task<PaginatedCapsules> MyFavorites(int page, int pageSize) =>
        Send<PaginatedCapsules>(HttpMethod.Get, "/api/v1/me/favorites", [("page", page.ToString()), ("pageSize", pageSize.ToString())]);

    public Task<FavoriteResult> Favorite(string id) =>
        Send<FavoriteResult>(HttpMethod.Post, "/api/v1/me/favorites", body: new { capsuleId = id });

    public Task Unfavorite(string id) => Send<JsonElement?>(HttpMethod.Delete, $"/api/v1/me/favorites/{id}");
}
