part of 'main.dart';

class Catalog extends StatefulWidget {
  final bool home;
  const Catalog({super.key, required this.home});
  @override
  State<Catalog> createState() => _Catalog();
}

class _Catalog extends State<Catalog> {
  String sort = 'new', filter = 'all', q = '';
  int page = 1, seq = 0;
  Timer? debounce, expiry;
  late Future<CatalogData> data;
  @override
  void initState() {
    super.initState();
    data = load();
  }

  Future<CatalogData> load() async {
    final epoch = ++seq;
    expiry?.cancel();
    final result = await catalog(
      api,
      home: widget.home,
      sort: sort,
      filter: filter,
      q: q,
      page: page,
    );
    if (mounted && seq == epoch) {
      page = result.current;
      final times = [
        ...result.items,
        ?result.featured,
      ].where((c) => !c.opened).map((c) => c.at).toList()..sort();
      if (times.isNotEmpty) {
        final ms = times.first.difference(DateTime.now()).inMilliseconds;
        expiry = Timer(
          Duration(milliseconds: ms.clamp(1000, 86400000) + 150),
          reload,
        );
      }
    }
    return result;
  }

  void reload() {
    if (mounted) setState(() => data = load());
  }

  @override
  void dispose() {
    debounce?.cancel();
    expiry?.cancel();
    seq++;
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final shell = shellKey.currentState!;
    if (widget.home) {
      return view([
        Load(
          data,
          (d) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              columns(
                c,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HELLOTIME PRO · 时间胶囊',
                      style: number(12, color: primary(c)),
                    ),
                    gap,
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: '把此刻，寄给'),
                          TextSpan(
                            text: '未来',
                            style: TextStyle(color: primary(c)),
                          ),
                          const TextSpan(text: '。'),
                        ],
                      ),
                      style: const TextStyle(
                        fontSize: 42,
                        height: 1.25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    gap,
                    const Text('写下一段话，选定一个未来的时刻，把它封进胶囊。\n在那之前，谁也读不到——包括你自己。'),
                    gap,
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        btn(
                          '写一枚胶囊',
                          () => shell.go(2),
                          icon: Icons.edit_outlined,
                          filled: true,
                        ),
                        btn('逛逛胶囊广场', () => shell.go(1)),
                      ],
                    ),
                    gap,
                    const Text('已有胶囊码？在这里开启'),
                    const CodeEntry(small: true),
                    const LiveClock(),
                  ],
                ),
                d.featured == null
                    ? const Panel(Text('广场上还没有封存中的胶囊'))
                    : CapsuleLink(d.featured!, hero: true),
              ),
              gap,
              LayoutBuilder(
                builder: (c, b) {
                  final counts = d.stats['counts'];
                  final far = d.stats['farthestOpenAt'];
                  final stats = [
                    ('广场胶囊', counts['all']),
                    ('封存中', counts['unopened']),
                    ('已开启', counts['opened']),
                    ('最远开启年份', far == null ? '—' : DateTime.parse(far).year),
                  ];
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final v in stats)
                        SizedBox(
                          width:
                              (b.maxWidth - (b.maxWidth < 550 ? 10 : 30)) /
                              (b.maxWidth < 550 ? 2 : 4),
                          child: Panel(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(v.$1),
                                Text(
                                  '${v.$2}',
                                  style: number(27, color: primary(c)),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(14),
                          ),
                        ),
                    ],
                  );
                },
              ),
              gap,
              Row(
                children: [
                  Expanded(child: title('广场上的新胶囊', size: 22)),
                  TextButton(
                    onPressed: () => shell.go(1),
                    child: const Text('去胶囊广场 →'),
                  ),
                ],
              ),
              const Text('最近封存、愿意被看见的几枚。'),
              gap,
              grid(d.items),
            ],
          ),
          reload,
        ),
      ]);
    }
    return view([
      title('胶囊广场'),
      gap,
      const Text('这里陈列着愿意被看见的胶囊。封存中的只露出标题与倒计时；时间到了，才会交出里面的话。'),
      gap,
      SearchBar(
        leading: const Icon(Icons.search),
        hintText: '搜索标题或昵称',
        onChanged: (value) {
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 300), () {
            q = value.trim();
            page = 1;
            reload();
          });
        },
      ),
      gap,
      Load(
        data,
        (d) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 14,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final x in [
                      ('all', '全部'),
                      ('unopened', '封存中'),
                      ('opened', '已开启'),
                    ])
                      ButtonSegment(
                        value: x.$1,
                        label: Text('${x.$2} ${d.stats["counts"][x.$1]}'),
                      ),
                  ],
                  selected: {filter},
                  onSelectionChanged: (v) {
                    filter = v.first;
                    page = 1;
                    reload();
                  },
                ),
                DropdownMenu<String>(
                  initialSelection: sort,
                  onSelected: (v) {
                    sort = v!;
                    page = 1;
                    reload();
                  },
                  dropdownMenuEntries: const [
                    DropdownMenuEntry(value: 'new', label: '最新封存'),
                    DropdownMenuEntry(value: 'hot', label: '最多收藏'),
                  ],
                ),
              ],
            ),
            gap,
            if (d.items.isEmpty)
              const Panel(Center(child: Text('没有找到符合条件的胶囊')))
            else
              grid(d.items),
            gap,
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: page > 1
                      ? () {
                          page--;
                          reload();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  '${d.current} / ${math.max(1, d.pages)}',
                  style: number(15),
                ),
                IconButton(
                  onPressed: page < d.pages
                      ? () {
                          page++;
                          reload();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ),
        reload,
      ),
    ]);
  }

  Widget grid(List<Capsule> items) => LayoutBuilder(
    builder: (c, b) {
      final n = b.maxWidth < 900 ? 1 : 3;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (var i = 0; i < items.length; i++)
            SizedBox(
              width: (b.maxWidth - (n - 1) * 10) / n,
              child: TweenAnimationBuilder<double>(
                duration: Duration(milliseconds: reduced(c) ? 1 : 240 + 45 * i),
                tween: Tween(begin: 0, end: 1),
                builder: (c, v, child) => Opacity(
                  opacity: v,
                  child: Transform.translate(
                    offset: Offset(0, 10 * (1 - v)),
                    child: child,
                  ),
                ),
                child: CapsuleLink(items[i]),
              ),
            ),
        ],
      );
    },
  );
}

class LiveClock extends StatelessWidget {
  const LiveClock({super.key});
  @override
  Widget build(BuildContext c) => StreamBuilder<int>(
    stream: Stream.periodic(const Duration(seconds: 1), (n) => n),
    builder: (c, _) {
      final t = DateTime.now();
      return Text(
        '●  此刻 · ${full(t)}:${pad(t.second)}',
        style: number(12, color: Theme.of(c).hintColor),
      );
    },
  );
}

class CapsuleLink extends StatelessWidget {
  final Capsule cap;
  final bool hero;
  final Widget? child;
  const CapsuleLink(this.cap, {super.key, this.hero = false, this.child});
  @override
  Widget build(BuildContext c) {
    final color = cap.opened ? ink(c) : primary(c);
    return OpenContainer(
      closedElevation: 0,
      openElevation: 0,
      closedColor: Colors.transparent,
      openColor: Theme.of(c).colorScheme.surface,
      closedShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      transitionDuration: Duration(milliseconds: reduced(c) ? 100 : 430),
      onClosed: (_) => shellKey.currentState?.refresh(),
      openBuilder: (_, _) => Detail(cap.code, key: detailKey),
      closedBuilder: (c, open) => DefaultTextStyle(
        style: Theme.of(c).textTheme.bodyMedium!.copyWith(
          color: Theme.of(c).colorScheme.onSurface,
        ),
        child: InkWell(
          onTap: open,
          child:
              child ??
              Tilt(
                Panel(
                  hero
                      ? Column(
                          children: [
                            Hourglass(capsule: cap, height: 170),
                            gap,
                            const Text('广场上最受期待的一枚'),
                            Text(
                              cap.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                              ),
                            ),
                            Text(
                              '${cap.author} · ${span(cap.at.difference(DateTime.now()))}后开启',
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Hourglass(capsule: cap, height: 83),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cap.opened ? '已开启' : '封存中',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: color,
                                    ),
                                  ),
                                  Text(
                                    cap.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      avatar(cap.avatar, size: 18),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(cap.author, maxLines: 1),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    cap.opened
                                        ? cap.raw['contentPreview'] ?? '已开启'
                                        : '还有 ${span(cap.at.difference(DateTime.now()))}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    '♡ ${cap.raw["favoriteCount"]}',
                                    style: number(12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                  padding: const EdgeInsets.all(16),
                ),
              ),
        ),
      ),
    );
  }
}

class CodeEntry extends StatefulWidget {
  final bool small;
  const CodeEntry({super.key, this.small = false});
  @override
  State<CodeEntry> createState() => _CodeEntry();
}

class _CodeEntry extends State<CodeEntry> {
  final text = TextEditingController();
  final focus = FocusNode();
  String msg = '';
  int epoch = 0, shake = 0;
  void reject(String message) {
    setState(() {
      msg = message;
      shake++;
    });
  }

  bool ok = false;
  String? found;
  @override
  void dispose() {
    epoch++;
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> check(VoidCallback open) async {
    final code = text.text;
    final id = ++epoch;
    if (code.length != 8) {
      reject('胶囊码是 8 位大写字母与数字');
      return;
    }
    setState(() => msg = '正在查找…');
    try {
      final cap = await api.detail(code);
      if (!mounted || id != epoch) return;
      setState(() {
        found = cap.code;
        ok = true;
        msg = '找到了';
      });
      await Future<void>.delayed(const Duration(milliseconds: 260));
      if (mounted && id == epoch) open();
    } catch (e) {
      if (mounted && id == epoch) {
        reject(
          e is ApiError && e.status == 404
              ? '没有找到这枚胶囊，请核对胶囊码——留意 O 与 0、I 与 1'
              : '查询失败，请稍后再试',
        );
      }
    }
  }

  @override
  Widget build(BuildContext c) => OpenContainer(
    closedElevation: 0,
    closedColor: Colors.transparent,
    openColor: Theme.of(c).colorScheme.surface,
    tappable: false,
    onClosed: (_) {
      if (mounted) {
        setState(() {
          ok = false;
          msg = '';
        });
      }
    },
    openBuilder: (_, _) => Detail(found!, key: detailKey),
    closedBuilder: (c, open) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: widget.small ? 244 : 296,
                height: 52,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ExcludeSemantics(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(shake),
                        tween: Tween(begin: shake == 0 ? 1 : 0, end: 1),
                        duration: Duration(milliseconds: reduced(c) ? 1 : 400),
                        builder: (context, t, child) => Transform.translate(
                          offset: Offset(
                            math.sin(t * math.pi * 6) * (1 - t) * 7,
                            0,
                          ),
                          child: child,
                        ),
                        child: Row(
                          mainAxisAlignment: ok
                              ? MainAxisAlignment.center
                              : MainAxisAlignment.spaceBetween,
                          children: [
                            for (var i = 0; i < 8; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                width: widget.small ? 27 : 33,
                                height: ok ? 34 : 42,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: primary(c).withValues(alpha: .07),
                                  border: Border.all(
                                    color: primary(c).withValues(
                                      alpha:
                                          i == text.text.length &&
                                              focus.hasFocus
                                          ? 0.9
                                          : .32,
                                    ),
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    ok ? 2 : 7,
                                  ),
                                ),
                                child: AnimatedSwitcher(
                                  duration: Duration(
                                    milliseconds: reduced(c) ? 1 : 180 + i * 14,
                                  ),
                                  transitionBuilder: (w, anim) =>
                                      FadeTransition(
                                        opacity: anim,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0, -.55),
                                            end: Offset.zero,
                                          ).animate(anim),
                                          child: w,
                                        ),
                                      ),
                                  child: Text(
                                    i < text.text.length ? text.text[i] : '',
                                    key: ValueKey(
                                      i < text.text.length ? text.text[i] : '',
                                    ),
                                    style: number(19),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0,
                        child: TextField(
                          controller: text,
                          focusNode: focus,
                          decoration: const InputDecoration(
                            labelText: '8 位胶囊码',
                          ),
                          onTap: () => setState(() {}),
                          onChanged: (s) {
                            epoch++;
                            final v = normalize(s);
                            text.value = TextEditingValue(
                              text: v,
                              selection: TextSelection.collapsed(
                                offset: v.length,
                              ),
                            );
                            setState(() {
                              ok = false;
                              msg = '';
                            });
                            if (v.length == 8) check(open);
                          },
                          onSubmitted: (_) => check(open),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              btn('开启', () => check(open)),
            ],
          ),
          if (msg.isNotEmpty)
            Text(
              msg,
              style: TextStyle(
                fontSize: 12,
                color: ok ? primary(c) : Theme.of(c).colorScheme.error,
              ),
            ),
        ],
      );
    },
  );
}

class OpenPage extends ConsumerStatefulWidget {
  const OpenPage({super.key});
  @override
  ConsumerState<OpenPage> createState() => _OpenPage();
}

class _OpenPage extends ConsumerState<OpenPage> {
  late Future<Json> recent = api.list('/me/capsules', 1, 3);
  @override
  Widget build(BuildContext c) => view([
    Panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Hourglass(height: 72),
          title('开启胶囊'),
          gap,
          const Text('输入 8 位胶囊码。到了开启时间，就能读到里面的话；还没到，就陪它一起倒数。'),
          gap,
          const CodeEntry(),
        ],
      ),
    ),
    if (ref.watch(session) != null) ...[
      gap,
      title('我封存过的胶囊', size: 21),
      gap,
      Load(
        recent,
        (r) => Column(
          children: [for (final raw in r['items']) CapsuleLink(Capsule(raw))],
        ),
        () => setState(() => recent = api.list('/me/capsules', 1, 3)),
      ),
    ],
  ], width: 820);
}
