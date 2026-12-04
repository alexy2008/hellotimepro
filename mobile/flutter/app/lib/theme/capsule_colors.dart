import 'dart:math' as math;
import 'package:flutter/painting.dart';

class CapsuleColors {
  CapsuleColors(String? code) {
    var hash = 0x811c9dc5;
    for (final unit in code?.codeUnits ?? const <int>[]) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    final hue = code == null || code.isEmpty ? 68 : hash % 360;
    final secondary = code == null || code.isEmpty
        ? 300
        : (hue + 40 + ((hash >> 9) % 41)) % 360;
    light = _oklch(.84, .14, hue);
    deep = _oklch(.63, .19, hue);
    accent = _oklch(.78, .13, secondary);
    glow = _oklch(.72, .17, hue).withValues(alpha: .34);
  }
  late final Color light, deep, accent, glow;

  static Color _oklch(double l, double chroma, int hue) {
    final angle = hue * math.pi / 180;
    final a = chroma * math.cos(angle), b = chroma * math.sin(angle);
    double cube(double v) => v * v * v;
    final x = cube(l + .3963377774 * a + .2158037573 * b);
    final y = cube(l - .1055613458 * a - .0638541728 * b);
    final z = cube(l - .0894841775 * a - 1.291485548 * b);
    int channel(double value) {
      final n = value.clamp(0.0, 1.0);
      return (255 *
              (n <= .0031308 ? 12.92 * n : 1.055 * math.pow(n, 1 / 2.4) - .055))
          .round();
    }

    return Color.fromARGB(
      255,
      channel(4.0767416621 * x - 3.3077115913 * y + .2309699292 * z),
      channel(-1.2684380046 * x + 2.6097574011 * y - .3413193965 * z),
      channel(-.0041960863 * x - .7034186147 * y + 1.7076147010 * z),
    );
  }
}
