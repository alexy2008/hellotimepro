import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../stores/auth.dart';
import '../stores/theme.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('confirm-dialog'),
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            key: const ValueKey('confirm-cancel'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const ValueKey('confirm-ok'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

String loginLocation(String target) =>
    Uri(path: '/login', queryParameters: {'redirect': target}).toString();

String authReturn(String? requested, String fallback) {
  if (requested != null &&
      (requested == '/' ||
          RegExp(
            r'^/(?:create|open|me(?:/(?:created|favorites|profile))?)$',
          ).hasMatch(requested) ||
          RegExp(
            r'^/(?:open/|create/|me/)?c/[A-Z0-9]{8}$',
          ).hasMatch(requested))) {
    return requested;
  }
  return fallback;
}

String detailLocation(BuildContext context, String code) {
  final path = GoRouterState.of(context).uri.path;
  final tab =
      [
        '/open',
        '/create',
        '/me',
      ].where((b) => path == b || path.startsWith('$b/')).firstOrNull ??
      '';
  return '$tab/c/$code';
}

Future<void> guardedTab(
  BuildContext context,
  WidgetRef ref,
  String target, {
  VoidCallback? onAllowed,
}) async {
  if ((target == '/create' || target == '/me') &&
      !ref.read(authProvider).isAuthenticated) {
    final accepted = await confirmAction(
      context,
      '请先登录',
      target == '/create' ? '登录后就可以创建胶囊。' : '登录后查看你的胶囊与收藏。',
      '去登录',
    );
    if (accepted && context.mounted) context.push(loginLocation(target));
    return;
  }
  if (onAllowed != null) {
    onAllowed();
  } else {
    context.go(target);
  }
}

class SkinSegments extends StatelessWidget {
  const SkinSegments({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelect,
    required this.tag,
    this.compact = false,
  });
  final List<(String, String)> choices;
  final String selected, tag;
  final ValueChanged<String> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final paper = context.paper;
    final radius = BorderRadius.circular(paper ? c.radiusSm : 40);
    final index = choices.indexWhere((option) => option.$1 == selected);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surface3,
        border: Border.all(color: c.borderSubtle),
        borderRadius: radius,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / choices.length;
          return Stack(
            children: [
              if (!paper && index != -1)
                AnimatedPositioned(
                  duration: context.reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: width * index,
                  top: 0,
                  bottom: 0,
                  width: width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: c.gradientBrandHero,
                      borderRadius: radius,
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final item in choices)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: item.$1 == selected,
                        identifier: '$tag-${item.$1}',
                        child: InkWell(
                          key: ValueKey('$tag-${item.$1}'),
                          borderRadius: radius,
                          onTap: () => onSelect(item.$1),
                          child: Ink(
                            decoration: BoxDecoration(
                              color: paper && item.$1 == selected
                                  ? c.signalSubtle
                                  : null,
                              borderRadius: radius,
                            ),
                            height: compact ? 32 : 40,
                            child: Center(
                              child: Text(
                                item.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: item.$1 != selected
                                      ? c.textSecondary
                                      : paper
                                      ? c.signalPrimary
                                      : c.signalOn,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class AppearanceControls extends ConsumerWidget {
  const AppearanceControls({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(themeProvider);
    final notifier = ref.read(themeProvider.notifier);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 116,
          child: SkinSegments(
            choices: const [('paper', '时笺'), ('amber', '琥珀')],
            selected: appearance.skin.name,
            onSelect: (s) => notifier.select(AppSkin.values.byName(s)),
            tag: 'skin-option',
            compact: true,
          ),
        ),
        IconButton(
          key: const ValueKey('theme-toggle'),
          tooltip: '切换明暗',
          icon: Icon(
            appearance.dark
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined,
            size: 20,
          ),
          onPressed: notifier.toggle,
        ),
      ],
    );
  }
}

class MobileShell extends ConsumerWidget {
  const MobileShell({
    super.key,
    required this.child,
    required this.location,
    this.navigation,
  });
  final Widget child;
  final String location;
  final StatefulNavigationShell? navigation;

  static const tabs = [
    ('/', Icons.grid_view_outlined, '广场', 'plaza'),
    ('/open', Icons.lock_open_outlined, '开启', 'open'),
    ('/create', Icons.add_circle_outline, '创建', 'create'),
    ('/me', Icons.person_outline, '我的', 'me'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final title = location.contains('/c/')
        ? '胶囊详情'
        : switch (location) {
            '/' => '胶囊广场',
            '/open' => '开启胶囊',
            '/create' => '写一枚胶囊',
            '/me' => '我的',
            '/me/created' => '我创建的',
            '/me/favorites' => '我收藏的',
            '/me/profile' => '账号设置',
            '/about' => '关于',
            '/login' => '欢迎回来',
            '/register' => '注册新身份',
            _ => 'HelloTime Pro',
          };
    final canBack =
        location.contains('/c/') ||
        [
          '/about',
          '/login',
          '/register',
          '/me/created',
          '/me/favorites',
          '/me/profile',
        ].contains(location);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: c.surface0,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 54,
        titleSpacing: 2,
        automaticallyImplyLeading: false,
        leading: location == '/'
            ? IconButton(
                tooltip: '关于',
                onPressed: () => context.push('/about'),
                icon: const Icon(Icons.info_outline),
              )
            : canBack
            ? BackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/'),
              )
            : const SizedBox(width: 16),
        leadingWidth: location == '/' || canBack ? 47 : 16,
        title: Text(
          title,
          style: context.heading(17),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (MediaQuery.viewInsetsOf(context).bottom > 0)
            IconButton(
              tooltip: '收起键盘',
              onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
              icon: const Icon(Icons.keyboard_hide_outlined, size: 20),
            ),
          const AppearanceControls(),
        ],
      ),
      body: SafeArea(top: false, bottom: navigation == null, child: child),
      bottomNavigationBar:
          navigation == null || MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 7),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    context.paper ? c.radiusSm : 44,
                  ),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: Border.all(color: c.borderSubtle),
                      borderRadius: BorderRadius.circular(
                        context.paper ? c.radiusSm : 44,
                      ),
                    ),
                    child: NavigationBar(
                      height: 61,
                      backgroundColor: c.surface1,
                      surfaceTintColor: Colors.transparent,
                      indicatorColor: c.signalSubtle,
                      selectedIndex: navigation!.currentIndex,
                      animationDuration: context.reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      onDestinationSelected: (i) => guardedTab(
                        context,
                        ref,
                        tabs[i].$1,
                        onAllowed: () => navigation!.goBranch(
                          i,
                          initialLocation: navigation!.currentIndex == i,
                        ),
                      ),
                      destinations: [
                        for (final tab in tabs)
                          Semantics(
                            identifier: 'tab-${tab.$4}',
                            child: NavigationDestination(
                              icon: Icon(
                                tab.$2,
                                size: 21,
                                color: c.textSecondary,
                              ),
                              selectedIcon: Icon(
                                tab.$2,
                                size: 21,
                                color: c.signalPrimary,
                              ),
                              label: tab.$3,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class ScrollPage extends StatelessWidget {
  const ScrollPage({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    child: child,
  );
}

class MobileCard extends StatelessWidget {
  const MobileCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.decoration,
  });
  final Widget child;
  final EdgeInsets padding;
  final BoxDecoration? decoration;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: decoration ?? cardDecoration(context),
    child: child,
  );
}
