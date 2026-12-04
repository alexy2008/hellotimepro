import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import '../utils/format.dart';

class HtDateTimePicker extends StatefulWidget {
  const HtDateTimePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  @override
  State<HtDateTimePicker> createState() => _HtDateTimePickerState();
}

class _HtDateTimePickerState extends State<HtDateTimePicker> {
  final _panel = GlobalKey();
  bool _expanded = false, _minute = false;
  int? _previousMinute;
  DateTime? _dragSelection;
  late DateTime _month = DateTime(widget.value.year, widget.value.month);
  DateTime get value => widget.value.toLocal();

  @override
  void didUpdateWidget(HtDateTimePicker old) {
    super.didUpdateWidget(old);
    if (_expanded &&
        (old.value.year != value.year || old.value.month != value.month)) {
      _month = DateTime(value.year, value.month);
    }
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      if (_expanded) _month = DateTime(value.year, value.month);
    });
    if (_expanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _panel.currentContext;
        if (mounted && ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: .06,
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 235),
          );
        }
      });
    }
  }

  void _choose(DateTime date) => widget.onChanged(clampOpening(date));
  void _day(DateTime date) {
    final picked = clampOpening(
      DateTime(
        date.year,
        date.month,
        date.day,
        value.hour,
        value.minute,
        value.second,
      ),
    );
    setState(() => _month = DateTime(picked.year, picked.month));
    widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = DateTime.now();
    final low = now.add(const Duration(seconds: 75));
    final high = latestOpening(
      now,
    ).subtract(const Duration(minutes: 1)).toLocal();
    final paper = context.paper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Semantics(
          identifier: 'create-openat',
          child: InkWell(
            key: const ValueKey('create-openat'),
            borderRadius: BorderRadius.circular(c.radiusSm),
            onTap: _toggle,
            child: Ink(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surface3,
                border: Border.all(color: c.borderSubtle),
                borderRadius: BorderRadius.circular(c.radiusSm),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          formatDisplay(value),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          formatDistance(value),
                          style: TextStyle(color: c.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    color: c.signalPrimary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_expanded) ...[
          Text(
            paper ? '时间标尺' : '十年星轨',
            key: _panel,
            style: TextStyle(
              color: c.signalPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          _timeline(low, high),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: [
                for (var year = low.year; year <= high.year; year++)
                  HtButton(
                    label: '$year',
                    size: HtSize.sm,
                    variant: value.year == year
                        ? HtVariant.primary
                        : HtVariant.ghost,
                    onPressed: () => _day(
                      DateTime(
                        year,
                        value.month,
                        math.min(
                          value.day,
                          DateTime(year, value.month + 1, 0).day,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _calendar(low, high),
          if (!paper) _clock(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (label, minutes) in const [('−1时', -60), ('−1分', -1)])
                HtButton(
                  label: label,
                  size: HtSize.sm,
                  variant: HtVariant.ghost,
                  onPressed: () =>
                      _choose(value.add(Duration(minutes: minutes))),
                ),
              Text(
                '${pad2(value.hour)}:${pad2(value.minute)}',
                style: TextStyle(
                  color: c.signalPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final (label, minutes) in const [('+1分', 1), ('+1时', 60)])
                HtButton(
                  label: label,
                  size: HtSize.sm,
                  variant: HtVariant.ghost,
                  onPressed: () =>
                      _choose(value.add(Duration(minutes: minutes))),
                ),
            ],
          ),
          HtButton(
            key: const ValueKey('openat-confirm'),
            label: '就这一刻',
            fullWidth: true,
            onPressed: _toggle,
          ),
        ],
      ],
    );
  }

  Widget _timeline(DateTime low, DateTime high) => LayoutBuilder(
    builder: (context, box) {
      final span = high.difference(low).inSeconds;
      final fraction = (value.difference(low).inSeconds / span).clamp(0.0, 1.0);
      void pick(double x) => _day(
        low.add(
          Duration(
            seconds: (span * ((x - 8) / (box.maxWidth - 16)).clamp(0.0, 1.0))
                .round(),
          ),
        ),
      );
      final c = context.colors;
      return Semantics(
        identifier: context.paper ? 'paper-ruler' : 'amber-orbit',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (event) => pick(event.localPosition.dx),
          onHorizontalDragUpdate: (event) => pick(event.localPosition.dx),
          child: SizedBox(
            width: double.infinity,
            height: 36,
            child: CustomPaint(
              painter: _TimelinePainter(
                context.paper,
                fraction,
                c.borderDefault,
                c.signalPrimary,
                c.accentPrimary,
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _calendar(DateTime low, DateTime high) {
    final c = context.colors;
    final lastDay = DateTime(_month.year, _month.month + 1, 0).day;
    final offset = _month.weekday - 1;
    final rows = (offset + lastDay + 6) ~/ 7;
    final minMonth = DateTime(low.year, low.month),
        maxMonth = DateTime(high.year, high.month);
    return Semantics(
      identifier: 'openat-calendar',
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: '上个月',
                onPressed: _month.isAfter(minMonth)
                    ? () => setState(
                        () => _month = DateTime(_month.year, _month.month - 1),
                      )
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '${_month.year} 年 ${_month.month} 月',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              IconButton(
                tooltip: '下个月',
                onPressed: _month.isBefore(maxMonth)
                    ? () => setState(
                        () => _month = DateTime(_month.year, _month.month + 1),
                      )
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final day in ['一', '二', '三', '四', '五', '六', '日'])
                Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
          for (var row = 0; row < rows; row++)
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: _calendarCell(
                      row * 7 + col - offset + 1,
                      lastDay,
                      low,
                      high,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _calendarCell(int n, int lastDay, DateTime low, DateTime high) {
    if (n < 1 || n > lastDay) return const SizedBox(height: 38);
    final c = context.colors;
    final date = DateTime(_month.year, _month.month, n);
    final enabled =
        !date.isBefore(DateUtils.dateOnly(low)) &&
        !date.isAfter(DateUtils.dateOnly(high));
    final selected = DateUtils.isSameDay(date, value);
    final radius = BorderRadius.circular(context.paper ? c.radiusSm : 40);
    return Semantics(
      label: '${date.month} 月 $n 日',
      selected: selected,
      button: true,
      child: InkWell(
        onTap: enabled ? () => _day(date) : null,
        borderRadius: radius,
        child: Ink(
          height: 38,
          decoration: BoxDecoration(
            color: selected ? c.signalSubtle : null,
            border: selected ? Border.all(color: c.signalPrimary) : null,
            borderRadius: radius,
          ),
          child: Center(
            child: Text(
              '$n',
              style: TextStyle(
                color: selected
                    ? c.signalPrimary
                    : enabled
                    ? c.textPrimary
                    : c.textMuted.withValues(alpha: .5),
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _clock() {
    final c = context.colors;
    const width = 185.0, center = width / 2;
    void choose(Offset point) {
      final current = _dragSelection ?? value;
      final angle = math.atan2(point.dx - center, center - point.dy);
      final fraction = (angle / (2 * math.pi) + 1) % 1;
      final minute = (fraction * 60).round() % 60;
      final hour = (fraction * 12).round() % 12 + current.hour ~/ 12 * 12;
      final previous = _previousMinute;
      final selected = !_minute
          ? DateTime(
              current.year,
              current.month,
              current.day,
              hour,
              current.minute,
            )
          : previous == null
          ? DateTime(
              current.year,
              current.month,
              current.day,
              current.hour,
              minute,
            )
          : current.add(Duration(minutes: (minute - previous + 90) % 60 - 30));
      _dragSelection = clampOpening(selected);
      _previousMinute = _minute ? minute : null;
      widget.onChanged(_dragSelection!);
    }

    void finish() => setState(() {
      _minute = true;
      _previousMinute = null;
      _dragSelection = null;
    });
    return Column(
      spacing: 8,
      children: [
        Wrap(
          spacing: 7,
          children: [
            HtButton(
              label: '时 ${pad2(value.hour)}',
              variant: _minute ? HtVariant.ghost : HtVariant.primary,
              size: HtSize.sm,
              onPressed: () => setState(() => _minute = false),
            ),
            HtButton(
              label: '分 ${pad2(value.minute)}',
              variant: _minute ? HtVariant.primary : HtVariant.ghost,
              size: HtSize.sm,
              onPressed: () => setState(() => _minute = true),
            ),
            HtButton(
              label: value.hour < 12 ? '上午' : '下午',
              variant: HtVariant.ghost,
              size: HtSize.sm,
              onPressed: () => _choose(
                DateTime(
                  value.year,
                  value.month,
                  value.day,
                  (value.hour + 12) % 24,
                  value.minute,
                ),
              ),
            ),
          ],
        ),
        Semantics(
          identifier: 'amber-clock',
          label: '琥珀时钟表盘',
          child: GestureDetector(
            key: const ValueKey('amber-clock'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (e) {
              choose(e.localPosition);
              finish();
            },
            onPanStart: (e) => choose(e.localPosition),
            onPanUpdate: (e) => choose(e.localPosition),
            onPanEnd: (_) => finish(),
            onPanCancel: finish,
            child: SizedBox.square(
              dimension: width,
              child: CustomPaint(
                painter: _ClockPainter(
                  value,
                  _minute,
                  c.surface3,
                  c.textSecondary,
                  c.borderDefault,
                  c.signalPrimary,
                  c.accentPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelinePainter extends CustomPainter {
  const _TimelinePainter(
    this.paper,
    this.fraction,
    this.border,
    this.accent,
    this.highlight,
  );
  final bool paper;
  final double fraction;
  final Color border, accent, highlight;
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width - 16;
    final y = size.height / 2;
    if (paper) {
      for (var i = 0; i <= 20; i++) {
        final x = 8 + width * i / 20;
        final tick = i % 5 == 0 ? 8.0 : 4.0;
        canvas.drawLine(
          Offset(x, y - tick),
          Offset(x, y + tick),
          Paint()..color = border,
        );
      }
    } else {
      final path = Path()
        ..moveTo(8, y + 6)
        ..quadraticBezierTo(size.width / 2, -4, size.width - 8, y + 6);
      final paint = Paint()
        ..color = highlight
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (final metric in path.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += 7) {
          canvas.drawPath(metric.extractPath(at, at + 3), paint);
        }
      }
    }
    final dot = Offset(
      8 + width * fraction,
      paper ? y : y + 6 - 2 * (y + 10) * fraction * (1 - fraction),
    );
    canvas.drawCircle(dot, 10, Paint()..color = accent.withValues(alpha: .18));
    canvas.drawCircle(dot, 5.5, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_TimelinePainter old) =>
      old.paper != paper || old.fraction != fraction || old.accent != accent;
}

class _ClockPainter extends CustomPainter {
  const _ClockPainter(
    this.date,
    this.minutes,
    this.surface,
    this.text,
    this.border,
    this.accent,
    this.highlight,
  );
  final DateTime date;
  final bool minutes;
  final Color surface, text, border, accent, highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), r = size.width / 2 - 2;
    canvas.drawCircle(center, r, Paint()..color = surface);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = highlight
        ..style = PaintingStyle.stroke,
    );
    Offset point(double turns, double radius) {
      final angle = turns * math.pi * 2;
      return center + Offset(math.sin(angle), -math.cos(angle)) * radius;
    }

    for (var i = 0; i < 60; i++) {
      final mark = i % 5 == 0;
      canvas.drawLine(
        point(i / 60, r - 3),
        point(i / 60, r - (mark ? 9 : 6)),
        Paint()..color = mark ? accent : border,
      );
    }
    void label(String value, Offset position) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(color: text, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        position - Offset(painter.width / 2, painter.height / 2),
      );
    }

    for (var i = 1; i <= 12; i++) {
      label('$i', point(i / 12, r - 17));
    }
    label('${date.day}', center + const Offset(42, 0));
    final hour = (date.hour % 12 + date.minute / 60) / 12;
    canvas.drawLine(
      center,
      point(hour, 44),
      Paint()
        ..color = minutes ? highlight : accent
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      center,
      point(date.minute / 60, 60),
      Paint()
        ..color = minutes ? accent : text
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(center, 4, Paint()..color = highlight);
  }

  @override
  bool shouldRepaint(_ClockPainter old) =>
      old.date != date ||
      old.minutes != minutes ||
      old.surface != surface ||
      old.accent != accent;
}
