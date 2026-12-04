import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/capsule_colors.dart';
import '../theme/tokens.dart';
import '../utils/format.dart';

class CapsuleArtwork extends StatelessWidget {
  const CapsuleArtwork({
    super.key,
    this.code,
    this.width = 240,
    this.separation = 0,
    this.letter = 0,
    this.seal = 1,
    this.cracked = false,
  });
  final String? code;
  final double width, separation, letter, seal;
  final bool cracked;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: width,
      height: width * 142 / 240,
      child: CustomPaint(
        painter: _Artwork(
          context.colors,
          context.paper,
          code,
          separation,
          letter,
          seal,
          cracked,
        ),
      ),
    ),
  );
}

class _Artwork extends CustomPainter {
  _Artwork(
    this.c,
    this.paper,
    this.code,
    this.separation,
    this.letter,
    this.seal,
    this.cracked,
  );
  final SemanticColors c;
  final bool paper, cracked;
  final String? code;
  final double separation, letter, seal;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 240, size.height / 142);
    canvas.save();
    canvas.translate(
      (size.width - 240 * scale) / 2,
      (size.height - 142 * scale) / 2,
    );
    canvas.scale(scale);
    if (paper) {
      _envelope(canvas);
    } else {
      _capsule(canvas);
    }
    canvas.restore();
  }

  Paint _stroke(Color ink, [double width = 1]) => Paint()
    ..color = ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;
  Paint _ink(Color ink) => Paint()..color = ink;
  RRect _box(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
  Path _polygon(List<Offset> points, {bool close = true}) =>
      Path()..addPolygon(points, close);
  void _rule(
    Canvas canvas,
    double x1,
    double y1,
    double x2,
    double y2,
    Color color,
  ) => canvas.drawLine(Offset(x1, y1), Offset(x2, y2), _stroke(color, 1.4));

  void _envelope(Canvas canvas) {
    final outline = c.textMuted.withValues(alpha: .63);
    final base = _box(38, 53, 164, 82, 4);
    canvas.drawRRect(base, _ink(c.surface3));
    canvas.drawRRect(base, _stroke(outline));
    final tip = 100 - separation * 92;
    final flap = _polygon([
      const Offset(38, 54),
      Offset(120, tip),
      const Offset(202, 54),
    ]);
    if (separation > .5) {
      canvas.drawPath(flap, _ink(c.capsuleSealedAccent.withValues(alpha: .45)));
      canvas.drawPath(flap, _stroke(outline));
    }
    if (letter > 0) {
      final top = 68 - 49 * letter;
      final opacity = (2 * letter).clamp(0.0, 1.0);
      final paper = _box(58, top, 124, 70, 2);
      canvas.drawRRect(paper, _ink(c.surface1.withValues(alpha: opacity)));
      canvas.drawRRect(paper, _stroke(outline.withValues(alpha: opacity * .6)));
      for (var row = 0; row < 4; row++) {
        final y = top + 15 + row * 10;
        _rule(
          canvas,
          69,
          y,
          row == 3 ? 139 : 169,
          y,
          c.capsuleSealedAccent.withValues(alpha: .42 * opacity),
        );
      }
    }
    final pocket = _polygon(const [
      Offset(38, 54),
      Offset(120, 103),
      Offset(202, 54),
      Offset(202, 135),
      Offset(38, 135),
    ]);
    canvas.drawPath(pocket, _ink(Color.alphaBlend(c.surface3, c.surface1)));
    canvas.drawPath(pocket, _stroke(outline));
    _rule(canvas, 39, 134, 103, 94, outline);
    _rule(canvas, 201, 134, 137, 94, outline);
    if (separation <= .5) {
      canvas.drawPath(flap, _ink(Color.alphaBlend(c.surface3, c.surface1)));
      canvas.drawPath(flap, _stroke(outline));
    }
    if (seal > 0) {
      final y = tip - 26 * (1 - seal);
      final r = 12 + 8 * (1 - seal);
      final opacity = (2 * seal).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(120, y),
        r,
        _ink(c.capsuleSealedAccent.withValues(alpha: opacity)),
      );
      canvas.drawCircle(
        Offset(120, y),
        8,
        _stroke(c.signalOn.withValues(alpha: .7 * opacity)),
      );
      if (cracked) {
        canvas.drawPath(
          _polygon([
            Offset(124, y - r),
            Offset(117, y - 2),
            Offset(122, y + 2),
            Offset(116, y + r),
          ], close: false),
          _stroke(c.surface1, 2),
        );
      }
    }
  }

  void _capsule(Canvas canvas) {
    final tone = CapsuleColors(code);
    final offset = separation * 21;
    canvas.drawOval(const Rect.fromLTWH(49, 117, 142, 11), _ink(tone.glow));
    if (letter > 0) {
      final top = 40 - letter * 29;
      final note = _box(100, top, 40, 63, 4);
      canvas.drawRRect(note, _ink(c.surface1));
      canvas.drawRRect(note, _stroke(tone.accent));
      for (var i = 0; i < 3; i++) {
        final y = top + 14 + i * 9;
        _rule(canvas, 107, y, i == 2 ? 126 : 133, y, c.textMuted);
      }
    }
    final left = Path()
      ..moveTo(120 - offset, 42)
      ..lineTo(60 - offset, 42)
      ..quadraticBezierTo(31 - offset, 42, 31 - offset, 72)
      ..quadraticBezierTo(31 - offset, 102, 60 - offset, 102)
      ..lineTo(120 - offset, 102)
      ..close();
    final lighting = const Rect.fromLTWH(0, 41, 240, 66);
    Shader shade(Color a, Color b) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [a, b],
    ).createShader(lighting);
    canvas.drawPath(left, Paint()..shader = shade(tone.light, tone.deep));
    for (final x in [103.0, 111.0]) {
      _rule(
        canvas,
        x - offset,
        44,
        x - offset,
        100,
        tone.deep.withValues(alpha: .55),
      );
    }
    _rule(
      canvas,
      55 - offset,
      53,
      92 - offset,
      53,
      c.surface1.withValues(alpha: .64),
    );
    final right = Path()
      ..moveTo(120 + offset, 42)
      ..lineTo(180 + offset, 42)
      ..quadraticBezierTo(209 + offset, 42, 209 + offset, 72)
      ..quadraticBezierTo(209 + offset, 102, 180 + offset, 102)
      ..lineTo(120 + offset, 102)
      ..close();
    canvas.drawPath(
      right,
      Paint()
        ..shader = shade(
          c.surface1.withValues(alpha: .78),
          tone.accent.withValues(alpha: .52),
        ),
    );
    canvas.drawPath(right, _stroke(tone.accent, 1.4));
    canvas.drawRRect(
      _box(139 + offset, 60, 44, 25, 5),
      _ink(c.surface1.withValues(alpha: .8)),
    );
    _rule(canvas, 146 + offset, 69, 176 + offset, 69, tone.deep);
    _rule(
      canvas,
      146 + offset,
      76,
      169 + offset,
      76,
      tone.deep.withValues(alpha: .65),
    );
    _rule(canvas, 137 + offset, 51, 176 + offset, 51, c.surface1);
    canvas.drawRRect(
      _box(115, 40, 10, 64, 5),
      _ink(tone.deep.withValues(alpha: seal)),
    );
    canvas.drawCircle(
      const Offset(120, 72),
      4,
      _ink(c.surface1.withValues(alpha: seal)),
    );
  }

  @override
  bool shouldRepaint(_Artwork old) =>
      c != old.c ||
      paper != old.paper ||
      code != old.code ||
      letter != old.letter ||
      seal != old.seal ||
      separation != old.separation ||
      cracked != old.cracked;
}

class CapsuleCeremony extends StatelessWidget {
  const CapsuleCeremony({
    super.key,
    required this.code,
    required this.opening,
    required this.onFinish,
  });
  final String code;
  final bool opening;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final paper = context.paper;
    final reduce = context.reduceMotion;
    return TweenAnimationBuilder<double>(
      key: ValueKey((paper, code, opening, reduce)),
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: reduce
          ? Duration.zero
          : Duration(milliseconds: opening ? 1100 : 1140),
      onEnd: onFinish,
      builder: (context, t, _) {
        double phase(double start, double end) => Curves.easeInOut.transform(
          ((t - start) / (end - start)).clamp(0.0, 1.0),
        );
        final letter = opening ? phase(.49, .96) : 1 - phase(.11, .40);
        final separation = opening ? phase(.24, .64) : 1 - phase(.36, .74);
        final seal = opening ? 1 - phase(.19, .50) : phase(.68, .98);
        final ring = opening ? phase(.30, .78) : phase(.66, .99);
        final tilt = !paper && opening && t < .26
            ? math.sin(t * 70) * .1 * (1 - t / .26)
            : 0.0;
        final tone = CapsuleColors(code);
        return Center(
          child: SizedBox(
            height: 150,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (!paper && ring > 0 && ring < 1)
                  Container(
                    width: 46 + ring * 140,
                    height: 46 + ring * 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tone.accent.withValues(alpha: (1 - ring) * .6),
                        width: 2,
                      ),
                    ),
                  ),
                Transform.rotate(
                  angle: tilt,
                  child: CapsuleArtwork(
                    code: code,
                    separation: separation,
                    letter: letter,
                    seal: seal,
                    cracked: opening && paper && t < .35,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class WaitingTrack extends StatelessWidget {
  const WaitingTrack({
    super.key,
    required this.start,
    required this.end,
    required this.now,
    required this.ink,
  });
  final String start, end;
  final DateTime now;
  final Color ink;
  @override
  Widget build(BuildContext context) {
    final a = parseIso(start);
    final b = parseIso(end);
    final duration = a == null || b == null
        ? 0
        : b.difference(a).inMilliseconds;
    final fraction = duration <= 0
        ? 0.0
        : (now.difference(a!).inMilliseconds / duration).clamp(0.0, 1.0);
    return SizedBox(
      width: double.infinity,
      height: context.paper ? 16 : 8,
      child: CustomPaint(
        painter: _Track(
          fraction,
          context.paper,
          ink,
          context.colors.borderDefault,
        ),
      ),
    );
  }
}

class _Track extends CustomPainter {
  const _Track(this.fraction, this.paper, this.ink, this.track);
  final double fraction;
  final bool paper;
  final Color ink, track;
  @override
  void paint(Canvas canvas, Size size) {
    final x = fraction * size.width;
    final paint = Paint()..strokeCap = StrokeCap.round;
    if (paper) {
      for (var i = 0; i <= 30; i++) {
        final at = size.width * i / 30;
        canvas.drawLine(
          Offset(at, i % 5 == 0 ? 1 : 7),
          Offset(at, size.height - 1),
          paint..color = at < x ? ink : track,
        );
      }
      canvas.drawCircle(Offset(x, 3), 2.5, paint..color = ink);
    } else {
      final y = size.height / 2;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        paint
          ..color = track
          ..strokeWidth = 2,
      );
      canvas.drawLine(
        Offset(0, y),
        Offset(x, y),
        paint
          ..color = ink.withValues(alpha: .33)
          ..strokeWidth = 6,
      );
      canvas.drawLine(
        Offset(0, y),
        Offset(x, y),
        paint
          ..color = ink
          ..strokeWidth = 2,
      );
      canvas.drawCircle(Offset(x, y), 3, paint);
    }
  }

  @override
  bool shouldRepaint(_Track old) =>
      old.fraction != fraction ||
      old.paper != paper ||
      old.ink != ink ||
      old.track != track;
}
