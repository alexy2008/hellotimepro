// ============================================================
// 写一枚：对照 frontends/react-ts/src/hooks/useCreateCapsule.ts 与 swiftui 的 CreateModel.swift
// - 草稿放内存：离开再回来接着写；封存成功只清掉提交的那份；换了账号清空
// - 开启时间上下限：> 此刻 + 61 秒，≤ 此刻往后 10 个日历年（两头各留余量）
// - AI 代笔：标题留空时连标题一起生成；打字机逐字写入，用户一动手就打断
// - 提交持锁，防重复封存
// ============================================================

using CommunityToolkit.Mvvm.ComponentModel;

namespace HelloTime.Core;

public sealed record Preset(string Id, string Label);

public enum CreateField { Title, Content, OpenAt }

public sealed partial class CreateModel : ObservableObject
{
    public static readonly IReadOnlyList<Preset> Presets =
    [
        new("1m", "1 分钟后"), new("tm", "明早 9 点"), new("1w", "一周后"), new("1mo", "一个月后"),
        new("1y", "一年后"), new("5y", "五年后"), new("10y", "十年后"),
    ];

    /// 时钟可替换（单测用）
    public Func<DateTimeOffset> Now { get; set; } = () => DateTimeOffset.Now;

    public static DateTimeOffset PresetDate(string key, DateTimeOffset now)
    {
        var l = now.ToLocalTime();
        DateTimeOffset Nine(DateTimeOffset d) => new(d.Year, d.Month, d.Day, 9, 0, 0, d.Offset);
        DateTimeOffset Fix(DateTimeOffset d) => new DateTimeOffset(d.DateTime, TimeZoneInfo.Local.GetUtcOffset(d.DateTime));
        return key switch
        {
            "1m" => now.AddSeconds(125),
            "tm" => Fix(Nine(l.AddDays(1))),
            "1w" => Fix(Nine(l.AddDays(7))),
            "1mo" => Fix(Nine(l.AddMonths(1))),
            "1y" => Fix(Nine(l.AddYears(1))),
            "5y" => Fix(Nine(l.AddYears(5))),
            _ => Fix(Nine(l.AddYears(10).AddDays(-1))),
        };
    }

    public static DateTimeOffset MinOpen(DateTimeOffset now) => now.AddSeconds(61);
    public static DateTimeOffset MaxOpen(DateTimeOffset now) => Fmt.AddCalendarYears(now, 10).AddSeconds(-300);

    // 草稿
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(ShowRecos), nameof(HasDraft))]
    private string _title = "";

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasDraft))]
    private string _content = "";

    [ObservableProperty] private DateTimeOffset _openAt;
    [ObservableProperty] private string? _preset = "1y";
    [ObservableProperty] private bool _inPlaza = true;

    // 状态
    [ObservableProperty] private IReadOnlyDictionary<CreateField, string> _errors = new Dictionary<CreateField, string>();
    /// 每次校验失败加一，界面据此抖一下
    [ObservableProperty] private int _shake;
    [ObservableProperty] private bool _submitting;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(ShowRecos))]
    private IReadOnlyList<CapsuleRecommendation> _recos = [];

    [ObservableProperty] private bool _recoBusy;
    [ObservableProperty] private bool _aiBusy;
    [ObservableProperty] private bool _aiThinking;
    [ObservableProperty] private string _aiNote = "";
    public bool ReducedMotion { get; set; }

    private readonly ApiClient _api;
    private int _recoSeq, _typeToken;
    /// 打字机自己写字时不算「用户编辑」
    private bool _typing;

    public CreateModel(ApiClient api)
    {
        _api = api;
        _openAt = PresetDate("1y", Now());
    }

    public bool ShowRecos => string.IsNullOrWhiteSpace(Title) && Recos.Count > 0;
    public bool HasDraft => !(string.IsNullOrWhiteSpace(Title) && string.IsNullOrWhiteSpace(Content));

    partial void OnTitleChanged(string value) => UserEdited(CreateField.Title);
    partial void OnContentChanged(string value) => UserEdited(CreateField.Content);

    /// 进入页面：草稿里的时刻可能已过期（离开太久），顺延到合法范围；拉一次灵感
    public void OnAppear()
    {
        if (OpenAt < MinOpen(Now())) SetOpenAt(PresetDate("1y", Now()), "1y");
        if (Recos.Count == 0) _ = LoadRecos();
    }

    public void Reset()
    {
        StopTyping();
        _typing = true;
        Title = ""; Content = "";
        _typing = false;
        OpenAt = PresetDate("1y", Now()); Preset = "1y"; InPlaza = true;
        Errors = new Dictionary<CreateField, string>(); AiNote = "";
    }

    private void SetError(CreateField f, string? msg)
    {
        var d = new Dictionary<CreateField, string>(Errors);
        if (msg is null) { if (!d.Remove(f)) return; } else d[f] = msg;
        Errors = d;
    }

    public string? ErrorOf(CreateField f) => Errors.TryGetValue(f, out var m) ? m : null;

    private void UserEdited(CreateField f)
    {
        if (_typing) return;
        if (AiBusy) StopTyping();
        SetError(f, null);
    }

    public void SetOpenAt(DateTimeOffset d, string? preset = null)
    {
        if (AiBusy) StopTyping();
        SetError(CreateField.OpenAt, null);
        OpenAt = d;
        Preset = preset;
    }

    public void Pick(string key) => SetOpenAt(PresetDate(key, Now()), key);

    public async Task LoadRecos()
    {
        var my = ++_recoSeq;
        RecoBusy = true;
        try
        {
            // LLM 不可用时返回空数组：静默，不覆盖已有推荐
            var r = await _api.Recommendations(4);
            if (my == _recoSeq && r.Items.Count > 0) Recos = r.Items;
        }
        catch (Exception) { }
        finally { if (my == _recoSeq) RecoBusy = false; }
    }

    public void StopTyping()
    {
        _typeToken++;
        AiBusy = false;
        AiThinking = false;
    }

    private void Put(CreateField f, string s)
    {
        _typing = true;
        if (f == CreateField.Title) Title = s; else Content = s;
        _typing = false;
    }

    private async Task<bool> TypeInto(CreateField f, string text, int token)
    {
        if (ReducedMotion) { Put(f, text); return true; }
        var chars = System.Globalization.StringInfo.GetTextElementEnumerator(text);
        var elems = new List<string>();
        while (chars.MoveNext()) elems.Add((string)chars.Current);
        int step = f == CreateField.Title ? 1 : 3;
        for (int i = 0; i <= elems.Count; i += step)
        {
            if (token != _typeToken) return false;
            Put(f, string.Concat(elems.Take(i)));
            var last = i > 0 ? elems[i - 1] : " ";
            await Task.Delay("，。？！、—…：\n".Contains(last) ? 50 : 14);
        }
        if (token != _typeToken) return false;
        Put(f, text);
        return true;
    }

    /// AI 代笔：forcedTitle 来自点选的推荐主题。失败返回提示文案
    public async Task<string?> AiWrite(string? forcedTitle = null)
    {
        if (AiBusy) return null;
        var token = ++_typeToken;
        var typed = (forcedTitle ?? Title).Trim();
        bool auto = typed.Length == 0;
        AiBusy = true; AiThinking = true; AiNote = ""; Errors = new Dictionary<CreateField, string>();
        if (forcedTitle is not null) Put(CreateField.Title, forcedTitle);
        try
        {
            var s = await _api.Suggest(auto ? null : typed);
            if (token != _typeToken) return null;
            AiThinking = false;
            if (auto && !await TypeInto(CreateField.Title, s.Title ?? typed, token)) return null;
            Put(CreateField.Content, "");
            var lo = MinOpen(Now()).AddSeconds(30);
            var hi = MaxOpen(Now());
            OpenAt = s.OpenAt < lo ? lo : s.OpenAt > hi ? hi : s.OpenAt;
            Preset = null;
            if (!await TypeInto(CreateField.Content, s.Content, token)) return null;
            var source = s.GeneratedBy == "local-template" ? "本地模板（LLM 未启用）" : s.GeneratedBy;
            AiNote = $"{(auto ? "标题与正文均由 AI 代笔" : "已为你代笔")}，建议 {Fmt.Num(s.OpenInDays)} 天后开启 · 来源 {source}";
            return null;
        }
        catch (Exception e)
        {
            return token == _typeToken ? ApiError.MessageOf(e, "AI 暂时没有回应，请稍后再试") : null;
        }
        finally
        {
            if (token == _typeToken) { AiBusy = false; AiThinking = false; }
        }
    }

    public bool Check()
    {
        if (AiBusy) StopTyping();
        bool Fail(CreateField f, string m) { SetError(f, m); Shake++; return false; }
        if (string.IsNullOrWhiteSpace(Title)) return Fail(CreateField.Title, "先给这枚胶囊起个标题");
        if (string.IsNullOrWhiteSpace(Content)) return Fail(CreateField.Content, "还没写内容呢，写点什么吧");
        if (OpenAt < MinOpen(Now())) return Fail(CreateField.OpenAt, "开启时间至少要在 1 分钟之后");
        if (OpenAt > MaxOpen(Now())) return Fail(CreateField.OpenAt, "开启时间不能超过 10 年");
        return true;
    }

    /// 封存：成功返回胶囊；校验不过或已在提交返回 null；失败抛 ApiError
    public async Task<CapsuleDetail?> Submit()
    {
        if (Submitting || !Check()) return null;
        Submitting = true;
        try
        {
            var snapshot = (Title, Content, OpenAt);
            var c = await _api.Create(Title.Trim(), Content, OpenAt, InPlaza);
            // 只清掉提交的那份草稿：提交期间用户又改了，就保留改动
            if ((Title, Content, OpenAt) == snapshot) Reset();
            return c;
        }
        catch (ApiError) { throw; }
        catch (Exception) { throw new ApiError(0, null, "封存失败，请稍后再试"); }
        finally { Submitting = false; }
    }
}

/// 凭码开启的共用逻辑（首页快速输码与开启页）：对照 react-ts 的 hooks/useCodeOpen.ts
public enum CodeState { Idle, Checking, Ok, Error }

public sealed partial class CodeOpener(ApiClient api) : ObservableObject
{
    public const string MsgFormat = "胶囊码是 8 位大写字母与数字";
    public const string MsgNotFound = "没有找到这枚胶囊，请核对胶囊码——留意 O 与 0、I 与 1";

    [ObservableProperty] private string _code = "";
    [ObservableProperty] private CodeState _state = CodeState.Idle;
    [ObservableProperty] private string _error = "";
    [ObservableProperty] private int _shake;
    private int _gen;

    public void Edited()
    {
        if (State != CodeState.Checking) { State = CodeState.Idle; Error = ""; }
    }

    /// 查到后回调 open(code, play)；play = 已开启，进详情时播开启动画
    public async Task Go(Action<string, bool> open)
    {
        var c = Code;
        if (c.Length != 8) { Fail(MsgFormat); return; }
        var my = ++_gen;
        State = CodeState.Checking; Error = "";
        try
        {
            var d = api.Capsule(c);
            await Task.Delay(420);
            var detail = await d;
            if (my != _gen) return;
            State = CodeState.Ok;
            await Task.Delay(650);
            if (my != _gen) return;
            open(detail.Code, detail.IsOpened);
            Code = ""; State = CodeState.Idle;
        }
        catch (Exception e)
        {
            if (my != _gen) return;
            Fail(e is ApiError { IsNotFound: true } ? MsgNotFound : "查询失败，请稍后再试");
        }
    }

    private void Fail(string m) { State = CodeState.Error; Error = m; Shake++; }
}
