// ============================================================
// 数据模型：与 spec/api/openapi.yaml（2.0）对齐，字段名照搬（JSON 用 camelCase）。
// 对照 frontends/react-ts/src/types 与 desktop/swiftui/HelloTimeKit/Models.swift。
// 列表项与详情用 record：收藏后用 with 表达式得到新值，界面整项替换。
// ============================================================

using System.Text.Json;
using System.Text.Json.Serialization;

namespace HelloTime.Core;

public sealed record FieldDetail(string Field, string Message);

/// 统一响应信封 { success, data, message, errorCode, details }
internal sealed record Envelope<T>(bool Success, T? Data, string? Message, string? ErrorCode, List<FieldDetail>? Details);

/// 接口错误：Status 为 HTTP 状态码，网络不可达时为 0
public sealed class ApiError : Exception
{
    public int Status { get; }
    public string? Code { get; }
    public IReadOnlyList<FieldDetail> Details { get; }

    public ApiError(int status, string? code, string message, IReadOnlyList<FieldDetail>? details = null) : base(message)
    {
        Status = status;
        Code = code;
        Details = details ?? [];
    }

    public bool IsNotFound => Status == 404;
    public bool IsNetwork => Status == 0;

    public static ApiError Network() => new(0, null, "网络异常，请确认后端已启动");

    /// 任何异常转成给人看的一句话
    public static string MessageOf(Exception e, string fallback) => e is ApiError a ? a.Message : fallback;
}

public sealed record Pagination(int Page, int PageSize, int Total, int TotalPages);

public sealed record User(string Id, string Email, string Nickname, string AvatarId, DateTimeOffset CreatedAt);

public sealed record UserBrief(string Nickname, string AvatarId);

/// 列表项（广场、我创建的、我收藏的）
public sealed record CapsuleListItem(
    string Id, string Code, string Title, UserBrief Creator,
    DateTimeOffset OpenAt, DateTimeOffset CreatedAt, bool InPlaza,
    int FavoriteCount, bool IsOpened, bool FavoritedByMe,
    DateTimeOffset? FavoritedAt = null, string? ContentPreview = null);

/// 详情：Content 在开启前为 null
public sealed record CapsuleDetail(
    string Id, string Code, string Title, UserBrief Creator,
    DateTimeOffset OpenAt, DateTimeOffset CreatedAt, bool InPlaza,
    int FavoriteCount, bool IsOpened, string? Content, bool FavoritedByMe);

public sealed record PlazaCounts(int All, int Opened, int Unopened);

/// GET /plaza/stats：counts 与列表同口径（受 q 影响），两个时刻不受 q 影响
public sealed record PlazaStats(PlazaCounts Counts, DateTimeOffset? FarthestOpenAt, DateTimeOffset? NextOpenAt);

public sealed record MyStats(int Created, int Opened, int Unopened, int InPlaza, int FavoritesReceived, int FavoritesGiven);

public sealed record AuthTokens(string AccessToken, string RefreshToken, int AccessTokenExpiresIn, User User);

internal sealed record RefreshedTokens(string AccessToken, string RefreshToken);

public sealed record StackItem(string Role, string Name, string? Version, string? IconUrl = null);

public sealed record HealthStack(string Kind, string Summary, List<StackItem> Items);

public sealed record HealthData(string Status, string Service, string Version, long UptimeSeconds, HealthStack Stack);

public sealed record CapsuleSuggestion(string? Title, string Content, int OpenInDays, DateTimeOffset OpenAt, string GeneratedBy, bool Cached);

public sealed record CapsuleRecommendation(string Title, string Hint, int OpenInDays);

public sealed record CapsuleRecommendationList(List<CapsuleRecommendation> Items, string GeneratedBy, bool Cached);

public sealed record PaginatedCapsules(List<CapsuleListItem> Items, Pagination Pagination);

public sealed record FavoriteResult(string CapsuleId, int FavoriteCount);

public enum PlazaSort { New, Hot }
public enum PlazaFilter { All, Unopened, Opened }

/// 持久化的登录态：与 Web 的 localStorage「hellotime.auth」同形（access token 只在内存）
public sealed record PersistedAuth(User? User, string? RefreshToken);

public static class Json
{
    /// 接口 JSON：camelCase，时间是 ISO 8601（带不带毫秒都认）
    public static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web)
    {
        DefaultIgnoreCondition = JsonIgnoreCondition.Never,
    };

    /// 写给后端的时间：UTC、毫秒精度、Z 结尾（与 JS 的 toISOString 一致）
    public static string Iso(DateTimeOffset d) => d.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'");
}
