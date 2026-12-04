import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'router.dart';
import 'stores/providers.dart';
import 'stores/theme.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
      child: const HelloTimeApp(),
    ),
  );
}

class HelloTimeApp extends ConsumerWidget {
  const HelloTimeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(themeProvider);
    return MaterialApp.router(
      title: 'HelloTime Pro',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(appearance.skin, appearance.dark),
      themeAnimationDuration: Duration.zero,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
