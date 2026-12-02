part of 'main.dart';

Future<List<Json>> avatars() async {
  try {
    return (await api.call('/avatars', auth: false) as List).cast<Json>();
  } catch (_) {
    return (jsonDecode(
              await rootBundle.loadString('assets/avatars/catalog.json'),
            )['avatars']
            as List)
        .cast<Json>();
  }
}

Widget picks(List<Json> choices, String id, ValueChanged<String> choose) =>
    Wrap(
      spacing: 6,
      runSpacing: 8,
      children: [
        for (final a in choices)
          ChoiceChip(
            avatar: avatar(a['id'], size: 22),
            label: Text(a['name']),
            selected: a['id'] == id,
            onSelected: (_) => choose(a['id']),
          ),
      ],
    );
Widget field(
  String name,
  TextEditingController control, {
  bool secret = false,
  String? error,
  int? max,
  ValueChanged<String>? changed,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextField(
    controller: control,
    obscureText: secret,
    maxLength: max,
    onChanged: changed,
    decoration: InputDecoration(labelText: name, errorText: error),
  ),
);
String? nickError(Object e) {
  if (e is ApiError) {
    for (final v in e.details) {
      if (v['field'] == 'nickname') return v['message'];
    }
  }
  return null;
}

class AuthDialog extends ConsumerStatefulWidget {
  final bool register;
  const AuthDialog({super.key, required this.register});
  @override
  ConsumerState<AuthDialog> createState() => _AuthDialog();
}

class _AuthDialog extends ConsumerState<AuthDialog> {
  late bool register = widget.register;
  bool busy = false;
  final email = TextEditingController(),
      pwd = TextEditingController(),
      nick = TextEditingController();
  String id = 'neo', error = '';
  String? nerr;
  late final choices = avatars();
  @override
  void dispose() {
    email.dispose();
    pwd.dispose();
    nick.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy) return;
    setState(() {
      error = '';
      nerr = null;
    });
    if (!emailValid(email.text) || pwd.text.isEmpty) {
      setState(() => error = '请输入有效邮箱与密码');
      return;
    }
    if (register && !nickValid(nick.text)) {
      setState(() => nerr = '昵称须为 2–20 位字母、数字、下划线或连字符');
      return;
    }
    if (register && !passwordValid(pwd.text)) {
      setState(() => error = '密码须含字母和数字，长度为 8–128 位');
      return;
    }
    setState(() => busy = true);
    final submitted = nick.text;
    try {
      await ref
          .read(session.notifier)
          .authenticate(register ? 'register' : 'login', {
            'email': email.text.trim(),
            'password': pwd.text,
            if (register) 'nickname': submitted.trim(),
            if (register) 'avatarId': id,
          });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          nerr = submitted == nick.text ? nickError(e) : null;
          error = nerr == null ? '$e' : '';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
    title: title(register ? '领一个身份' : '欢迎回来'),
    content: SizedBox(
      width: 430,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(register ? '挑一颗星球当头像，然后写下你的第一枚胶囊。' : '你封存的胶囊，还在等你回来开启。'),
            gap,
            field('邮箱', email),
            if (register)
              field(
                '昵称',
                nick,
                error: nerr,
                changed: (_) => setState(() => nerr = null),
              ),
            field('密码', pwd, secret: true),
            if (register)
              FutureBuilder(
                future: choices,
                builder: (c, s) =>
                    picks(s.data ?? [], id, (v) => setState(() => id = v)),
              ),
            if (error.isNotEmpty)
              Text(
                error,
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy
            ? null
            : () => setState(() {
                register = !register;
                error = '';
                nerr = null;
              }),
        child: Text(register ? '已有账号，去登录' : '注册新账号'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(c, false),
        child: const Text('取消'),
      ),
      btn(
        busy
            ? '请稍候…'
            : register
            ? '注册'
            : '登录',
        busy ? null : send,
        filled: true,
      ),
    ],
  );
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPage();
}

class _SettingsPage extends ConsumerState<SettingsPage> {
  late final nick = TextEditingController(text: ref.read(session)?['nickname']);
  late String id = ref.read(session)?['avatarId'] ?? 'neo';
  final current = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  late final choices = avatars();
  String? err;
  String passwordError = '';
  bool saving = false, changing = false;
  @override
  void dispose() {
    for (final t in [nick, current, next, confirm]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final name = nick.text.trim();
    if (!nickValid(name)) {
      setState(() => err = '昵称须为 2–20 位字母、数字、下划线或连字符');
      return;
    }
    setState(() => saving = true);
    final gen = api.generation;
    try {
      final v = await api.call(
        '/me',
        method: 'PATCH',
        body: {'nickname': name, 'avatarId': id},
      );
      if (mounted && api.generation == gen) {
        ref.read(session.notifier).update(v);
        toast('个人资料已保存');
      }
    } catch (e) {
      if (mounted && name == nick.text.trim()) {
        setState(() => err = nickError(e) ?? '$e');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> change() async {
    if (changing) return;
    if (current.text.isEmpty ||
        !passwordValid(next.text) ||
        next.text != confirm.text) {
      setState(() => passwordError = '请检查旧密码、新密码格式与两次输入是否一致');
      return;
    }
    setState(() => changing = true);
    try {
      await api.call(
        '/me/password',
        method: 'POST',
        body: {'currentPassword': current.text, 'newPassword': next.text},
      );
      if (mounted) {
        current.clear();
        next.clear();
        confirm.clear();
        setState(() => passwordError = '');
        toast('密码已更新。3 秒后将自动登出，请用新密码重新登录。');
        final epoch = api.generation;
        final notifier = ref.read(session.notifier);
        Future<void>.delayed(const Duration(seconds: 3), () {
          if (epoch == api.generation) notifier.logout();
        });
      }
    } catch (e) {
      if (mounted) setState(() => passwordError = '$e');
    } finally {
      if (mounted) setState(() => changing = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final user = ref.watch(session);
    if (user == null) return const SizedBox();
    final shell = shellKey.currentState!;
    return view([
      title('账号设置'),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title('个人资料', size: 20),
            line('邮箱', user['email']),
            field(
              '昵称',
              nick,
              error: err,
              changed: (_) => setState(() => err = null),
            ),
            FutureBuilder(
              future: choices,
              builder: (c, s) =>
                  picks(s.data ?? [], id, (v) => setState(() => id = v)),
            ),
            gap,
            btn('保存资料', saving ? null : save, filled: true),
          ],
        ),
      ),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title('修改密码', size: 20),
            gap,
            field('当前密码', current, secret: true),
            field('新密码', next, secret: true),
            field('确认新密码', confirm, secret: true),
            if (passwordError.isNotEmpty) Text(passwordError),
            btn('修改密码', changing ? null : change),
          ],
        ),
      ),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title('本机', size: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('在菜单栏显示图标'),
              value: shell.trayOn,
              onChanged: (v) async {
                await shell.setTray(v);
                if (mounted) setState(() {});
              },
            ),
            line('登录凭据', local.label),
            DropdownButton<String>(
              value: appKey.currentState!.appearance,
              items: [
                for (final a in [
                  ('system', '跟随系统'),
                  ('light', '浅色'),
                  ('dark', '深色'),
                ])
                  DropdownMenuItem(value: a.$1, child: Text(a.$2)),
              ],
              onChanged: (v) => appKey.currentState!.theme(v!),
            ),
          ],
        ),
      ),
    ], width: 850);
  }
}

class AccountPage extends ConsumerStatefulWidget {
  final bool favorites;
  const AccountPage({super.key, required this.favorites});
  @override
  ConsumerState<AccountPage> createState() => AccountState();
}

class AccountState extends ConsumerState<AccountPage> {
  late final model = MyList(
    api,
    widget.favorites ? '/me/favorites' : '/me/capsules',
  );
  late Future<Json> content;
  String? selected;
  final hiding = <String, Capsule>{};
  int removalIndex = 0;
  bool paging = false;
  @override
  void initState() {
    super.initState();
    content = load();
  }

  Future<Json> load() async {
    final (stats, _) = await (api.call('/me/stats'), model.more()).wait;
    return stats as Json;
  }

  Future<void> remove(Capsule cap) async {
    if (hiding.containsKey(cap.id)) return;
    if (!widget.favorites) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('删除这枚胶囊？'),
          content: Text(
            '《${cap.title}》会被永久删除。持有胶囊码 ${cap.code} 的人将无法再打开它，它也会从所有收藏过它的人的列表里消失。\n\n此操作不可恢复。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(
                '删除',
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }
    try {
      removalIndex = model.items.indexOf(cap);
      await model.remove(cap);
      if (!mounted) return;
      setState(() => hiding[cap.id] = cap);
      await Future<void>.delayed(const Duration(milliseconds: 230));
      if (!mounted) return;
      setState(() {
        hiding.remove(cap.id);
        content = load();
      });
    } catch (e) {
      toast('$e');
    }
  }

  Future<void> more() async {
    setState(() => paging = true);
    try {
      await model.more();
    } catch (e) {
      toast('$e');
    } finally {
      if (mounted) setState(() => paging = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final user = ref.watch(session);
    if (user == null) return const SizedBox();
    List<Capsule> rows() {
      final visible = [...model.items];
      for (final cap in hiding.values) {
        visible.insert(removalIndex.clamp(0, visible.length), cap);
      }
      return visible;
    }

    return CallbackShortcuts(
      bindings: {
        SingleActivator(LogicalKeyboardKey.delete): () {
          final cs = model.items.where((e) => e.id == selected);
          if (cs.isNotEmpty) remove(cs.first);
        },
        SingleActivator(LogicalKeyboardKey.backspace): () {
          final cs = model.items.where((e) => e.id == selected);
          if (cs.isNotEmpty) remove(cs.first);
        },
      },
      child: view([
        title(widget.favorites ? '我收藏的' : '我创建的'),
        gap,
        Load(
          content,
          (stats) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                Row(
                  children: [
                    avatar(user['avatarId'], size: 54),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          title(user['nickname'], size: 22),
                          Text(user['email']),
                          gap,
                          Text(
                            '写下的胶囊 ${stats["created"]}    还在封存中 ${stats["unopened"]}    被收藏的次数 ${stats["favoritesReceived"]}',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              gap,
              if (model.items.isEmpty)
                Panel(Text(widget.favorites ? '还没有收藏的胶囊' : '还没有写过胶囊')),
              for (final cap in rows())
                TweenAnimationBuilder<double>(
                  key: ValueKey(cap.id),
                  tween: Tween(
                    begin: 1,
                    end: hiding.containsKey(cap.id) ? 0 : 1,
                  ),
                  duration: Duration(milliseconds: reduced(c) ? 1 : 220),
                  builder: (c, v, child) => SizeTransition(
                    sizeFactor: AlwaysStoppedAnimation(v),
                    child: child,
                  ),
                  child: Focus(
                    key: ValueKey(cap.id),
                    onFocusChange: (v) {
                      if (v) selected = cap.id;
                    },
                    child: MenuAnchor(
                      menuChildren: [
                        MenuItemButton(
                          onPressed: () => copyCode(cap.code),
                          child: const Text('复制胶囊码'),
                        ),
                        MenuItemButton(
                          onPressed: () =>
                              shellKey.currentState!.exportDialog(cap.code),
                          child: const Text('导出胶囊'),
                        ),
                        MenuItemButton(
                          onPressed: () => remove(cap),
                          child: Text(widget.favorites ? '取消收藏' : '删除'),
                        ),
                      ],
                      builder: (c, ctl, _) => GestureDetector(
                        onSecondaryTapDown: (e) {
                          selected = cap.id;
                          Focus.of(c).requestFocus();
                          ctl.open(position: e.localPosition);
                        },
                        child: CapsuleLink(
                          cap,
                          child: Panel(
                            Row(
                              children: [
                                Hourglass(capsule: cap, height: 48),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cap.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => copyCode(cap.code),
                                        child: Text(
                                          cap.code,
                                          style: number(12),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(cap.opened ? '已开启' : '封存中'),
                                IconButton(
                                  tooltip: widget.favorites ? '取消收藏' : '删除',
                                  onPressed: () => remove(cap),
                                  icon: Icon(
                                    widget.favorites
                                        ? Icons.heart_broken_outlined
                                        : Icons.delete_outline,
                                  ),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(10),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (model.items.length < model.total)
                btn(paging ? '正在加载…' : '加载更多', paging ? null : more),
            ],
          ),
          () => setState(() => content = load()),
        ),
      ], width: 900),
    );
  }
}

Widget aboutPage(ShellState shell) {
  final stack = shell.health?['stack'];
  Widget section(String label, String name, String summary, List items) =>
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: number(12)),
            title(name, size: 21),
            gap,
            Text(summary),
            gap,
            for (final item in items)
              line(
                item['role'],
                [item['name'], item['version']].whereType<String>().join(' '),
              ),
          ],
        ),
      );
  return view([
    Panel(
      Row(
        children: [
          const Hourglass(height: 85),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title('HelloTime Pro'),
                const Text('有些话，要等一等再说。   v2.0'),
                gap,
                const Text(
                  '写下一段话，设定一个未来的时刻，封存之后谁也打不开，直到那一刻到来。你可以把它发布到广场，也可以只把胶囊码交给一个人。',
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    gap,
    title('此刻运行的技术栈', size: 22),
    gap,
    columns(
      shell.context,
      section(
        'FRONTEND',
        '前端 · desktop/flutter',
        '时砂用同一套 Flutter 绘制代码表现流沙、翻转和沙粒排字。业务接口经 :9080 反代访问。',
        [
          {'role': '语言', 'name': 'Dart 3'},
          {'role': '界面', 'name': 'Flutter'},
          {'role': '状态', 'name': 'Riverpod'},
          {'role': '网络', 'name': 'dio'},
        ],
      ),
      section(
        'BACKEND',
        stack == null ? '后端离线' : '后端 · ${shell.backend}',
        stack?['summary'] ?? '确认 :9080 服务已启动后会自动恢复。',
        stack?['items'] ?? [],
      ),
    ),
    gap,
    title('它能做什么', size: 22),
    gap,
    for (final item in const [
      ["账号与头像", "邮箱注册即登录；十个内置头像，昵称全站唯一。"],
      ["写一枚胶囊", "标题、正文、开启时间；没有头绪时，AI 给灵感，也能代笔。"],
      ["倒计时与自动开启", "没到时间只显示倒计时；归零的那一刻，胶囊自己打开。"],
      ["胶囊广场", "公开的胶囊陈列在这里，可搜索、筛选，按最新或最热排序。"],
      ["收藏与「我的」", "收藏任何一枚胶囊，等它开启；在「我的」里管理写过的每一枚。"],
      ["昼夜两色", "明暗两套配色，默认跟随系统，也可以手动切换。"],
    ])
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Panel(
          ListTile(
            title: Text(item[0]),
            subtitle: Text(item[1]),
            leading: const Icon(Icons.hourglass_empty),
          ),
          padding: const EdgeInsets.all(4),
        ),
      ),
    gap,
    title('四条原则', size: 22),
    gap,
    Panel(
      Column(
        children: [
          for (final item in const [
            [
              "规范即唯一事实源",
              "业务契约放在 spec/ 下：OpenAPI、数据库 schema、设计令牌。代码只是规范的投影，有歧义先改规范。",
            ],
            [
              "栈内地道",
              "Signals、组合式、Hooks、Runes、Compose……每个实现都用自己技术栈的惯用写法，而不是把同一份代码翻译十遍。",
            ],
            ["外部一致", "无论内部怎么写，对外的路由、JSON 形状、错误码与界面必须一致——肉眼可比，才谈得上对比。"],
            [
              "黑盒验证",
              "契约用例与 UI 冒烟都从外部跑，不信任任何实现的自述；每个后端都要在 PostgreSQL 与 SQLite 上各过一遍。",
            ],
          ])
            ListTile(title: Text(item[0]), subtitle: Text(item[1])),
        ],
      ),
    ),
    gap,
    const Text(
      '源码：实现位于仓库的 desktop/flutter 与 backends/ 目录。MIT License，本项目用于教学与研究。',
    ),
  ]);
}
