// 通用格式化：倒计时 / 时间 / ISO 互转 / 距离文案。
// = React utils/format.ts + SwiftUI DateUtil.swift。

String pad2(int n) => n.toString().padLeft(2, '0');

class Countdown {
  final bool expired;
  final int totalSeconds;
  final int days;
  final int hours;
  final int minutes;
  final int seconds;
  const Countdown({
    required this.expired,
    required this.totalSeconds,
    required this.days,
    required this.hours,
    required this.minutes,
    required this.seconds,
  });
}

DateTime? parseIso(String iso) => DateTime.tryParse(iso)?.toLocal();

Countdown countdownToIso(String iso, [DateTime? now]) {
  final target = DateTime.tryParse(iso);
  if (target == null) {
    return const Countdown(
      expired: true,
      totalSeconds: 0,
      days: 0,
      hours: 0,
      minutes: 0,
      seconds: 0,
    );
  }
  return countdownTo(target, now);
}

Countdown countdownTo(DateTime target, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final diffSec = target.difference(n).inSeconds;
  final diff = diffSec < 0 ? 0 : diffSec;
  return Countdown(
    expired: !target.isAfter(n),
    totalSeconds: diff,
    days: diff ~/ 86400,
    hours: (diff % 86400) ~/ 3600,
    minutes: (diff % 3600) ~/ 60,
    seconds: diff % 60,
  );
}

/// "2026年06月21日 14:30"（24h），= zh-CN toLocaleString。
String fmtDateTime(String iso) {
  final d = parseIso(iso);
  if (d == null) return iso;
  return '${d.year}年${pad2(d.month)}月${pad2(d.day)}日 ${pad2(d.hour)}:${pad2(d.minute)}';
}

String fmtDate(String iso) {
  final d = parseIso(iso);
  if (d == null) return iso;
  return '${d.year}年${pad2(d.month)}月${pad2(d.day)}日';
}

/// DateTime → ISO（UTC，提交用）。
String isoFrom(DateTime d) => d.toUtc().toIso8601String();

/// 距离开启的人话（对齐 React DateTimePicker.formatDistance：分钟向上取整）。
String formatDistance(DateTime target, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final diffMs = target.difference(n).inMilliseconds;
  if (diffMs <= 0) return '已到开启时间';
  final minutes = (diffMs / 60000).ceil();
  if (minutes < 60) return '约 $minutes 分钟后';
  final hours = (minutes / 60).floor();
  if (hours < 24) return '约 $hours 小时后';
  final days = (hours / 24).floor();
  if (days < 30) return '约 $days 天后';
  final months = (days / 30).floor();
  if (months < 12) return '约 $months 个月后';
  final years = (days / 365).floor();
  return '约 $years 年后';
}

/// "2026年6月21日 14:30" 触发按钮展示（非零填充月/日，贴近 React formatDisplay）。
String formatDisplay(DateTime d) =>
    '${d.year}年${d.month}月${d.day}日 ${pad2(d.hour)}:${pad2(d.minute)}';

DateTime latestOpening(DateTime now) {
  final utc = now.toUtc();
  final year = utc.year + 10;
  final day = utc.day.clamp(1, DateTime.utc(year, utc.month + 1, 0).day);
  return DateTime.utc(
    year,
    utc.month,
    day,
    utc.hour,
    utc.minute,
    utc.second,
    utc.millisecond,
    utc.microsecond,
  );
}

bool validOpening(DateTime value, DateTime now) =>
    value.isAfter(now.add(const Duration(seconds: 60))) &&
    !value.isAfter(latestOpening(now));

DateTime clampOpening(DateTime value, [DateTime? now]) {
  final current = now ?? DateTime.now();
  final min = current.add(const Duration(seconds: 75));
  final max = latestOpening(current).subtract(const Duration(minutes: 1));
  return (value.isBefore(min)
          ? min
          : value.isAfter(max)
          ? max
          : value)
      .toLocal();
}

String limitScalars(String value, int limit) =>
    String.fromCharCodes(value.runes.take(limit));
String normalizeCapsuleCode(String value) =>
    value.replaceAll(RegExp('[^a-zA-Z0-9]'), '').toUpperCase().substringSafe(8);

extension on String {
  String substringSafe(int limit) =>
      length > limit ? substring(0, limit) : this;
}

bool validNickname(String value) =>
    value.runes.length >= 2 &&
    value.runes.length <= 20 &&
    RegExp(r'^[\p{L}\p{N}_-]+$', unicode: true).hasMatch(value);

const _webBase = String.fromEnvironment(
  'WEB_BASE_URL',
  defaultValue: 'http://localhost:7173',
);
String capsuleShareUrl(String code) =>
    '${_webBase.replaceFirst(RegExp(r'/+$'), '')}/capsules/$code';

bool validNewPassword(String value) =>
    value.runes.length >= 8 &&
    value.runes.length <= 128 &&
    RegExp('[a-zA-Z]').hasMatch(value) &&
    RegExp('[0-9]').hasMatch(value);
