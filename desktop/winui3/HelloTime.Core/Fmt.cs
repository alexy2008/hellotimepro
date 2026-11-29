// ============================================================
// 时间与数字的说法：与 frontends/react-ts/src/lib/fmt.ts、swiftui 的 Fmt.swift 一致（同一套文案规则）。
// 界面上的时刻一律按本机时区显示。
// ============================================================

using System.Globalization;

namespace HelloTime.Core;

public static class Fmt
{
    public static string Pad2(int n) => n < 10 ? $"0{n}" : n.ToString();

    private static DateTime L(DateTimeOffset d) => d.ToLocalTime().DateTime;

    /// 2026.11.29
    public static string Date(DateTimeOffset d) { var x = L(d); return $"{x.Year}.{Pad2(x.Month)}.{Pad2(x.Day)}"; }

    /// 12:05 / 12:05:09
    public static string Time(DateTimeOffset d, bool seconds = false)
    {
        var x = L(d);
        return $"{Pad2(x.Hour)}:{Pad2(x.Minute)}" + (seconds ? $":{Pad2(x.Second)}" : "");
    }

    /// 2026年11月29日
    public static string Cn(DateTimeOffset d) { var x = L(d); return $"{x.Year}年{x.Month}月{x.Day}日"; }

    public static string Week(DateTimeOffset d) => "星期" + "日一二三四五六"[(int)L(d).DayOfWeek];

    /// 2026年11月29日 星期日 12:05
    public static string Full(DateTimeOffset d) => $"{Cn(d)} {Week(d)} {Time(d)}";

    public static string Num(int n) => n.ToString("N0", CultureInfo.GetCultureInfo("zh-CN"));

    /// 把一段时长说成人话：3 分钟 / 5 小时 / 12 天 / 7 个月 / 2 年 8 个月
    public static string Span(TimeSpan t)
    {
        int m = Math.Max(0, (int)Math.Round(t.TotalSeconds / 60, MidpointRounding.AwayFromZero));
        if (m < 1) return "不到 1 分钟";
        if (m < 60) return $"{m} 分钟";
        if (m < 1440)
        {
            int h = m / 60, r = m % 60;
            return r != 0 && h < 6 ? $"{h} 小时 {r} 分" : $"{(int)Math.Round(m / 60.0, MidpointRounding.AwayFromZero)} 小时";
        }
        int days = (int)Math.Round(m / 1440.0, MidpointRounding.AwayFromZero);
        if (days < 60) return $"{days} 天";
        if (days < 360) return $"{(int)Math.Round(days / 30.44, MidpointRounding.AwayFromZero)} 个月";
        int y = (int)(days / 365.25);
        int mo = (int)Math.Round((days - y * 365.25) / 30.44, MidpointRounding.AwayFromZero);
        if (mo >= 12) { y += 1; mo = 0; }
        if (y == 0) return "1 年";
        return mo != 0 ? $"{y} 年 {mo} 个月" : $"{y} 年";
    }

    public readonly record struct Countdown(bool Expired, long Total, long D, int H, int M, int S);

    public static Countdown CountdownTo(DateTimeOffset openAt, DateTimeOffset now)
    {
        long t = Math.Max(0, (long)Math.Floor((openAt - now).TotalSeconds));
        return new(openAt <= now, t, t / 86400, (int)(t % 86400 / 3600), (int)(t % 3600 / 60), (int)(t % 60));
    }

    /// 卡片上的短倒计时：2 天 3 小时 / 3 小时 12 分 / 4 分 09 秒
    public static string CdShort(DateTimeOffset openAt, DateTimeOffset now)
    {
        var c = CountdownTo(openAt, now);
        if (c.Expired) return "到点了";
        if (c.D >= 365) return Span(TimeSpan.FromSeconds(c.Total));
        if (c.D > 0) return $"{c.D} 天 {c.H} 小时";
        if (c.H > 0) return $"{c.H} 小时 {c.M} 分";
        return $"{c.M} 分 {Pad2(c.S)} 秒";
    }

    /// 等待进度 0…1：从封存到开启走了多少
    public static double Progress(DateTimeOffset created, DateTimeOffset openAt, DateTimeOffset now)
    {
        var span = (openAt - created).TotalSeconds;
        if (span <= 0) return 1;
        return Math.Clamp((now - created).TotalSeconds / span, 0, 1);
    }

    /// 往后数 n 个日历年（2 月 29 日落到不存在的年份时取当月最后一天，与服务端算法一致）；按本机日历
    public static DateTimeOffset AddCalendarYears(DateTimeOffset d, int n)
    {
        var x = L(d);
        int y = x.Year + n;
        int day = Math.Min(x.Day, DateTime.DaysInMonth(y, x.Month));
        var r = new DateTime(y, x.Month, day, x.Hour, x.Minute, x.Second, DateTimeKind.Local).AddTicks(x.Ticks % TimeSpan.TicksPerSecond);
        return new DateTimeOffset(r);
    }

    /// 导出 Markdown 用：与 JS 的 toLocaleString("zh-CN", { hour12: false }) 一致，如 2026/11/29 12:05:09
    public static string ZhLocal(DateTimeOffset d)
    {
        var x = L(d);
        return $"{x.Year}/{x.Month}/{x.Day} {Pad2(x.Hour)}:{Pad2(x.Minute)}:{Pad2(x.Second)}";
    }
}

/// 表单校验（文案与 react-ts 一致）
public static class Validate
{
    public static bool Email(string v) =>
        System.Text.RegularExpressions.Regex.IsMatch(v.Trim(), @"^[^\s@]+@[^\s@]+\.[^\s@]+$");

    public static bool Nickname(string v)
    {
        var t = v.Trim();
        var n = new StringInfo(t).LengthInTextElements;
        return n is >= 2 and <= 20 && t.All(c => char.IsLetterOrDigit(c) || c == '_' || c == '-');
    }

    public static bool Password(string v) =>
        v.Length >= 8 && v.Any(c => c < 128 && char.IsLetter(c)) && v.Any(char.IsDigit);

    public const string NicknameMsg = "昵称需为 2–20 个字符：字母、数字、下划线或连字符";
    public const string PasswordMsg = "密码至少 8 位，且同时包含字母和数字";

    /// 后端的字段错误（422 details / 409）映射到表单字段；没有字段时落到 "form"
    public static Dictionary<string, string> FieldErrors(Exception e)
    {
        if (e is not ApiError a) return new() { ["form"] = "网络异常，请稍后再试" };
        var o = new Dictionary<string, string>();
        foreach (var d in a.Details) o[d.Field] = d.Message;
        if (o.Count == 0) o["form"] = a.Message;
        return o;
    }
}
