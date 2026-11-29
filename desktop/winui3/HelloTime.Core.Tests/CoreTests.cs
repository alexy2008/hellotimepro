// 逻辑层单元测试：与 desktop/swiftui/Tests 同一组用例（信封、刷新单飞、续页、导出、文案）。

using System.Collections.Concurrent;
using System.Net;
using System.Text;
using System.Text.Json;
using HelloTime.Core;
using Xunit;

namespace HelloTime.Core.Tests;

/// 按请求返回预设响应；记录每次请求
sealed class Stub(Func<HttpRequestMessage, (int, string)> handler) : HttpMessageHandler
{
    public readonly ConcurrentBag<HttpRequestMessage> Log = [];

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage req, CancellationToken ct)
    {
        Log.Add(req);
        var (status, body) = handler(req);
        await Task.Delay(50, ct);   // 模拟网络耗时，让并发请求真正重叠
        return new HttpResponseMessage((HttpStatusCode)status) { Content = new StringContent(body, Encoding.UTF8, "application/json") };
    }

    public int Count(string path) => Log.Count(r => r.RequestUri!.AbsolutePath == path);
}

static class F
{
    public static string Ok(string data) => $$"""{"success":true,"data":{{data}},"message":null,"errorCode":null}""";
    public const string Unauthorized = """{"success":false,"data":null,"message":"未登录","errorCode":"UNAUTHORIZED"}""";
    public const string UserJson = """{"id":"u1","email":"a@b.c","nickname":"时间旅人","avatarId":"glyph","createdAt":"2026-01-01T00:00:00Z"}""";
    public const string StatsJson = """{"created":3,"opened":1,"unopened":2,"inPlaza":2,"favoritesReceived":5,"favoritesGiven":1}""";

    public static (ApiClient, MemoryTokenStore, Stub) Client(Func<HttpRequestMessage, (int, string)> h, string? refresh = "R0")
    {
        var stub = new Stub(h);
        var store = new MemoryTokenStore(refresh is null ? null : new PersistedAuth(null, refresh));
        return (new ApiClient(new Uri("http://stub.local"), store, stub), store, stub);
    }

    public static string Auth(HttpRequestMessage r) => r.Headers.Authorization?.ToString() ?? "";

    public static string Item(int i) =>
        $$"""{"id":"c{{i}}","code":"CODE{{i:D4}}","title":"t{{i}}","creator":{"nickname":"n","avatarId":"neo"},"openAt":"2030-01-01T00:00:00Z","createdAt":"2026-01-01T00:00:00Z","inPlaza":true,"favoriteCount":0,"isOpened":false,"favoritedByMe":false,"favoritedAt":null,"contentPreview":null}""";
}

public class ApiClientTests
{
    [Fact]
    public async Task UnwrapsEnvelope()
    {
        var (api, _, _) = F.Client(_ => (200, F.Ok("""{"status":"ok","service":"hellotime-pro","version":"2.0.0","uptimeSeconds":1,"stack":{"kind":"backend","summary":"s","items":[{"role":"framework","name":"FastAPI","version":"0.1","iconUrl":null}]}}""")));
        var h = await api.Health();
        Assert.Equal("2.0.0", h.Version);
        Assert.Equal("FastAPI", h.Stack.Items[0].Name);
    }

    [Fact]
    public async Task ErrorCarriesStatusAndCode()
    {
        var (api, _, _) = F.Client(_ => (404, """{"success":false,"data":null,"message":"胶囊不存在","errorCode":"NOT_FOUND"}"""), refresh: null);
        var e = await Assert.ThrowsAsync<ApiError>(() => api.Capsule("AAAA1111"));
        Assert.True(e.IsNotFound);
        Assert.Equal("NOT_FOUND", e.Code);
        Assert.Equal("胶囊不存在", e.Message);
    }

    /// 没有 access token、只有 refresh token：先刷新再带新令牌请求
    [Fact]
    public async Task RefreshesWhenAccessTokenMissing()
    {
        string? seen = null;
        var (api, store, _) = F.Client(r =>
        {
            if (r.RequestUri!.AbsolutePath == "/api/v1/auth/refresh") return (200, F.Ok("""{"accessToken":"A1","refreshToken":"R1"}"""));
            seen = F.Auth(r);
            return (200, F.Ok(F.StatsJson));
        });
        var s = await api.MyStats();
        Assert.Equal(3, s.Created);
        Assert.Equal("Bearer A1", seen);
        Assert.Equal("R1", store.Load()?.RefreshToken);   // 轮换后的 refresh token 要持久化
    }

    /// 并发的多个 401 只刷新一次（单飞），之后全部用新令牌重放成功
    [Fact]
    public async Task Concurrent401sShareOneRefresh()
    {
        var (api, _, stub) = F.Client(r =>
        {
            if (r.RequestUri!.AbsolutePath == "/api/v1/auth/refresh") return (200, F.Ok("""{"accessToken":"FRESH","refreshToken":"R2"}"""));
            return F.Auth(r) == "Bearer FRESH" ? (200, F.Ok(F.StatsJson)) : (401, F.Unauthorized);
        });
        var user = JsonSerializer.Deserialize<User>(F.UserJson, Json.Options)!;
        api.Adopt(new AuthTokens("STALE", "R0", 900, user));   // 先拿到一个「过期」的 access token
        var all = await Task.WhenAll(Enumerable.Range(0, 5).Select(_ => api.MyStats()));
        Assert.All(all, s => Assert.Equal(2, s.Unopened));
        Assert.Equal(1, api.RefreshCalls);
        Assert.Equal(1, stub.Count("/api/v1/auth/refresh"));
    }

    /// 刷新失败：清空令牌并通知上层登录态失效
    [Fact]
    public async Task RefreshFailureLosesAuth()
    {
        var (api, store, _) = F.Client(r => r.RequestUri!.AbsolutePath == "/api/v1/auth/refresh"
            ? (401, """{"success":false,"data":null,"message":"refresh 失效","errorCode":"UNAUTHORIZED"}""")
            : (401, F.Unauthorized));
        var lost = new TaskCompletionSource();
        api.OnAuthLost = () => { lost.TrySetResult(); return Task.CompletedTask; };
        await Assert.ThrowsAsync<ApiError>(() => api.MyStats());
        await lost.Task.WaitAsync(TimeSpan.FromSeconds(2));
        Assert.Null(store.Load());
        Assert.False(api.HasRefreshToken);
    }

    /// 匿名接口不带令牌、不触发刷新
    [Fact]
    public async Task PublicEndpointDoesNotRefresh()
    {
        string? auth = null;
        var (api, _, stub) = F.Client(r =>
        {
            auth = F.Auth(r);
            return (200, F.Ok("""{"counts":{"all":3,"opened":1,"unopened":2},"farthestOpenAt":"2036-01-01T00:00:00Z","nextOpenAt":null}"""));
        });
        var s = await api.PlazaStats();
        Assert.Equal(3, s.Counts.All);
        Assert.NotNull(s.FarthestOpenAt);
        Assert.Equal("", auth);
        Assert.Equal(0, stub.Count("/api/v1/auth/refresh"));
    }

    [Fact]
    public async Task DeleteAccepts204()
    {
        var (api, _, _) = F.Client(r => r.RequestUri!.AbsolutePath == "/api/v1/auth/refresh"
            ? (200, F.Ok("""{"accessToken":"A","refreshToken":"R"}""")) : (204, ""));
        await api.DeleteMine("c1");
    }

    [Fact]
    public async Task SuggestOmitsEmptyTitle()
    {
        string? body = null;
        var (api, _, _) = F.Client(r =>
        {
            body = r.Content!.ReadAsStringAsync().Result;
            return (200, F.Ok("""{"title":"T","content":"C","openInDays":3,"openAt":"2030-01-01T00:00:00Z","generatedBy":"local-template","cached":false}"""));
        });
        await api.Suggest(null);
        Assert.Equal("""{"locale":"zh-CN"}""", body);
    }
}

public class MyListTests
{
    /// 删掉一条后「加载更多」：按已显示条数推算页码，重读边界页并去重
    [Fact]
    public async Task LoadMoreAfterDeleteContinuesFromActualCount()
    {
        var ids = Enumerable.Range(0, 45).ToList();   // 服务端共 45 条，每页 20
        var gate = new object();
        var (api, _, _) = F.Client(r =>
        {
            List<int> server;
            lock (gate) server = [.. ids];
            if (r.RequestUri!.AbsolutePath == "/api/v1/auth/refresh") return (200, F.Ok("""{"accessToken":"A","refreshToken":"R"}"""));
            if (r.Method == HttpMethod.Delete) return (204, "");
            var page = int.Parse(System.Web.HttpUtility.ParseQueryString(r.RequestUri.Query)["page"]!);
            var slice = server.Skip((page - 1) * 20).Take(20).Select(F.Item);
            return (200, F.Ok($$$"""{"items":[{{{string.Join(",", slice)}}}],"pagination":{"page":{{{page}}},"pageSize":20,"total":{{{server.Count}}},"totalPages":3}}"""));
        });
        var list = new MyListStore(MyListKind.Created, api);
        await list.Load();
        Assert.Equal(20, list.Items!.Count);
        var victim = list.Items[2];
        lock (gate) ids.RemoveAll(i => $"c{i}" == victim.Id);
        await list.Delete(victim);
        Assert.Equal(19, list.Items!.Count);
        Assert.Equal(44, list.Total);
        Assert.Equal(1, list.NextPage());   // 19 条 → 下一条在第 1 页的第 20 位
        await list.LoadMore();
        Assert.Equal(20, list.Items!.Count);   // 重读第 1 页，只补上前移的那一条
        await list.LoadMore();
        Assert.Equal(40, list.Items!.Count);
        Assert.Equal(40, list.Items.Select(i => i.Id).Distinct().Count());
    }
}

public class ExportAndFmtTests
{
    static byte[] B(string s) => Encoding.UTF8.GetBytes(s);

    [Fact]
    public void JsonKeepsCapsuleVerbatimAndOrder()
    {
        var raw = B(F.Ok("""{"id":"x","code":"ABCD1234","title":"标题\n\"引号\"","openAt":"2030-04-30T08:00:00Z","favoriteCount":3,"isOpened":false,"content":null}"""));
        var o = CapsuleExport.ExportJson(raw, DateTimeOffset.FromUnixTimeSeconds(0));
        Assert.StartsWith("{\n  \"exportedAt\": \"1970-01-01T00:00:00.000Z\",\n  \"exportedBy\": \"WinUI 3\",\n  \"capsule\": {\n    \"id\": \"x\",\n    \"code\": \"ABCD1234\"", o);
        Assert.Contains("\"title\": \"标题\\n\\\"引号\\\"\"", o);
        Assert.Contains("\"openAt\": \"2030-04-30T08:00:00Z\"", o);   // 时间字符串原样保留
        Assert.Contains("\"content\": null", o);
        Assert.EndsWith("}\n", o);
    }

    [Fact]
    public void MarkdownTemplate()
    {
        var c = JsonSerializer.Deserialize<CapsuleDetail>("""{"id":"x","code":"ABCD1234","title":"T","creator":{"nickname":"小明","avatarId":"neo"},"openAt":"2030-04-30T08:00:00Z","createdAt":"2026-04-30T08:00:00Z","inPlaza":false,"favoriteCount":2,"isOpened":false,"content":null,"favoritedByMe":false}""", Json.Options)!;
        var md = CapsuleExport.Markdown(c, DateTimeOffset.Now);
        Assert.StartsWith("# T\n\n- 胶囊码：`ABCD1234`\n- 创建者：小明\n", md);
        Assert.Contains("- 状态：未开启\n- 公开到广场：否\n- 收藏数：2\n\n---\n\n（未到开启时间，正文尚未解封。）\n", md);
        Assert.Contains("> 由 HelloTime Pro · WinUI 3 原生端导出于 ", md);
    }

    [Fact]
    public void MarkdownKeepsRawIso()
    {
        var raw = B(F.Ok("""{"id":"x","code":"ABCD1234","title":"T","creator":{"nickname":"n","avatarId":"neo"},"openAt":"2030-04-30T08:00:00.505000Z","createdAt":"2026-04-30T08:00:00Z","inPlaza":true,"favoriteCount":0,"isOpened":false,"content":null,"favoritedByMe":false}"""));
        var md = CapsuleExport.Markdown(raw, DateTimeOffset.Now);
        Assert.Contains("（2030-04-30T08:00:00.505000Z）", md);
        Assert.Contains("（2026-04-30T08:00:00Z）", md);
    }

    [Fact]
    public void CodeNormalizeAndClipboard()
    {
        Assert.Equal("ABCD1234", CapsuleExport.Normalize("ab-cd 12_34xyz"));
        Assert.Equal("ABCD1234", CapsuleExport.CodeFromClipboard("  abcd1234 \n"));
        Assert.Equal("PLAZA430", CapsuleExport.CodeFromClipboard("http://localhost:7174/capsules/PLAZA430?x=1"));
        Assert.Null(CapsuleExport.CodeFromClipboard("hello world"));
    }

    [Fact]
    public void SpanPhrases()
    {
        Assert.Equal("不到 1 分钟", Fmt.Span(TimeSpan.FromSeconds(20)));
        Assert.Equal("5 分钟", Fmt.Span(TimeSpan.FromMinutes(5)));
        Assert.Equal("2 小时 15 分", Fmt.Span(TimeSpan.FromMinutes(135)));
        Assert.Equal("12 天", Fmt.Span(TimeSpan.FromDays(12)));
        Assert.Equal("2 年", Fmt.Span(TimeSpan.FromDays(365.25 * 2)));
    }

    [Fact]
    public void CdShortPhrases()
    {
        var now = DateTimeOffset.Now;
        Assert.Equal("到点了", Fmt.CdShort(now.AddSeconds(-1), now));
        Assert.Equal("4 分 09 秒", Fmt.CdShort(now.AddSeconds(249), now));
        Assert.Equal("3 小时 12 分", Fmt.CdShort(now.AddMinutes(192), now));
        Assert.Equal("2 天 3 小时", Fmt.CdShort(now.AddHours(51), now));
    }

    [Fact]
    public void AddCalendarYearsClampsFeb29()
    {
        var d = new DateTimeOffset(new DateTime(2028, 2, 29, 9, 0, 0, DateTimeKind.Local));
        var r = Fmt.AddCalendarYears(d, 1).ToLocalTime();
        Assert.Equal((2029, 2, 28), (r.Year, r.Month, r.Day));
    }

    [Fact]
    public void Validators()
    {
        Assert.True(Validate.Email("a@b.co"));
        Assert.False(Validate.Email("a@b"));
        Assert.True(Validate.Nickname("时间旅人"));
        Assert.False(Validate.Nickname("a"));
        Assert.False(Validate.Nickname("有 空格"));
        Assert.True(Validate.Password("abc12345"));
        Assert.False(Validate.Password("abcdefgh"));
    }

    [Fact]
    public void PresetsStayInsideBounds()
    {
        var now = new DateTimeOffset(2026, 11, 29, 17, 0, 0, TimeZoneInfo.Local.GetUtcOffset(new DateTime(2026, 11, 29)));
        foreach (var p in CreateModel.Presets)
        {
            var d = CreateModel.PresetDate(p.Id, now);
            Assert.True(d >= CreateModel.MinOpen(now), p.Id);
            Assert.True(d <= CreateModel.MaxOpen(now), p.Id);
        }
        Assert.Equal(9, CreateModel.PresetDate("tm", now).ToLocalTime().Hour);
    }
}
