import 'dart:convert';
import 'dart:math' as math;
import 'api.dart';

String pad(int n) => n.toString().padLeft(2, '0');
String clock(DateTime t) => '${pad(t.hour)}:${pad(t.minute)}';
String full(DateTime t) =>
    '${t.year}年${t.month}月${t.day}日 星期${"一二三四五六日"[t.weekday - 1]} ${clock(t)}';
String normalize(String v) => v
    .replaceAll(RegExp('[^a-zA-Z0-9]'), '')
    .toUpperCase()
    .split('')
    .take(8)
    .join();
String clipboardCode(String text) {
  final v = text.trim();
  if (RegExp(r'^[a-zA-Z0-9]{8}$').hasMatch(v)) return v.toUpperCase();
  return RegExp(
        r'/capsules/([A-Za-z0-9]{8})(?![A-Za-z0-9])',
      ).firstMatch(v)?.group(1)?.toUpperCase() ??
      '';
}

DateTime years(DateTime t, int n) {
  final u = t.toUtc();
  final d = math.min(u.day, DateTime.utc(u.year + n, u.month + 1, 0).day);
  return DateTime.utc(
    u.year + n,
    u.month,
    d,
    u.hour,
    u.minute,
    u.second,
    u.millisecond,
    u.microsecond,
  ).toLocal();
}

const presets = ['1 分钟后', '明早 9 点', '一周后', '一个月后', '一年后', '五年后', '十年后'];
DateTime preset(int i, DateTime now) => switch (i) {
  0 => now.add(const Duration(seconds: 125)),
  1 => DateTime(now.year, now.month, now.day + 1, 9),
  2 => DateTime(now.year, now.month, now.day + 7, 9),
  3 => DateTime(now.year, now.month + 1, now.day, 9),
  4 => DateTime(now.year + 1, now.month, now.day, 9),
  5 => DateTime(now.year + 5, now.month, now.day, 9),
  _ => DateTime(now.year + 10, now.month, now.day - 1, 9),
};
String span(Duration duration) {
  final m = math.max(0, (duration.inMilliseconds / 60000).round());
  if (m < 1) return '不到 1 分钟';
  if (m < 60) return '$m 分钟';
  if (m < 1440) {
    return m % 60 != 0 && m ~/ 60 < 6
        ? '${m ~/ 60} 小时 ${m % 60} 分'
        : '${(m / 60).round()} 小时';
  }
  final days = (m / 1440).round();
  if (days < 60) return '$days 天';
  if (days < 360) return '${(days / 30.44).round()} 个月';
  var y = days ~/ 365.25;
  var months = ((days - y * 365.25) / 30.44).round();
  if (months == 12) {
    y++;
    months = 0;
  }
  return y > 0 && months > 0 ? '$y 年 $months 个月' : '${math.max(1, y)} 年';
}

bool nickValid(String s) =>
    RegExp(r'^[\p{L}\p{N}_-]{2,20}$', unicode: true).hasMatch(s.trim());
bool emailValid(String s) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s.trim());
bool passwordValid(String s) =>
    s.length >= 8 &&
    s.length <= 128 &&
    RegExp('[A-Za-z]').hasMatch(s) &&
    RegExp('[0-9]').hasMatch(s);
String iso(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
  t.millisecondsSinceEpoch,
  isUtc: true,
).toIso8601String();
String exportText(Capsule c, String format, DateTime when) {
  final stamp = iso(when);
  if (format == 'json') {
    return '${const JsonEncoder.withIndent("  ").convert({"exportedAt": stamp, "exportedBy": "Flutter", "capsule": c.raw})}\n';
  }
  String local(String raw) {
    final t = DateTime.parse(raw).toLocal();
    return '${t.year}/${t.month}/${t.day} ${clock(t)}:${pad(t.second)}（$raw）';
  }

  return [
    '# ${c.title}',
    '',
    '- 胶囊码：`${c.code}`',
    '- 创建者：${c.author}',
    '- 创建时间：${local(c.raw["createdAt"])}',
    '- 开启时间：${local(c.raw["openAt"])}',
    '- 状态：${c.opened ? "已开启" : "未开启"}',
    '- 公开到广场：${c.raw["inPlaza"] ? "是" : "否"}',
    '- 收藏数：${c.raw["favoriteCount"]}',
    '',
    '---',
    '',
    c.raw['content'] ?? '（未到开启时间，正文尚未解封。）',
    '',
    '> 由 HelloTime Pro · Flutter 桌面壳导出于 ${local(stamp)}',
    '',
  ].join('\n');
}
