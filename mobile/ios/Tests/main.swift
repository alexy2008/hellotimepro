import Foundation

var count = 0
func check(_ value: @autoclosure () -> Bool, _ name: String) {
    guard value() else { fatalError("失败：\(name)") }
    count += 1
    print("通过 · \(name)")
}

let start = DateUtil.parse("2028-02-29T19:32:00Z")!
check(DateUtil.iso(from: DateUtil.addYearsUTC(10, to: start)) == "2038-02-28T19:32:00Z", "UTC 日历年回退到二月末")
check(DateUtil.openBounds(now: start).lowerBound > start.addingTimeInterval(60), "选择器下限留出 60 秒以上")
check(DateUtil.clampOpen(start, now: start) == DateUtil.openBounds(now: start).lowerBound, "小于下限的日期被裁切")
check(DateUtil.clampOpen(DateUtil.addYearsUTC(11, to: start), now: start) == DateUtil.openBounds(now: start).upperBound, "大于上限的日期被裁切")
check(CodeUtil.normalize("plaz-a430", replacing: "PLAZ") == "PLAZA430", "小写和分隔符归一化")
check(CodeUtil.normalize("ABxyzw1234CD", replacing: "ABCD") == "XYZW1234", "在半截码中间粘贴完整码")
check(CodeUtil.normalize("ABCD1234X", replacing: "ABCD1234") == "ABCD1234", "无多余的滚动查询")
check("时间_1".validNickname && !"时间🙂".validNickname, "Unicode 昵称校验")
check("🇨🇳x".limitedScalars(2) == "🇨🇳", "标题按 Unicode 码点限制")
let stats = try JSONDecoder().decode(PlazaStats.self, from: Data(#"{"counts":{"all":0},"farthestOpenAt":null,"nextOpenAt":null}"#.utf8))
check(stats.counts["all"] == 0 && stats.farthestOpenAt == nil && stats.nextOpenAt == nil, "空广场统计可解码")

print("\(count)/\(count) 通过")
