// ============================================================
// 导出胶囊：文件格式照 spec/desktop/shell.md §3.3（与五个 Web 壳、SwiftUI 版同一份契约）。
// - JSON：{ exportedAt, exportedBy, capsule }，capsule 是接口返回的 CapsuleDetail「原样不改」——
//   用 JsonDocument 读原始响应（保序、数字保留原始字面量），再按 JSON.stringify(doc, null, 2)
//   的格式与转义规则写出（System.Text.Json 自带的写出器会把中文转成 \uXXXX，这里自己写）。
// - Markdown：同一模板；页脚说明是 WinUI 3 原生端导出。
// - PNG 由 app 层用 RenderTargetBitmap 出图，不在这里。
// ============================================================

using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace HelloTime.Core;

public enum ExportFormat { Json, Markdown, Png }

public static partial class CapsuleExport
{
    public const string ExporterName = "WinUI 3";

    public static string Label(ExportFormat f) => f switch { ExportFormat.Json => "JSON", ExportFormat.Markdown => "Markdown", _ => "卡片图 PNG" };
    public static string Hint(ExportFormat f) => f switch
    {
        ExportFormat.Json => "接口返回的数据原样保存，附导出时间",
        ExportFormat.Markdown => "可直接阅读的文本：标题、胶囊码、时间、状态与正文",
        _ => "把这枚胶囊画成一张卡片图",
    };
    public static string Extension(ExportFormat f) => f switch { ExportFormat.Json => "json", ExportFormat.Markdown => "md", _ => "png" };

    /// 输入规整：转大写、去掉非字母数字、最多 8 位
    public static string Normalize(string s)
    {
        var t = new string(s.ToUpperInvariant().Where(c => c < 128 && char.IsLetterOrDigit(c)).ToArray());
        return t.Length > 8 ? t[..8] : t;
    }

    public static bool IsValid(string code) => CodeRegex().IsMatch(code);

    /// 剪贴板预填：8 位码，或含 /capsules/<码> 的链接
    public static string? CodeFromClipboard(string text)
    {
        var t = text.Trim();
        if (t.Length == 8 && IsValid(t.ToUpperInvariant())) return t.ToUpperInvariant();
        var m = LinkRegex().Match(t);
        return m.Success ? m.Groups[1].Value.ToUpperInvariant() : null;
    }

    public static string FileName(string code, ExportFormat f) => $"capsule-{code}.{Extension(f)}";

    /// 从原始响应体解出 CapsuleDetail（Markdown / 出图用）
    public static CapsuleDetail DecodeDetail(byte[] rawResponse)
    {
        var env = JsonSerializer.Deserialize<Envelope<CapsuleDetail>>(rawResponse, Json.Options);
        return env?.Data ?? throw new ApiError(0, "INTERNAL_ERROR", "响应里没有胶囊数据");
    }

    private static JsonElement DataOf(JsonDocument doc) =>
        doc.RootElement.ValueKind == JsonValueKind.Object && doc.RootElement.TryGetProperty("data", out var d) && d.ValueKind == JsonValueKind.Object
            ? d : throw new ApiError(0, "INTERNAL_ERROR", "响应里没有胶囊数据");

    /// 从 GET /capsules/{code} 的原始响应体取出 data，原样组装导出 JSON
    public static string ExportJson(byte[] rawResponse, DateTimeOffset now)
    {
        using var doc = JsonDocument.Parse(rawResponse);
        var data = DataOf(doc);
        var sb = new StringBuilder();
        sb.Append("{\n");
        sb.Append("  ").Append(Quote("exportedAt")).Append(": ").Append(Quote(Json.Iso(now))).Append(",\n");
        sb.Append("  ").Append(Quote("exportedBy")).Append(": ").Append(Quote(ExporterName)).Append(",\n");
        sb.Append("  ").Append(Quote("capsule")).Append(": ");
        Pretty(data, 1, sb);
        sb.Append("\n}\n");
        return sb.ToString();
    }

    private static string Local(DateTimeOffset d, string? iso = null) => $"{Fmt.ZhLocal(d)}（{iso ?? Json.Iso(d)}）";

    /// 从原始响应出 Markdown：括号里的 ISO 用接口原样返回的字符串（与 Web 壳一致）
    public static string Markdown(byte[] rawResponse, DateTimeOffset now)
    {
        var d = DecodeDetail(rawResponse);
        using var doc = JsonDocument.Parse(rawResponse);
        var data = DataOf(doc);
        string? S(string k) => data.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
        return Markdown(d, now, S("createdAt"), S("openAt"));
    }

    public static string Markdown(CapsuleDetail c, DateTimeOffset now, string? createdIso = null, string? openIso = null) =>
        string.Join("\n",
            $"# {c.Title}",
            "",
            $"- 胶囊码：`{c.Code}`",
            $"- 创建者：{c.Creator.Nickname}",
            $"- 创建时间：{Local(c.CreatedAt, createdIso)}",
            $"- 开启时间：{Local(c.OpenAt, openIso)}",
            $"- 状态：{(c.IsOpened ? "已开启" : "未开启")}",
            $"- 公开到广场：{(c.InPlaza ? "是" : "否")}",
            $"- 收藏数：{c.FavoriteCount}",
            "",
            "---",
            "",
            c.Content ?? "（未到开启时间，正文尚未解封。）",
            "",
            $"> 由 HelloTime Pro · {ExporterName} 原生端导出于 {Local(now)}",
            "");

    /// 与 JSON.stringify(v, null, 2) 相同的缩进
    private static void Pretty(JsonElement e, int indent, StringBuilder sb)
    {
        string pad = new(' ', indent * 2), inner = new(' ', (indent + 1) * 2);
        switch (e.ValueKind)
        {
            case JsonValueKind.Object:
            {
                var props = e.EnumerateObject().ToList();
                if (props.Count == 0) { sb.Append("{}"); return; }
                sb.Append("{\n");
                for (int i = 0; i < props.Count; i++)
                {
                    sb.Append(inner).Append(Quote(props[i].Name)).Append(": ");
                    Pretty(props[i].Value, indent + 1, sb);
                    sb.Append(i < props.Count - 1 ? ",\n" : "\n");
                }
                sb.Append(pad).Append('}');
                return;
            }
            case JsonValueKind.Array:
            {
                var xs = e.EnumerateArray().ToList();
                if (xs.Count == 0) { sb.Append("[]"); return; }
                sb.Append("[\n");
                for (int i = 0; i < xs.Count; i++)
                {
                    sb.Append(inner);
                    Pretty(xs[i], indent + 1, sb);
                    sb.Append(i < xs.Count - 1 ? ",\n" : "\n");
                }
                sb.Append(pad).Append(']');
                return;
            }
            case JsonValueKind.String: sb.Append(Quote(e.GetString()!)); return;
            case JsonValueKind.Number: sb.Append(e.GetRawText()); return;
            case JsonValueKind.True: sb.Append("true"); return;
            case JsonValueKind.False: sb.Append("false"); return;
            default: sb.Append("null"); return;
        }
    }

    /// 与 JSON.stringify 相同的转义规则：只转义引号、反斜杠和控制字符
    public static string Quote(string s)
    {
        var sb = new StringBuilder("\"");
        foreach (var c in s)
        {
            switch (c)
            {
                case '"': sb.Append("\\\""); break;
                case '\\': sb.Append("\\\\"); break;
                case '\n': sb.Append("\\n"); break;
                case '\r': sb.Append("\\r"); break;
                case '\t': sb.Append("\\t"); break;
                case '\b': sb.Append("\\b"); break;
                case '\f': sb.Append("\\f"); break;
                default:
                    if (c < 0x20) sb.Append($"\\u{(int)c:x4}"); else sb.Append(c);
                    break;
            }
        }
        return sb.Append('"').ToString();
    }

    [GeneratedRegex("^[A-Z0-9]{8}$")]
    private static partial Regex CodeRegex();

    [GeneratedRegex("/capsules/([A-Za-z0-9]{8})(?![A-Za-z0-9])")]
    private static partial Regex LinkRegex();
}
