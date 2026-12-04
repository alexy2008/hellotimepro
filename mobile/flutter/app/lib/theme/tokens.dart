// 由 scripts/gen-tokens.mjs 根据 2.0 语义令牌与 v2 头像目录生成。
import 'package:flutter/material.dart';

abstract final class AppSize {
  static const double fsXs = 12.5;
  static const double fsSm = 13.5;
  static const double fsBase = 15;
  static const double fsLg = 17;
  static const double fsXl = 20;
  static const double fs2xl = 26;
  static const double fs3xl = 30;
  static const double fs4xl = 46;
}

abstract final class AppFont {
  static const regular = FontWeight.w400;
  static const medium = FontWeight.w500;
  static const semibold = FontWeight.w600;
  static const bold = FontWeight.w700;
  static const display = ['Songti SC', 'Noto Serif CJK SC', 'serif'];
  static const mono = ['SF Mono', 'monospace'];
}

class SemanticColors {
  const SemanticColors({
    required this.surface0,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.borderDefault,
    required this.borderSubtle,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textDisabled,
    required this.textLink,
    required this.signalPrimary,
    required this.signalSubtle,
    required this.signalOn,
    required this.brandPrimary,
    required this.brandSubtle,
    required this.brandOn,
    required this.accentPrimary,
    required this.successFg,
    required this.successBg,
    required this.dangerFg,
    required this.dangerBg,
    required this.dangerSolid,
    required this.capsuleSealedAccent,
    required this.capsuleOpenedAccent,
    required this.favoriteActive,
    required this.favoriteInactive,
    required this.gradientBrandHero,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
  });

  final Color surface0;
  final Color surface1;
  final Color surface2;
  final Color surface3;
  final Color borderDefault;
  final Color borderSubtle;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textDisabled;
  final Color textLink;
  final Color signalPrimary;
  final Color signalSubtle;
  final Color signalOn;
  final Color brandPrimary;
  final Color brandSubtle;
  final Color brandOn;
  final Color accentPrimary;
  final Color successFg;
  final Color successBg;
  final Color dangerFg;
  final Color dangerBg;
  final Color dangerSolid;
  final Color capsuleSealedAccent;
  final Color capsuleOpenedAccent;
  final Color favoriteActive;
  final Color favoriteInactive;
  final LinearGradient gradientBrandHero;
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
}

const paperLight = SemanticColors(
  surface0: Color(0xFFf3efe5),
  surface1: Color(0xFFfaf7f0),
  surface2: Color(0xFFfaf7f0),
  surface3: Color(0xFFeae4d6),
  borderDefault: Color(0x3d1d1b18),
  borderSubtle: Color(0x1c1d1b18),
  borderStrong: Color(0x3d1d1b18),
  textPrimary: Color(0xFF1d1b18),
  textSecondary: Color(0xFF4c4841),
  textMuted: Color(0xFF736d62),
  textDisabled: Color(0xFF736d62),
  textLink: Color(0xFF28516c),
  signalPrimary: Color(0xFFc13a25),
  signalSubtle: Color(0x14c13a25),
  signalOn: Color(0xFFf3efe5),
  brandPrimary: Color(0xFFc13a25),
  brandSubtle: Color(0x14c13a25),
  brandOn: Color(0xFFfff6ea),
  accentPrimary: Color(0xFF94701f),
  successFg: Color(0xFF2e6a54),
  successBg: Color(0x1a2e6a54),
  dangerFg: Color(0xFFc13a25),
  dangerBg: Color(0x14c13a25),
  dangerSolid: Color(0xFFc13a25),
  capsuleSealedAccent: Color(0xFFc13a25),
  capsuleOpenedAccent: Color(0xFF28516c),
  favoriteActive: Color(0xFFc13a25),
  favoriteInactive: Color(0xFF736d62),
  gradientBrandHero: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1d1b18), Color(0xFF1d1b18)],
  ),
  radiusSm: 4,
  radiusMd: 8,
  radiusLg: 8,
);

const paperDark = SemanticColors(
  surface0: Color(0xFF131210),
  surface1: Color(0xFF1c1a17),
  surface2: Color(0xFF1c1a17),
  surface3: Color(0xFF0d0c0b),
  borderDefault: Color(0x38ece5d6),
  borderSubtle: Color(0x1aece5d6),
  borderStrong: Color(0x38ece5d6),
  textPrimary: Color(0xFFece5d6),
  textSecondary: Color(0xFFb9b1a1),
  textMuted: Color(0xFF8c8577),
  textDisabled: Color(0xFF8c8577),
  textLink: Color(0xFF8fb6d1),
  signalPrimary: Color(0xFFe2573c),
  signalSubtle: Color(0x21e2573c),
  signalOn: Color(0xFF171512),
  brandPrimary: Color(0xFFe2573c),
  brandSubtle: Color(0x21e2573c),
  brandOn: Color(0xFFfff6ea),
  accentPrimary: Color(0xFFd6b36a),
  successFg: Color(0xFF84c2a8),
  successBg: Color(0x1f84c2a8),
  dangerFg: Color(0xFFe2573c),
  dangerBg: Color(0x21e2573c),
  dangerSolid: Color(0xFFe2573c),
  capsuleSealedAccent: Color(0xFFe2573c),
  capsuleOpenedAccent: Color(0xFF8fb6d1),
  favoriteActive: Color(0xFFe2573c),
  favoriteInactive: Color(0xFF8c8577),
  gradientBrandHero: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFece5d6), Color(0xFFece5d6)],
  ),
  radiusSm: 4,
  radiusMd: 8,
  radiusLg: 8,
);

const amberLight = SemanticColors(
  surface0: Color(0xFFfaf5ea),
  surface1: Color(0xFFfffdf7),
  surface2: Color(0xf5ffffff),
  surface3: Color(0xb8ffffff),
  borderDefault: Color(0x424a3478),
  borderSubtle: Color(0x214a3478),
  borderStrong: Color(0x424a3478),
  textPrimary: Color(0xFF221a3a),
  textSecondary: Color(0xFF5a5378),
  textMuted: Color(0xFF837d9e),
  textDisabled: Color(0xFF837d9e),
  textLink: Color(0xFF0b8fb3),
  signalPrimary: Color(0xFFb45f06),
  signalSubtle: Color(0x1fe8870e),
  signalOn: Color(0xFF2b1500),
  brandPrimary: Color(0xFFe8870e),
  brandSubtle: Color(0x1fe8870e),
  brandOn: Color(0xFF2b1500),
  accentPrimary: Color(0xFF5b46e5),
  successFg: Color(0xFF188a4d),
  successBg: Color(0x1c188a4d),
  dangerFg: Color(0xFFd6403f),
  dangerBg: Color(0x1ad6403f),
  dangerSolid: Color(0xFFd6403f),
  capsuleSealedAccent: Color(0xFFb45f06),
  capsuleOpenedAccent: Color(0xFF188a4d),
  favoriteActive: Color(0xFFe0335f),
  favoriteInactive: Color(0xFF837d9e),
  gradientBrandHero: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFffdc85), Color(0xFFffae45), Color(0xFFff7b4a)],
  ),
  radiusSm: 12,
  radiusMd: 18,
  radiusLg: 26,
);

const amberDark = SemanticColors(
  surface0: Color(0xFF080b1a),
  surface1: Color(0xFF131734),
  surface2: Color(0xdb1b2044),
  surface3: Color(0x0bffffff),
  borderDefault: Color(0x2effffff),
  borderSubtle: Color(0x17ffffff),
  borderStrong: Color(0x2effffff),
  textPrimary: Color(0xFFeef0fb),
  textSecondary: Color(0xFFabb2d1),
  textMuted: Color(0xFF767ea3),
  textDisabled: Color(0xFF767ea3),
  textLink: Color(0xFF62d6f5),
  signalPrimary: Color(0xFFffc875),
  signalSubtle: Color(0x21ffb648),
  signalOn: Color(0xFF2b1500),
  brandPrimary: Color(0xFFffb648),
  brandSubtle: Color(0x21ffb648),
  brandOn: Color(0xFF2b1500),
  accentPrimary: Color(0xFF9b8cff),
  successFg: Color(0xFF4fdc8f),
  successBg: Color(0x214fdc8f),
  dangerFg: Color(0xFFff7a70),
  dangerBg: Color(0x21ff7a70),
  dangerSolid: Color(0xFFff7a70),
  capsuleSealedAccent: Color(0xFFffc875),
  capsuleOpenedAccent: Color(0xFF4fdc8f),
  favoriteActive: Color(0xFFff6f91),
  favoriteInactive: Color(0xFF767ea3),
  gradientBrandHero: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFffdc85), Color(0xFFffae45), Color(0xFFff7b4a)],
  ),
  radiusSm: 12,
  radiusMd: 18,
  radiusLg: 26,
);

const avatarColors = {
  'neo': Color(0xFF4a7c59),
  'specter': Color(0xFF7a6a9c),
  'glyph': Color(0xFF2f607f),
  'pulse': Color(0xFFb24a5c),
  'circuit': Color(0xFF3b7c76),
  'nova': Color(0xFFb07f24),
  'oracle': Color(0xFF444f92),
  'drift': Color(0xFF66757f),
  'echo': Color(0xFFa3613a),
  'void': Color(0xFF3a3944),
};
