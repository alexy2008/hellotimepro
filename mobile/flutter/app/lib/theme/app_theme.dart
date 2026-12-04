import 'package:flutter/material.dart';
import '../stores/theme.dart';
import 'tokens.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors(this.colors, this.skin);
  final SemanticColors colors;
  final AppSkin skin;

  @override
  AppColors copyWith({SemanticColors? colors, AppSkin? skin}) =>
      AppColors(colors ?? this.colors, skin ?? this.skin);

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      other is AppColors ? other : this;
}

extension AppColorsX on BuildContext {
  SemanticColors get colors => Theme.of(this).extension<AppColors>()!.colors;
  bool get paper =>
      Theme.of(this).extension<AppColors>()!.skin == AppSkin.paper;
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
  TextStyle heading(double size) => TextStyle(
    color: colors.textPrimary,
    fontSize: size,
    fontWeight: FontWeight.w700,
    fontFamilyFallback: paper ? AppFont.display : const [],
  );
}

ThemeData buildAppTheme(AppSkin skin, bool dark) {
  final c = skin == AppSkin.paper
      ? (dark ? paperDark : paperLight)
      : (dark ? amberDark : amberLight);
  final brightness = dark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.signalPrimary,
    onPrimary: c.signalOn,
    secondary: c.brandPrimary,
    onSecondary: c.brandOn,
    error: c.dangerSolid,
    onError: c.signalOn,
    surface: c.surface1,
    onSurface: c.textPrimary,
    surfaceContainerHighest: c.surface3,
    onSurfaceVariant: c.textSecondary,
    outline: c.borderDefault,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: c.surface0,
    canvasColor: c.surface0,
    extensions: [AppColors(c, skin)],
    dividerColor: c.borderSubtle,
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(c.radiusLg),
      ),
    ),
    textTheme: base.textTheme.apply(
      bodyColor: c.textPrimary,
      displayColor: c.textPrimary,
    ),
  );
}
