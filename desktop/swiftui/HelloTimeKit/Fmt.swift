// ============================================================
// 时间与数字的说法：与 frontends/react-ts/src/lib/fmt.ts 一致（同一套文案规则）。
// ============================================================

import Foundation

public enum Fmt {
    private static let cal = Calendar(identifier: .gregorian)

    public static func pad2(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    /// 2026.11.29
    public static func date(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!).\(pad2(c.month!)).\(pad2(c.day!))"
    }
    /// 12:05 / 12:05:09
    public static func time(_ d: Date, seconds: Bool = false) -> String {
        let c = cal.dateComponents([.hour, .minute, .second], from: d)
        return "\(pad2(c.hour!)):\(pad2(c.minute!))" + (seconds ? ":\(pad2(c.second!))" : "")
    }
    public static func dateTime(_ d: Date) -> String { "\(date(d)) \(time(d))" }
    /// 2026年11月29日
    public static func cn(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)年\(c.month!)月\(c.day!)日"
    }
    public static func week(_ d: Date) -> String {
        let w = ["日", "一", "二", "三", "四", "五", "六"]
        return "星期" + w[cal.component(.weekday, from: d) - 1]
    }
    /// 2026年11月29日 星期日 12:05
    public static func full(_ d: Date) -> String { "\(cn(d)) \(week(d)) \(time(d))" }
    public static func num(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "zh_CN")
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    /// 把一段时长说成人话：3 分钟 / 5 小时 / 12 天 / 7 个月 / 2 年 8 个月
    public static func span(_ seconds: TimeInterval) -> String {
        let m = max(0, Int((seconds / 60).rounded()))
        if m < 1 { return "不到 1 分钟" }
        if m < 60 { return "\(m) 分钟" }
        if m < 1440 {
            let h = m / 60, r = m % 60
            return r != 0 && h < 6 ? "\(h) 小时 \(r) 分" : "\(Int((Double(m) / 60).rounded())) 小时"
        }
        let days = Int((Double(m) / 1440).rounded())
        if days < 60 { return "\(days) 天" }
        if days < 360 { return "\(Int((Double(days) / 30.44).rounded())) 个月" }
        var y = Int(Double(days) / 365.25)
        var mo = Int(((Double(days) - Double(y) * 365.25) / 30.44).rounded())
        if mo >= 12 { y += 1; mo = 0 }
        if y == 0 { return "1 年" }
        return mo != 0 ? "\(y) 年 \(mo) 个月" : "\(y) 年"
    }

    public struct Countdown: Equatable, Sendable {
        public let expired: Bool
        public let total: Int
        public let d: Int, h: Int, m: Int, s: Int
    }

    public static func countdown(to openAt: Date, now: Date = .now) -> Countdown {
        let t = max(0, Int(floor(openAt.timeIntervalSince(now))))
        return Countdown(expired: openAt <= now, total: t, d: t / 86400, h: t % 86400 / 3600, m: t % 3600 / 60, s: t % 60)
    }

    /// 卡片上的短倒计时：2 天 3 小时 / 3 小时 12 分 / 4 分 09 秒
    public static func cdShort(_ openAt: Date, now: Date = .now) -> String {
        let c = countdown(to: openAt, now: now)
        if c.expired { return "到点了" }
        if c.d >= 365 { return span(TimeInterval(c.total)) }
        if c.d > 0 { return "\(c.d) 天 \(c.h) 小时" }
        if c.h > 0 { return "\(c.h) 小时 \(c.m) 分" }
        return "\(c.m) 分 \(pad2(c.s)) 秒"
    }

    /// 等待进度 0…1：从封存到开启走了多少
    public static func progress(created: Date, openAt: Date, now: Date = .now) -> Double {
        let span = openAt.timeIntervalSince(created)
        if span <= 0 { return 1 }
        return min(1, max(0, now.timeIntervalSince(created) / span))
    }

    /// 往后数 n 个日历年（2 月 29 日落到不存在的年份时取当月最后一天，与服务端算法一致）
    public static func addCalendarYears(_ d: Date, _ n: Int) -> Date {
        var c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: d)
        let day = c.day!
        c.year! += n
        c.day = 1
        let firstOfMonth = cal.date(from: c)!
        let maxDay = cal.range(of: .day, in: .month, for: firstOfMonth)!.count
        c.day = min(day, maxDay)
        return cal.date(from: c)!
    }

    /// 导出 Markdown 用：与 JS 的 toLocaleString("zh-CN", { hour12: false }) 一致，如 2026/11/29 12:05:09
    public static func zhLocal(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)
        return "\(c.year!)/\(c.month!)/\(c.day!) \(pad2(c.hour!)):\(pad2(c.minute!)):\(pad2(c.second!))"
    }
}
