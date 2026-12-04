import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers.dart';

enum AppSkin { paper, amber }

class AppearanceNotifier extends Notifier<({AppSkin skin, bool dark})> {
  @override
  ({AppSkin skin, bool dark}) build() {
    final prefs = ref.read(sharedPrefsProvider);
    return (
      skin: prefs.getString('hellotime.skin') == 'amber'
          ? AppSkin.amber
          : AppSkin.paper,
      dark: prefs.getString('hellotime.theme') == 'dark',
    );
  }

  void select(AppSkin skin) {
    state = (skin: skin, dark: state.dark);
    ref.read(sharedPrefsProvider).setString('hellotime.skin', skin.name);
  }

  void toggle() {
    state = (skin: state.skin, dark: !state.dark);
    ref
        .read(sharedPrefsProvider)
        .setString('hellotime.theme', state.dark ? 'dark' : 'light');
  }
}

final themeProvider =
    NotifierProvider<AppearanceNotifier, ({AppSkin skin, bool dark})>(
      AppearanceNotifier.new,
    );
