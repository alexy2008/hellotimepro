import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'core/format.dart';
import 'visual.dart';

const anchorNames = [
  '1 分钟',
  '1 小时',
  '1 天',
  '1 周',
  '1 个月',
  '半年',
  '1 年',
  '3 年',
  '5 年',
  '10 年',
];
List<double> _anchors(DateTime now) => [
  60,
  3600,
  86400,
  604800,
  2592000,
  15724800,
  for (final y in [1, 3, 5, 10])
    years(now, y).difference(now).inSeconds.toDouble(),
];
double _position(DateTime at, DateTime now) {
  final a = _anchors(now);
  final s = at.difference(now).inSeconds.clamp(60, a.last);
  for (int i = 1; i < a.length; i++) {
    if (s <= a[i]) {
      return (i - 1 + math.log(s / a[i - 1]) / math.log(a[i] / a[i - 1])) / 9;
    }
  }
  return 1;
}

Offset _point(double p) {
  final a = p * 4.5 * math.pi - math.pi / 2;
  final r = 24 + 104 * p;
  return Offset(160 + r * math.cos(a), 160 + r * math.sin(a));
}

class TimeSpiral extends StatefulWidget {
  final DateTime at;
  final ValueChanged<DateTime> change;
  const TimeSpiral({super.key, required this.at, required this.change});
  @override
  State<TimeSpiral> createState() => _Spiral();
}

class _Spiral extends State<TimeSpiral> with SingleTickerProviderStateMixin {
  late final controller = AnimationController.unbounded(vsync: this);
  late double pos = _position(widget.at, DateTime.now());
  bool calendar = false;
  int? selected;
  double velocity = 0;
  Duration last = Duration.zero;
  bool animatingPreset = false;
  final focus = FocusNode();
  final stopwatch = Stopwatch()..start();
  @override
  void initState() {
    super.initState();
    controller.addListener(() {
      if (animatingPreset) {
        setState(() => pos = controller.value.clamp(0, 1));
      } else {
        setPos(controller.value);
      }
    });
  }

  @override
  void didUpdateWidget(TimeSpiral old) {
    super.didUpdateWidget(old);
    if (old.at != widget.at && !controller.isAnimating) {
      pos = _position(widget.at, DateTime.now());
    }
  }

  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  DateTime atPosition(double value) {
    final p = value.clamp(0.0, 1.0);
    final now = DateTime.now();
    final a = _anchors(now);
    final idx = (p * 9).floor().clamp(0, 8);
    final seconds = (a[idx] * math.pow(a[idx + 1] / a[idx], p * 9 - idx))
        .round()
        .clamp(61, a.last.toInt() - 300);
    return now.add(Duration(seconds: seconds));
  }

  void setPos(double value) {
    final p = value.clamp(0.0, 1.0);
    setState(() {
      pos = p;
      selected = null;
    });
    widget.change(atPosition(p));
  }

  void manual(DateTime v) {
    final n = DateTime.now();
    final us = v.millisecondsSinceEpoch.clamp(
      n.add(const Duration(seconds: 61)).millisecondsSinceEpoch,
      years(n, 10).millisecondsSinceEpoch,
    );
    controller.stop();
    setState(() {
      animatingPreset = false;
      selected = null;
    });
    widget.change(DateTime.fromMillisecondsSinceEpoch(us));
  }

  Future<void> glide() async {
    animatingPreset = false;
    controller.value = pos;
    try {
      if (velocity.abs() > .08) {
        await controller
            .animateWith(FrictionSimulation(.025, pos, velocity.clamp(-2, 2)))
            .orCancel;
      }
      if (!mounted) return;
      final anchor = (pos * 9).round() / 9;
      if ((anchor - pos).abs() < .03) {
        await controller
            .animateWith(
              SpringSimulation(
                const SpringDescription(mass: 1, stiffness: 160, damping: 22),
                pos,
                anchor,
                0,
              ),
            )
            .orCancel;
      }
    } on TickerCanceled {
      return;
    }
  }

  void project(Offset local, double width, {bool initial = false}) {
    var nearest = pos;
    var dist = double.infinity;
    for (var i = 0; i <= 800; i++) {
      final p = i / 800;
      if (!initial && (p - pos).abs() > .09) continue;
      final d = (_point(p) - local * (320 / width)).distanceSquared;
      if (d < dist) {
        nearest = p;
        dist = d;
      }
    }
    final now = stopwatch.elapsed;
    final dt = (now - last).inMicroseconds / 1e6;
    if (dt > .001) velocity = (nearest - pos) / dt;
    last = now;
    setPos(nearest);
  }

  void choose(int i) {
    final now = DateTime.now();
    final target = preset(i, now);
    controller.stop();
    animatingPreset = true;
    controller.value = pos;
    setState(() => selected = i);
    widget.change(target);
    controller.animateTo(
      _position(target, now),
      duration: Duration(milliseconds: reduced(context) ? 1 : 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext c) {
    final n = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '选一个开启的时刻',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const Text('沿着时间螺旋拨动那粒沙：越往外，睡得越久。'),
        gap,
        Wrap(
          spacing: 24,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              slider: true,
              label: '开启时间',
              container: true,
              value: full(widget.at),
              increasedValue: full(atPosition(pos + .005)),
              decreasedValue: full(atPosition(pos - .005)),
              onIncrease: () => setPos(pos + .005),
              onDecrease: () => setPos(pos - .005),
              child: Focus(
                focusNode: focus,
                onKeyEvent: (_, e) {
                  if (e is KeyUpEvent) return KeyEventResult.ignored;
                  final k = e.logicalKey;
                  final v = {
                    LogicalKeyboardKey.arrowRight: pos + .005,
                    LogicalKeyboardKey.arrowUp: pos + .005,
                    LogicalKeyboardKey.arrowDown: pos - .005,
                    LogicalKeyboardKey.arrowLeft: pos - .005,
                    LogicalKeyboardKey.pageUp: ((pos * 9).floor() + 1) / 9,
                    LogicalKeyboardKey.pageDown: ((pos * 9).ceil() - 1) / 9,
                    LogicalKeyboardKey.home: 0.0,
                    LogicalKeyboardKey.end: 1.0,
                  }[k];
                  if (v == null) return KeyEventResult.ignored;
                  controller.stop();
                  setPos(v);
                  return KeyEventResult.handled;
                },
                child: Listener(
                  onPointerSignal: (e) {
                    if (e is PointerScrollEvent) {
                      GestureBinding.instance.pointerSignalResolver.register(
                        e,
                        (_) {
                          controller.stop();
                          setPos(pos + (e.scrollDelta.dy < 0 ? 0.005 : -.005));
                        },
                      );
                    }
                  },
                  child: GestureDetector(
                    onPanDown: (e) {
                      focus.requestFocus();
                      controller.stop();
                      animatingPreset = false;
                      velocity = 0;
                      last = stopwatch.elapsed;
                      project(e.localPosition, 260, initial: true);
                    },
                    onPanUpdate: (e) => project(e.localPosition, 260),
                    onPanEnd: (_) => glide(),
                    child: CustomPaint(
                      size: const Size.square(260),
                      painter: _Coil(pos, primary(c)),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 230,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Hourglass(height: 58, progress: pos),
                  Text(
                    '沉睡 ${span(widget.at.difference(n))} 后开启',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 19,
                    ),
                  ),
                  Text(full(widget.at)),
                  TextButton(
                    onPressed: () => setState(() => calendar = !calendar),
                    child: const Text('微调日期时间 ▾'),
                  ),
                ],
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (int i = 0; i < presets.length; i++)
              FilterChip(
                label: Text(presets[i]),
                selected: selected == i,
                onSelected: (_) => choose(i),
              ),
          ],
        ),
        if (calendar)
          SizedBox(
            width: 340,
            child: Column(
              children: [
                CalendarDatePicker(
                  key: ValueKey(widget.at.month),
                  initialDate: widget.at.isBefore(n) ? n : widget.at,
                  firstDate: DateTime(n.year, n.month, n.day),
                  lastDate: years(n, 10),
                  onDateChanged: (d) => manual(
                    DateTime(
                      d.year,
                      d.month,
                      d.day,
                      widget.at.hour,
                      widget.at.minute,
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final minutes in [-60, -5, 5, 60])
                      TextButton(
                        onPressed: () =>
                            manual(widget.at.add(Duration(minutes: minutes))),
                        child: Text(
                          {-60: '−时', -5: '−分', 5: '+分', 60: '+时'}[minutes]!,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Coil extends CustomPainter {
  final double pos;
  final Color color;
  _Coil(this.pos, this.color);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 320);
    final path = Path(), active = Path();
    for (int i = 0; i <= 800; i++) {
      final pt = _point(i / 800);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
        active.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
        if (i / 800 <= pos) active.lineTo(pt.dx, pt.dy);
      }
    }
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color.withValues(alpha: .26);
    c.drawPath(path, p);
    c.drawPath(
      active,
      p
        ..color = color
        ..strokeWidth = 3,
    );
    for (int i = 0; i < 10; i++) {
      final pt = _point(i / 9);
      c.drawCircle(pt, 3, p..style = PaintingStyle.fill);
      final t = TextPainter(
        text: TextSpan(
          text: anchorNames[i],
          style: TextStyle(
            fontFamily: 'Noto Sans SC',
            fontSize: 10,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(c, pt + const Offset(4, 3));
    }
    final pt = _point(pos);
    c.drawCircle(pt, 12, p..color = color.withValues(alpha: .2));
    c.drawCircle(pt, 6, p..color = color);
    final t = TextPainter(
      text: TextSpan(
        text: '此刻',
        style: TextStyle(
          fontFamily: 'Noto Sans SC',
          fontSize: 12,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(c, Offset(160 - t.width / 2, 154));
  }

  @override
  bool shouldRepaint(_Coil old) => pos != old.pos || color != old.color;
}
