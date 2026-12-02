import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:animations/animations.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart';
import 'core/api.dart';
import 'core/catalog.dart';
import 'core/format.dart';
import 'core/writer.dart';
import 'session.dart';
import 'spiral.dart';
import 'visual.dart';
part 'shell.dart';
part 'catalog.dart';
part 'account.dart';
part 'compose.dart';
part 'detail.dart';
part 'tour.dart';

final env = Platform.environment;
final touring = kDebugMode && (env['HT_SNAPSHOT_DIR'] ?? '').isNotEmpty;
final nav = GlobalKey<NavigatorState>();
final workspaceNav = GlobalKey<NavigatorState>();
final messenger = GlobalKey<ScaffoldMessengerState>();
final shellKey = GlobalKey<ShellState>();
final screenCapture = GlobalKey();
final detailCapture = GlobalKey();
final appKey = GlobalKey<_TimeSand>();
final detailKey = GlobalKey<DetailState>();
final composeKey = GlobalKey<ComposeState>();
final accountKey = GlobalKey<AccountState>();
const pages = ['首页', '胶囊广场', '写一枚', '开启胶囊', '关于', '我创建的', '我收藏的', '账号设置'];
const icons = [
  Icons.home_outlined,
  Icons.grid_view_rounded,
  Icons.edit_outlined,
  Icons.key_outlined,
  Icons.info_outline,
  Icons.inventory_2_outlined,
  Icons.favorite_border,
  Icons.manage_accounts_outlined,
];
void toast(String message) {
  messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> copyCode(String code) async {
  await Clipboard.setData(ClipboardData(text: code));
  toast('已复制胶囊码 $code');
}

Future<ui.Image> capture(GlobalKey key, double ratio) async {
  await WidgetsBinding.instance.endOfFrame;
  final render =
      key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (render == null) throw const ApiError(0, '当前画面尚未就绪');
  return render.toImage(pixelRatio: ratio);
}

Future<Uint8List> png(GlobalKey key, double ratio) async {
  final image = await capture(key, ratio);
  try {
    return (await image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  local = await LocalFiles.open(touring);
  writer = Writer(api);
  api.tokensChanged = local.saveTokens;
  hazeProgram = await ui.FragmentProgram.fromAsset('shaders/haze.frag');
  await windowManager.waitUntilReadyToShow(
    const WindowOptions(
      size: Size(1280, 820),
      minimumSize: Size(410, 500),
      center: true,
      title: '时砂 · HelloTime Pro',
      titleBarStyle: TitleBarStyle.hidden,
    ),
    () async {
      if (touring) await windowManager.setAlwaysOnTop(true);
      await windowManager.show();
      await windowManager.focus();
    },
  );
  runApp(ProviderScope(child: TimeSand(key: appKey)));
}

class TimeSand extends StatefulWidget {
  const TimeSand({super.key});
  @override
  State<TimeSand> createState() => _TimeSand();
}

class _TimeSand extends State<TimeSand> with SingleTickerProviderStateMixin {
  late String appearance =
      (touring ? env['HT_SNAPSHOT_APPEARANCE'] : null) ??
      local.prefs['appearance'] ??
      'system';
  late final t = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  ui.Image? old;
  Offset origin = Offset.zero;
  bool switching = false;
  Future<void> theme(String mode, [Offset? from]) async {
    if (switching) return;
    switching = true;
    try {
      final reducedMotion =
          screenCapture.currentContext != null &&
          reduced(screenCapture.currentContext!);
      if (!reducedMotion) old = await capture(screenCapture, 1);
      origin = from ?? const Offset(92, 740);
      t.value = 0;
      setState(() => appearance = mode);
      local.prefs['appearance'] = mode;
      await local.write('settings', local.prefs);
      if (old != null) {
        await t.forward();
        final img = old;
        setState(() => old = null);
        WidgetsBinding.instance.addPostFrameCallback((_) => img?.dispose());
      }
    } finally {
      switching = false;
    }
  }

  @override
  void dispose() {
    t.dispose();
    old?.dispose();
    super.dispose();
  }

  ThemeData scheme(bool d) {
    final cs =
        ColorScheme.fromSeed(
          seedColor: sand,
          brightness: d ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: d ? const Color(0xfff2bf6b) : const Color(0xff845615),
          tertiary: d ? const Color(0xffa3bcff) : const Color(0xff3654a0),
          surface: d ? const Color(0xff261f18) : const Color(0xfffaf6ef),
          onSurface: d ? const Color(0xfff2ebe1) : const Color(0xff30291e),
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      fontFamily: 'Noto Sans SC',
      scaffoldBackgroundColor: cs.surface,
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        isDense: true,
      ),
    );
  }

  @override
  Widget build(BuildContext c) => MaterialApp(
    navigatorKey: nav,
    scaffoldMessengerKey: messenger,
    title: '时砂',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: scheme(false),
    darkTheme: scheme(true),
    themeAnimationDuration: Duration.zero,
    themeMode: switch (appearance) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    builder: (c, child) {
      final media = MediaQuery.of(c);
      final disabled = switch (env['HT_MOTION']) {
        'reduced' => true,
        'full' => false,
        _ => media.disableAnimations,
      };
      return MediaQuery(
        data: media.copyWith(disableAnimations: disabled),
        child: RepaintBoundary(
          key: screenCapture,
          child: Stack(
            fit: StackFit.expand,
            children: [
              child!,
              if (old != null)
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: t,
                    builder: (c, _) => ClipPath(
                      clipper: _Reveal(origin, t.value),
                      child: RawImage(image: old, fit: BoxFit.fill),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
    home: Shell(key: shellKey),
  );
}

class _Reveal extends CustomClipper<Path> {
  final Offset o;
  final double t;
  _Reveal(this.o, this.t);
  @override
  Path getClip(Size s) => Path.combine(
    PathOperation.difference,
    Path()..addRect(Offset.zero & s),
    Path()..addOval(
      Rect.fromCircle(
        center: o,
        radius: (s.longestSide + o.distance) * Curves.easeOut.transform(t),
      ),
    ),
  );
  @override
  bool shouldReclip(_Reveal old) => true;
}

Widget title(String s, {double size = 28}) => Text(
  s,
  style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, height: 1.3),
);
Widget btn(String s, VoidCallback? f, {IconData? icon, bool filled = false}) =>
    filled
    ? FilledButton.icon(
        onPressed: f,
        icon: icon == null ? null : Icon(icon, size: 18),
        label: Text(s),
      )
    : FilledButton.tonalIcon(
        onPressed: f,
        icon: icon == null ? null : Icon(icon, size: 18),
        label: Text(s),
      );
Widget line(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(
    children: [
      Text(label),
      const SizedBox(width: 16),
      Expanded(child: Text(value, textAlign: TextAlign.end)),
    ],
  ),
);
Widget view(List<Widget> children, {double width = 1180}) => ListView(
  padding: const EdgeInsets.fromLTRB(28, 24, 28, 42),
  children: [
    Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  ],
);
Widget columns(BuildContext c, Widget left, Widget right, {int flex = 1}) =>
    LayoutBuilder(
      builder: (c, b) => b.maxWidth < 900
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [left, gap, right],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: flex, child: left),
                const SizedBox(width: 18),
                Expanded(child: right),
              ],
            ),
    );
Widget avatar(String id, {double size = 34}) => Builder(
  builder: (c) => CircleAvatar(
    radius: size / 2,
    backgroundColor: primary(c).withValues(alpha: .15),
    child: SvgPicture.asset(
      'assets/avatars/$id.svg',
      width: size * .65,
      height: size * .65,
      colorFilter: ColorFilter.mode(primary(c), BlendMode.srcIn),
    ),
  ),
);
Widget failed(Object e, VoidCallback retry) => Panel(
  Column(
    children: [
      Icon(Icons.cloud_off_outlined, size: 42),
      gap,
      Text('$e'),
      TextButton(onPressed: retry, child: const Text('重试')),
    ],
  ),
);

class Load<T> extends StatelessWidget {
  final Future<T> future;
  final Widget Function(T) data;
  final VoidCallback retry;
  const Load(this.future, this.data, this.retry, {super.key});
  @override
  Widget build(BuildContext c) => FutureBuilder<T>(
    future: future,
    builder: (c, s) {
      if (s.connectionState != ConnectionState.done) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(34),
            child: CircularProgressIndicator(),
          ),
        );
      }
      if (s.hasError) return failed(s.error!, retry);
      return data(s.data as T);
    },
  );
}
