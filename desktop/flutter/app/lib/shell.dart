part of 'main.dart';

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => ShellState();
}

class ShellState extends ConsumerState<Shell>
    with tray.TrayListener, WindowListener {
  int page = 0, revision = 0;
  bool collapsed = local.prefs['collapsed'] == true,
      trayOn = local.prefs['tray'] != false,
      ready = false;
  Json? health;
  Timer? poll;
  String? receipt;
  bool trayInstalled = false;
  String get backend {
    final list = (health?['stack']?['items'] as List?) ?? [];
    return list.where((x) => x['role'] == 'framework').firstOrNull?['name'] ??
        list.firstOrNull?['name'] ??
        '离线';
  }

  @override
  void initState() {
    super.initState();
    tray.trayManager.addListener(this);
    windowManager.addListener(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => boot());
  }

  Future<void> boot() async {
    await ref.read(session.notifier).restore();
    await check();
    await setTray(trayOn, persist: false);
    if (!mounted) return;
    setState(() => ready = true);
    poll = Timer.periodic(const Duration(seconds: 30), (_) => check());
    if (touring) unawaited(snapshotTour(this));
  }

  Future<void> check() async {
    Json? result;
    try {
      result = await api.call('/health', auth: false);
    } catch (_) {}
    if (mounted) setState(() => health = result);
  }

  Future<void> setTray(bool on, {bool persist = true}) async {
    if (on && !trayInstalled) {
      await tray.trayManager.setIcon('assets/tray.png');
      trayInstalled = true;
    }
    if (!on && trayInstalled) {
      await tray.trayManager.destroy();
      trayInstalled = false;
    }
    await windowManager.setPreventClose(on);
    if (mounted) setState(() => trayOn = on);
    if (persist) {
      local.prefs['tray'] = on;
      await local.write('settings', local.prefs);
    }
  }

  @override
  void onWindowClose() async {
    if (trayOn) {
      await windowManager.hide();
    } else {
      await windowManager.destroy();
    }
  }

  @override
  void onTrayIconMouseDown() => trayMenu();
  @override
  void onTrayIconRightMouseDown() => trayMenu();
  Future<void> trayMenu() async {
    final epoch = api.generation;
    final upcoming = <String, Capsule>{};
    if (ref.read(session) != null) {
      try {
        for (final path in ['/me/capsules', '/me/favorites']) {
          for (var page = 1; ; page++) {
            final r = await api.list(path, page, 50);
            for (final raw in r['items']) {
              final c = Capsule(raw);
              if (!c.opened && c.at.isAfter(DateTime.now())) upcoming[c.id] = c;
            }
            if (page >= r['pagination']['totalPages']) break;
          }
        }
      } catch (_) {}
    }
    if (!mounted || epoch != api.generation || !trayInstalled) return;
    final items = upcoming.values.toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    await tray.trayManager.setContextMenu(
      tray.Menu(
        items: [
          tray.MenuItem(label: 'Flutter × $backend', disabled: true),
          for (final cap in items.take(3))
            tray.MenuItem(
              key: 'code/${cap.code}',
              label:
                  '${cap.title} · ${span(cap.at.difference(DateTime.now()))}',
            ),
          tray.MenuItem.separator(),
          for (final p in [0, 2, 3])
            tray.MenuItem(key: 'page/$p', label: pages[p]),
          tray.MenuItem(key: 'export', label: '导出胶囊…'),
          tray.MenuItem(key: 'quit', label: '退出时砂'),
        ],
      ),
    );
    await tray.trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(tray.MenuItem menuItem) async {
    final key = menuItem.key ?? '';
    if (key == 'quit') {
      await windowManager.destroy();
      return;
    }
    await windowManager.show();
    await windowManager.focus();
    if (key.startsWith('code/')) {
      showDetail(key.substring(5));
    } else if (key.startsWith('page/')) {
      go(int.parse(key.substring(5)));
    } else if (key == 'export') {
      exportDialog();
    }
  }

  @override
  void dispose() {
    poll?.cancel();
    tray.trayManager.removeListener(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() => revision++);
  }

  void rail() {
    setState(() => collapsed = !collapsed);
    local.prefs['collapsed'] = collapsed;
    local.write('settings', local.prefs);
  }

  Future<void> go(int p) async {
    final protected = p == 2 || p >= 5;
    if (protected && ref.read(session) == null) {
      if (!await signIn(reason: p == 2 ? '登录后才能写胶囊' : '登录后查看账号') || !mounted) {
        return;
      }
    }
    nav.currentState!.popUntil((route) => route.isFirst);
    workspaceNav.currentState?.popUntil((route) => route.isFirst);
    if (page == 2 && p != 2) writer.interrupt();
    receipt = null;
    setState(() {
      page = p;
      revision++;
    });
  }

  Future<bool> signIn({String? reason, bool register = false}) async {
    if (reason != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(reason),
          content: const Text('胶囊会存在你的账号下，之后随时可以回来查看。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            btn('登录', () => Navigator.pop(c, true), filled: true),
          ],
        ),
      );
      if (ok != true || !mounted) return false;
    }
    return await showDialog<bool>(
          context: context,
          builder: (_) => AuthDialog(register: register),
        ) ??
        false;
  }

  Future<void> showDetail(String code) async {
    final state = workspaceNav.currentState!;
    final old = detailKey.currentContext;
    if (old != null) {
      final route = ModalRoute.of(old);
      if (detailKey.currentState!.widget.code == code) return;
      state.popUntil((r) => r.isFirst);
      if (route != null) await route.completed;
    }
    if (!mounted) return;
    unawaited(
      state
          .push(
            MaterialPageRoute<void>(
              builder: (_) => Detail(code, key: detailKey),
            ),
          )
          .then((_) => refresh()),
    );
    await WidgetsBinding.instance.endOfFrame;
  }

  void theme([Offset? from]) =>
      appKey.currentState!.theme(dark(context) ? 'light' : 'dark', from);
  Future<void> exportDialog([String? explicit]) async {
    final active = explicit ?? detailKey.currentState?.widget.code;
    final clip = clipboardCode(
      (await Clipboard.getData('text/plain'))?.text ?? '',
    );
    if (!mounted) return;
    final value = active ?? receipt ?? clip;
    final source = active != null
        ? '已从当前胶囊页带入'
        : receipt != null
        ? '已从刚封存的回执带入'
        : clip.isNotEmpty
        ? '已从剪贴板带入'
        : '';
    await showDialog(
      context: context,
      builder: (_) => ExportDialog(
        value,
        source,
        detailKey.currentState == null &&
            page == 2 &&
            receipt == null &&
            (writer.draft.title.trim().isNotEmpty ||
                writer.draft.content.trim().isNotEmpty),
      ),
    );
  }

  List<PlatformMenuItem> menus() {
    PlatformMenuItem item(String name, VoidCallback f, [String? k]) =>
        PlatformMenuItem(
          label: name,
          onSelected: f,
          shortcut: k == null ? null : CharacterActivator(k, meta: true),
        );
    return [
      PlatformMenu(
        label: '时砂',
        menus: [
          item('关于 HelloTime Pro', () => go(4)),
          item('账号设置…', () => go(7), ','),
          const PlatformProvidedMenuItem(
            type: PlatformProvidedMenuItemType.hide,
          ),
          const PlatformProvidedMenuItem(
            type: PlatformProvidedMenuItemType.quit,
          ),
        ],
      ),
      PlatformMenu(
        label: '胶囊',
        menus: [
          item('写一枚', () => go(2), 'n'),
          item('开启胶囊', () => go(3), 'o'),
          item('导出胶囊…', exportDialog, 'e'),
        ],
      ),
      PlatformMenu(
        label: '视图',
        menus: [
          item('收起 / 展开导航', rail, '\\'),
          item('切换明暗', theme),
          item('跟随系统', () => appKey.currentState!.theme('system')),
        ],
      ),
      PlatformMenu(label: '帮助', menus: [item('关于 HelloTime Pro', () => go(4))]),
    ];
  }

  Map<ShortcutActivator, VoidCallback> get commands => {
    SingleActivator(LogicalKeyboardKey.keyN, meta: true): () => go(2),
    SingleActivator(LogicalKeyboardKey.keyO, meta: true): () => go(3),
    SingleActivator(LogicalKeyboardKey.keyE, meta: true): exportDialog,
    SingleActivator(LogicalKeyboardKey.comma, meta: true): () => go(7),
    SingleActivator(LogicalKeyboardKey.backslash, meta: true): rail,
    SingleActivator(LogicalKeyboardKey.escape): () {
      if (nav.currentState!.canPop()) {
        nav.currentState!.maybePop();
      } else if (workspaceNav.currentState?.canPop() == true) {
        workspaceNav.currentState!.pop();
      } else if (page != 0) {
        go(0);
      }
    },
  };
  @override
  Widget build(BuildContext c) {
    final user = ref.watch(session);
    ref.listen(session, (prev, next) {
      if (prev?['id'] != next?['id']) {
        receipt = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (prev != null) {
            nav.currentState!.popUntil((r) => r.isFirst);
            workspaceNav.currentState?.popUntil((r) => r.isFirst);
            setState(() => page = 0);
          }
          refresh();
        });
      }
    });
    final available = [
      0,
      1,
      2,
      3,
      4,
      if (user != null) ...[5, 6, 7],
    ];
    Widget body() => KeyedSubtree(
      key: ValueKey((page, revision, user?['id'])),
      child: switch (page) {
        0 || 1 => Catalog(home: page == 0),
        2 => Compose(key: composeKey),
        3 => const OpenPage(),
        4 => aboutPage(this),
        5 || 6 => AccountPage(key: accountKey, favorites: page == 6),
        _ => const SettingsPage(),
      },
    );
    final bodyView = ready
        ? body()
        : const Center(child: CircularProgressIndicator());
    final healthLabel = 'Flutter × $backend';
    final authArea = user == null
        ? Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(onPressed: signIn, child: const Text('登录')),
              if (!collapsed)
                TextButton(
                  onPressed: () => signIn(register: true),
                  child: const Text('注册'),
                ),
            ],
          )
        : ListTile(
            dense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: collapsed ? 16 : 10,
            ),
            leading: avatar(user['avatarId']),
            title: collapsed ? null : Text(user['nickname']),
            onTap: () => go(7),
            trailing: collapsed
                ? null
                : IconButton(
                    tooltip: '退出登录',
                    icon: const Icon(Icons.logout, size: 18),
                    onPressed: () => ref.read(session.notifier).logout(),
                  ),
          );
    return PlatformMenuBar(
      menus: menus(),
      child: CallbackShortcuts(
        bindings: commands,
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const Haze(),
                LayoutBuilder(
                  builder: (c, b) {
                    final narrow = b.maxWidth < 600;
                    final dest = available.contains(page)
                        ? available.indexOf(page)
                        : 0;
                    return Column(
                      children: [
                        SizedBox(
                          height: 36,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onPanStart: (_) => windowManager.startDragging(),
                            onDoubleTap: () async {
                              if (await windowManager.isMaximized()) {
                                await windowManager.unmaximize();
                              } else {
                                await windowManager.maximize();
                              }
                            },
                            child: Row(
                              children: [
                                const SizedBox(width: 90),
                                Text(
                                  '时砂   /   ${pages[page]}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(c).hintColor,
                                  ),
                                ),
                                const Spacer(),
                                if (narrow)
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    tooltip: '账号',
                                    onPressed: () =>
                                        user == null ? signIn() : go(7),
                                    icon: const Icon(
                                      Icons.person_outline,
                                      size: 18,
                                    ),
                                  ),
                                Builder(
                                  builder: (bc) => IconButton(
                                    tooltip: '切换明暗',
                                    padding: EdgeInsets.zero,
                                    onPressed: () {
                                      final box =
                                          bc.findRenderObject() as RenderBox;
                                      theme(
                                        box.localToGlobal(
                                          box.size.center(Offset.zero),
                                        ),
                                      );
                                    },
                                    icon: Icon(
                                      dark(c)
                                          ? Icons.light_mode_outlined
                                          : Icons.dark_mode_outlined,
                                      size: 17,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Row(
                            children: [
                              if (!narrow)
                                SizedBox(
                                  width: collapsed ? 88 : 240,
                                  child: Panel(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 6,
                                    ),
                                    Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (!collapsed) ...[
                                              Icon(
                                                Icons.hourglass_bottom_rounded,
                                                color: primary(c),
                                              ),
                                              const SizedBox(width: 8),
                                              title('时砂', size: 23),
                                              const Spacer(),
                                            ],
                                            IconButton(
                                              onPressed: rail,
                                              tooltip: '收起 / 展开导航',
                                              icon: const Icon(Icons.menu_open),
                                            ),
                                          ],
                                        ),
                                        gap,
                                        Expanded(
                                          child: SingleChildScrollView(
                                            child: IntrinsicHeight(
                                              child: NavigationRail(
                                                backgroundColor:
                                                    Colors.transparent,
                                                minWidth: 70,
                                                minExtendedWidth: 215,
                                                extended: !collapsed,
                                                groupAlignment: -1,
                                                useIndicator: true,
                                                selectedIndex: dest,
                                                onDestinationSelected: (i) =>
                                                    go(available[i]),
                                                destinations: [
                                                  for (final p in available)
                                                    NavigationRailDestination(
                                                      icon: Icon(icons[p]),
                                                      label: Text(pages[p]),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        authArea,
                                        Tooltip(
                                          message: healthLabel,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                            child: Text(
                                              collapsed
                                                  ? '●'
                                                  : '●  $healthLabel',
                                              style: TextStyle(
                                                color: health == null
                                                    ? Theme.of(
                                                        c,
                                                      ).colorScheme.error
                                                    : const Color(0xff589b71),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: Navigator(
                                  key: workspaceNav,
                                  pages: [
                                    MaterialPage(
                                      key: const ValueKey("workspace"),
                                      child: bodyView,
                                    ),
                                  ],
                                  onDidRemovePage: (_) {},
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (narrow)
                          NavigationBar(
                            selectedIndex: page < 4 ? page : 4,
                            onDestinationSelected: (i) {
                              if (i < 4) {
                                go(i);
                              } else {
                                showModalBottomSheet(
                                  context: c,
                                  builder: (bc) => SafeArea(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (final p in available.where(
                                          (n) => n >= 4,
                                        ))
                                          ListTile(
                                            title: Text(pages[p]),
                                            onTap: () {
                                              Navigator.pop(bc);
                                              go(p);
                                            },
                                          ),
                                        authArea,
                                        Text(healthLabel),
                                      ],
                                    ),
                                  ),
                                );
                              }
                            },
                            destinations: [
                              for (final p in [0, 1, 2, 3, 4])
                                NavigationDestination(
                                  icon: Icon(
                                    p == 4 ? Icons.more_horiz : icons[p],
                                  ),
                                  label: p == 4 ? '更多' : pages[p],
                                ),
                            ],
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
