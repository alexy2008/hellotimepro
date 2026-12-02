import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'core/api.dart';
import 'core/format.dart';

const sand = Color(0xffbc873c);
Color ink(BuildContext c) => Theme.of(c).colorScheme.tertiary;
Color primary(BuildContext c) => Theme.of(c).colorScheme.primary;
bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
bool reduced(BuildContext c) => MediaQuery.disableAnimationsOf(c);
TextStyle number(double size, {Color? color}) => TextStyle(
  fontFamily: 'Space Grotesk',
  fontFamilyFallback: const ['Noto Sans SC'],
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: color,
);
const gap = SizedBox(height: 14);

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  const Panel(
    this.child, {
    super.key,
    this.padding = const EdgeInsets.all(20),
    this.tint,
  });
  @override
  Widget build(BuildContext c) {
    final radius = BorderRadius.circular(20);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color:
                tint ??
                (dark(c) ? const Color(0x12fff4e4) : const Color(0x8afffdf7)),
            borderRadius: radius,
            border: Border.all(
              color: Theme.of(
                c,
              ).colorScheme.outlineVariant.withValues(alpha: .38),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

late ui.FragmentProgram hazeProgram;

class Haze extends StatefulWidget {
  const Haze({super.key});
  @override
  State<Haze> createState() => _Haze();
}

class _Haze extends State<Haze> with SingleTickerProviderStateMixin {
  late final tick = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 65),
  )..repeat();
  late final shader = hazeProgram.fragmentShader();
  @override
  void dispose() {
    tick.dispose();
    shader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => RepaintBoundary(
    child: CustomPaint(painter: _Mist(shader, tick, dark(c), reduced(c))),
  );
}

class _Mist extends CustomPainter {
  final ui.FragmentShader shader;
  final Animation<double> t;
  final bool dark, still;
  _Mist(this.shader, this.t, this.dark, this.still)
    : super(repaint: still ? null : t);
  @override
  void paint(Canvas c, Size s) {
    shader
      ..setFloat(0, s.width)
      ..setFloat(1, s.height)
      ..setFloat(2, still ? 0 : t.value * math.pi * 2)
      ..setFloat(3, dark ? 1 : 0);
    c.drawRect(Offset.zero & s, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_Mist old) => dark != old.dark || still != old.still;
}

class Hourglass extends StatefulWidget {
  final Capsule? capsule;
  final double height, progress;
  final bool opened;
  const Hourglass({
    super.key,
    this.capsule,
    this.height = 100,
    this.progress = .5,
    this.opened = false,
  });
  @override
  State<Hourglass> createState() => _Hourglass();
}

class _Hourglass extends State<Hourglass> with SingleTickerProviderStateMixin {
  late final tick = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat();
  @override
  void dispose() {
    tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => RepaintBoundary(
    child: SizedBox(
      height: widget.height,
      width: widget.height * .76,
      child: CustomPaint(
        painter: GlassPainter(
          tick,
          widget.capsule,
          widget.progress,
          widget.opened,
          primary(c),
          ink(c),
          reduced(c),
        ),
      ),
    ),
  );
}

class GlassPainter extends CustomPainter {
  final Animation<double> tick;
  final Capsule? capsule;
  final double progress;
  final bool opened, still;
  final Color sand, ink;
  GlassPainter(
    this.tick,
    this.capsule,
    this.progress,
    this.opened,
    this.sand,
    this.ink,
    this.still,
  ) : super(repaint: still ? null : tick);
  @override
  void paint(Canvas c, Size s) {
    final now = DateTime.now();
    final left = capsule?.at.difference(now).inSeconds ?? 86400;
    glass(
      c,
      s.center(Offset.zero),
      s.height / 107,
      capsule?.progress(now) ?? progress,
      capsule?.opened ?? opened,
      still ? 0 : tick.value,
      sand,
      ink,
      near: left < 10800,
      urgent: left < 3600,
    );
  }

  @override
  bool shouldRepaint(GlassPainter old) => true;
}

void glass(
  Canvas c,
  Offset center,
  double scale,
  double progress,
  bool opened,
  double time,
  Color sand,
  Color ink, {
  bool near = false,
  bool urgent = false,
}) {
  final p = opened ? 1.0 : progress.clamp(0.0, 1.0);
  final tone = opened ? ink : sand;
  final path = Path()
    ..moveTo(12, 8)
    ..cubicTo(12, 30, 27, 42, 27, 50)
    ..cubicTo(27, 58, 12, 70, 12, 92)
    ..lineTo(48, 92)
    ..cubicTo(48, 70, 33, 58, 33, 50)
    ..cubicTo(33, 42, 48, 30, 48, 8)
    ..close();
  c.save();
  c.translate(center.dx, center.dy);
  c.scale(scale);
  c.translate(-30, -50);
  final paint = Paint();
  if (near && !opened) {
    c.drawPath(
      path,
      paint
        ..color = sand.withValues(
          alpha: .18 + .12 * (1 + math.sin(time * math.pi * 4)) / 2,
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
  }
  paint.maskFilter = null;
  c.drawPath(path, paint..color = tone.withValues(alpha: .13));
  c.save();
  c.clipPath(path);
  paint.shader = ui.Gradient.linear(const Offset(0, 8), const Offset(0, 92), [
    Color.lerp(tone, const Color(0xffffdf9d), .45)!,
    tone,
  ]);
  final y = 50 - 30 * (1 - p);
  if (!opened) {
    c.drawPath(
      Path()
        ..moveTo(0, y)
        ..lineTo(26, y)
        ..lineTo(30, y + 5 * (1 - p))
        ..lineTo(34, y)
        ..lineTo(60, y)
        ..lineTo(60, 51)
        ..lineTo(0, 51)
        ..close(),
      paint..color = Colors.white,
    );
  }
  final h = 30 * p;
  c.drawPath(
    Path()
      ..moveTo(0, 92)
      ..lineTo(0, 92 - h * .55)
      ..quadraticBezierTo(30, 92 - h * 1.35, 60, 92 - h * .55)
      ..lineTo(60, 92)
      ..close(),
    paint,
  );
  paint.shader = null;
  if (!opened) {
    final bottom = 92 - h * .95;
    c.drawLine(
      const Offset(30, 50),
      Offset(30, bottom),
      paint
        ..color = tone.withValues(alpha: .55)
        ..strokeWidth = .55,
    );
    for (var i = 0; i < 16; i++) {
      final z = (time * (urgent ? 9 : 4) + i * .618) % 1;
      c.drawCircle(
        Offset(30 + math.sin(i * 10) * .65, 50 + z * (bottom - 50)),
        .48,
        paint..color = tone,
      );
    }
  }
  c.restore();
  c.drawPath(
    path,
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..color = tone.withValues(alpha: .65),
  );
  c.drawPath(
    Path()
      ..moveTo(15.5, 14)
      ..cubicTo(16, 27, 22, 37, 25, 43)
      ..moveTo(15.5, 86)
      ..cubicTo(16, 75, 20, 65, 24, 58),
    paint
      ..color = Colors.white.withValues(alpha: .5)
      ..strokeWidth = 1.2,
  );
  paint
    ..style = PaintingStyle.fill
    ..color = tone.withValues(alpha: .82);
  for (final x in [7.0, 50.8]) {
    c.drawRect(Rect.fromLTWH(x, 8, 2.2, 84), paint);
  }
  for (final y in [if (!opened) 2.0, 92.0]) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(5, y, 50, 6),
        const Radius.circular(2),
      ),
      paint,
    );
  }
  if (opened) {
    for (var i = 0; i < 6; i++) {
      final z = (time + i / 6) % 1;
      c.drawCircle(
        Offset(30 + math.sin(z * 7 + i) * 10, 21 - z * 23),
        1.6 * (1 - z),
        paint..color = ink.withValues(alpha: 1 - z),
      );
    }
  }
  c.restore();
}

class Tilt extends StatefulWidget {
  final Widget child;
  const Tilt(this.child, {super.key});
  @override
  State<Tilt> createState() => _Tilt();
}

class _Tilt extends State<Tilt> {
  Offset? pos;
  @override
  Widget build(BuildContext c) => LayoutBuilder(
    builder: (c, b) {
      final p = pos ?? Offset.zero;
      return MouseRegion(
        onHover: (e) {
          if (!reduced(c)) {
            setState(
              () => pos = Offset(
                e.localPosition.dx / b.maxWidth * 2 - 1,
                (e.localPosition.dy / 120 * 2 - 1).clamp(-1, 1),
              ),
            );
          }
        },
        onExit: (_) => setState(() => pos = null),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .001)
            ..rotateX(-p.dy * .045)
            ..rotateY(p.dx * .055),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: pos == null
                  ? null
                  : RadialGradient(
                      center: Alignment(p.dx, p.dy),
                      radius: 1,
                      colors: [
                        primary(c).withValues(alpha: .12),
                        Colors.transparent,
                      ],
                    ),
            ),
            child: widget.child,
          ),
        ),
      );
    },
  );
}

class Moment extends StatefulWidget {
  final Capsule capsule;
  final bool opening;
  final VoidCallback done;
  const Moment(
    this.capsule, {
    super.key,
    required this.opening,
    required this.done,
  });
  @override
  State<Moment> createState() => _Moment();
}

class _Moment extends State<Moment> with SingleTickerProviderStateMixin {
  late final t = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.opening ? 4000 : 3500),
  );
  List<Offset> targets = [];
  Size? measured;
  int revision = 0;
  bool started = false;
  late final spring = SpringSimulation(
    const SpringDescription(mass: 1, stiffness: 110, damping: 13),
    0,
    1,
    0,
  );
  @override
  void dispose() {
    revision++;
    t.dispose();
    super.dispose();
  }

  void start() {
    if (started || !mounted) return;
    started = true;
    if (reduced(context)) t.duration = const Duration(milliseconds: 280);
    t.forward().whenCompleteOrCancel(() {
      if (mounted && t.isCompleted) widget.done();
    });
  }

  Future<void> sample(TextPainter painter, Size size) async {
    final gen = ++revision;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, Offset.zero);
    final pic = recorder.endRecording();
    final img = await pic.toImage(
      size.width.ceil().clamp(1, 4096),
      size.height.ceil().clamp(1, 4096),
    );
    pic.dispose();
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = img.width, h = img.height;
    img.dispose();
    if (!mounted || gen != revision || data == null) return;
    final points = <Offset>[];
    final Uint8List bytes = data.buffer.asUint8List();
    for (var y = 1; y < h; y += 2) {
      for (var x = 1; x < w; x += 2) {
        if (bytes[(y * w + x) * 4 + 3] > 100) {
          points.add(Offset(x.toDouble(), y.toDouble()));
        }
      }
    }
    setState(() => targets = points);
    start();
  }

  @override
  Widget build(BuildContext c) => LayoutBuilder(
    builder: (c, b) {
      final text = letterText(c, widget.capsule);
      final p = TextPainter(
        text: text,
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(c),
      )..layout(maxWidth: b.maxWidth);
      final size = Size(
        b.maxWidth,
        widget.opening ? math.max(300, p.height) : 300,
      );
      if (measured != size) {
        measured = size;
        if (widget.opening) {
          sample(p, size);
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) => start());
        }
      }
      return GestureDetector(
        onTap: widget.opening ? widget.done : null,
        child: AnimatedBuilder(
          animation: t,
          builder: (c, _) => SizedBox.fromSize(
            size: size,
            child: Stack(
              children: [
                if (reduced(c))
                  Opacity(
                    opacity: t.value,
                    child: widget.opening
                        ? RichText(
                            text: text,
                            textScaler: MediaQuery.textScalerOf(c),
                          )
                        : const Center(
                            child: Icon(Icons.hourglass_full, size: 72),
                          ),
                  )
                else
                  CustomPaint(
                    size: size,
                    painter: _Grains(
                      t.value,
                      widget.opening,
                      targets,
                      primary(c),
                      ink(c),
                      spring,
                    ),
                  ),
                if (widget.opening && t.value < .85)
                  const Positioned(
                    bottom: 8,
                    right: 10,
                    child: Text('点击任意处跳过', style: TextStyle(fontSize: 12)),
                  ),
                if (!widget.opening && t.value > .78)
                  Center(
                    child: Text(
                      '封',
                      style: TextStyle(
                        color: primary(c),
                        fontSize: 56,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                if (widget.opening && t.value > .91)
                  Opacity(
                    opacity: ((t.value - .91) / .09).clamp(0, 1),
                    child: RichText(
                      text: text,
                      textScaler: MediaQuery.textScalerOf(c),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

TextSpan letterText(BuildContext c, Capsule cap) => TextSpan(
  style: TextStyle(
    fontFamily: 'Noto Sans SC',
    color: ink(c),
    fontSize: 17,
    height: 1.75,
  ),
  children: [
    TextSpan(
      text: '胶囊已开启    ${cap.code}\n\n',
      style: number(13, color: ink(c)),
    ),
    TextSpan(
      text: '${cap.title}\n',
      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
    ),
    TextSpan(
      text: '来自 ${cap.author} · 封存于 ${full(cap.created)}\n\n',
      style: const TextStyle(fontSize: 12),
    ),
    TextSpan(text: cap.raw['content'] ?? ''),
  ],
);

final _paper = List<Offset>.generate(900, (i) {
  return Offset(_sandRandom.nextDouble(), _sandRandom.nextDouble());
});
final _sandRandom = math.Random(781);

class _Grains extends CustomPainter {
  final double t;
  final bool opening;
  final List<Offset> targets;
  final Color sand, ink;
  final SpringSimulation spring;
  _Grains(this.t, this.opening, this.targets, this.sand, this.ink, this.spring);
  @override
  void paint(Canvas c, Size s) {
    final center = Offset(s.width / 2, math.min(s.height, 350) / 2);
    final paint = Paint();
    double phase(double a, double b) => ((t - a) / (b - a)).clamp(0, 1);
    if (opening) {
      if (t < .48) {
        c.save();
        c.translate(center.dx, center.dy);
        c.rotate(spring.x(phase(.10, .4) * .8) * math.pi);
        final fade = 1 - phase(.32, .48);
        glass(
          c,
          Offset.zero,
          1.8,
          1,
          false,
          t,
          sand.withValues(alpha: fade),
          ink,
        );
        c.restore();
        c.drawCircle(
          center + Offset(0, 65 * phase(0, .1)),
          2,
          paint..color = sand,
        );
      }
      final g = phase(.32, .92);
      if (g == 0) return;
      final stride = math.max(1, (targets.length / 12000).ceil());
      for (var i = 0; i < targets.length; i += stride) {
        final r = (i * 7.39) % 74;
        final a = i * 2.399 + g * 3.3;
        final start =
            center + Offset(math.cos(a) * r, math.sin(a) * r * (1 + g));
        final v = Curves.easeInOut.transform(
          ((g - (i % 7) * .012) / .925).clamp(0, 1),
        );
        final pt = Offset.lerp(start, targets[i], v)!;
        c.drawCircle(
          pt,
          1.1,
          paint
            ..color = Color.lerp(
              sand,
              ink,
              v,
            )!.withValues(alpha: 1 - phase(.92, 1)),
        );
      }
    } else {
      final fall = phase(.04, .54);
      final flip = spring.x(phase(.50, .84) * .85);
      c.save();
      c.translate(center.dx, center.dy + 24);
      c.rotate(flip * math.pi);
      if (t < .79) {
        glass(c, Offset.zero, 1.55, fall, false, t, sand, ink);
      } else {
        c.rotate(-flip * math.pi);
        glass(c, Offset.zero, 1.55, phase(.79, 1) * .14, false, t, sand, ink);
      }
      c.restore();
      if (t < .19) {
        final alpha = 1 - phase(.015, .19);
        final rect = Rect.fromCenter(
          center: center - const Offset(0, 62),
          width: math.min(s.width * .8, 360),
          height: 142,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          paint
            ..color = Color.lerp(
              sand,
              const Color(0xfff4dbae),
              .65,
            )!.withValues(alpha: alpha),
        );
        for (var i = 1; i < 6; i++) {
          final y = rect.top + i * 20;
          c.drawLine(
            Offset(rect.left + 15, y),
            Offset(rect.right - 20, y),
            paint..color = sand.withValues(alpha: alpha * .6),
          );
        }
      }
      if (t < .54) {
        for (var i = 0; i < 900; i++) {
          final x = _paper[i].dx;
          final y = _paper[i].dy;
          final k = Curves.easeIn.transform(
            ((fall - y * .14) / .86).clamp(0, 1),
          );
          final src =
              center +
              Offset(
                (x - .5) * math.min(s.width * .8, 360),
                (y - .5) * 140 - 65,
              );
          final target = center + Offset((x - .5) * 38, 67 + y * 16);
          c.drawCircle(
            Offset.lerp(src, target, k)! +
                Offset(
                  math.sin(k * math.pi) * (x - .5) * 65,
                  -math.sin(k * math.pi) * 42,
                ),
            1.9,
            paint..color = sand,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Grains old) => true;
}
