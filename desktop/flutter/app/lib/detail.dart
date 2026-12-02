part of 'main.dart';

class Detail extends ConsumerStatefulWidget {
  final String code;
  const Detail(this.code, {super.key});
  @override
  ConsumerState<Detail> createState() => DetailState();
}

class DetailState extends ConsumerState<Detail> {
  Capsule? cap;
  Object? error;
  int epoch = 0;
  Timer? pulse;
  bool polling = false, opening = false, starring = false;
  int burst = 0;
  @override
  void initState() {
    super.initState();
    load();
    pulse = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      checkDue();
    });
  }

  Future<void> load() async {
    final id = ++epoch;
    if (mounted) setState(() => error = null);
    try {
      final d = await api.detail(widget.code);
      if (mounted && id == epoch) {
        setState(() => cap = d);
        checkDue();
      }
    } catch (e) {
      if (mounted && id == epoch) setState(() => error = e);
    }
  }

  Future<void> checkDue() async {
    final c = cap;
    if (c == null ||
        c.opened ||
        polling ||
        error != null ||
        c.at.isAfter(DateTime.now())) {
      return;
    }
    final id = epoch;
    polling = true;
    try {
      final d = await awaitOpened(api, c.code, () => mounted && id == epoch);
      if (mounted && id == epoch && d != null) {
        setState(() {
          cap = d;
          opening = true;
        });
      }
    } catch (e) {
      if (mounted && id == epoch) setState(() => error = e);
    } finally {
      if (mounted && id == epoch) polling = false;
    }
  }

  @override
  void dispose() {
    epoch++;
    pulse?.cancel();
    super.dispose();
  }

  Future<void> favorite() async {
    if (starring || cap == null) return;
    if (ref.read(session) == null) {
      final ok = await shellKey.currentState!.signIn(reason: '登录后才能收藏');
      if (!ok || !mounted) return;
      await load();
    }
    final c = cap!;
    final id = epoch;
    setState(() => starring = true);
    try {
      if (c.starred) {
        await api.call('/me/favorites/${c.id}', method: 'DELETE');
      } else {
        await api.call(
          '/me/favorites',
          method: 'POST',
          body: {'capsuleId': c.id},
        );
      }
      if (!mounted || epoch != id) return;
      final updated = await api.detail(c.code);
      if (mounted && id == epoch) {
        setState(() {
          cap = updated;
          burst++;
        });
      }
    } catch (e) {
      toast('$e');
    } finally {
      if (mounted) setState(() => starring = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final d = cap;
    Widget content;
    if (error != null) {
      content = error is ApiError && (error as ApiError).status == 404
          ? const Panel(Text('没有找到这枚胶囊，请核对胶囊码。'))
          : failed(error!, load);
    } else if (d == null) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      final remain = d.at
          .difference(DateTime.now())
          .inSeconds
          .clamp(0, 1 << 42);
      final values = [
        remain ~/ 86400,
        remain % 86400 ~/ 3600,
        remain % 3600 ~/ 60,
        remain % 60,
      ];
      content = RepaintBoundary(
        key: detailCapture,
        child: ColoredBox(
          color: Theme.of(c).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  d.raw['inPlaza'] ? '广场公开' : '仅凭码可见',
                  style: TextStyle(color: primary(c)),
                ),
                title(d.title),
                gap,
                columns(
                  c,
                  d.opened
                      ? Panel(
                          opening
                              ? Moment(
                                  d,
                                  opening: true,
                                  done: () {
                                    if (mounted) {
                                      setState(() => opening = false);
                                    }
                                  },
                                )
                              : RichText(
                                  text: letterText(c, d),
                                  textScaler: MediaQuery.textScalerOf(c),
                                ),
                          tint: ink(c).withValues(alpha: .12),
                        )
                      : Panel(
                          Column(
                            children: [
                              Hourglass(capsule: d, height: 185),
                              const Text('距离开启还有'),
                              gap,
                              Wrap(
                                spacing: 12,
                                children: [
                                  for (var i = 0; i < 4; i++)
                                    Column(
                                      children: [
                                        AnimatedSwitcher(
                                          duration: Duration(
                                            milliseconds: reduced(c)
                                                ? 100
                                                : 370,
                                          ),
                                          transitionBuilder: (w, a) =>
                                              FadeTransition(
                                                opacity: a,
                                                child: SlideTransition(
                                                  position: Tween<Offset>(
                                                    begin: const Offset(0, -.4),
                                                    end: Offset.zero,
                                                  ).animate(a),
                                                  child: w,
                                                ),
                                              ),
                                          child: Text(
                                            pad(values[i]),
                                            key: ValueKey(values[i]),
                                            style: number(
                                              30,
                                              color: primary(c),
                                            ),
                                          ),
                                        ),
                                        Text(['天', '时', '分', '秒'][i]),
                                      ],
                                    ),
                                ],
                              ),
                              gap,
                              const Text('归零会自己打开'),
                            ],
                          ),
                        ),
                  Panel(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        line('封存于', full(d.created)),
                        line('开启时间', full(d.at)),
                        line('沉睡时长', span(d.at.difference(d.created))),
                        line('胶囊码', d.code),
                        gap,
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            Heart(
                              key: ValueKey(burst),
                              starred: d.starred,
                              count: d.raw['favoriteCount'],
                              animate: burst > 0,
                              press: starring ? null : favorite,
                            ),
                            btn(
                              '复制胶囊码',
                              () => copyCode(d.code),
                              icon: Icons.copy_outlined,
                            ),
                            btn(
                              '导出胶囊',
                              () => shellKey.currentState!.exportDialog(d.code),
                              icon: Icons.save_alt,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Material(
      color: Theme.of(c).colorScheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Haze(),
          view([
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(c),
                icon: const Icon(Icons.arrow_back),
                label: const Text('返回'),
              ),
            ),
            gap,
            content,
          ]),
        ],
      ),
    );
  }
}

class Heart extends StatelessWidget {
  final bool starred, animate;
  final int count;
  final VoidCallback? press;
  const Heart({
    super.key,
    required this.starred,
    required this.count,
    required this.animate,
    required this.press,
  });
  @override
  Widget build(BuildContext c) => TweenAnimationBuilder<double>(
    tween: Tween(begin: animate ? 0 : 1, end: 1),
    duration: Duration(milliseconds: reduced(c) ? 1 : 560),
    builder: (c, t, _) => Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        if (t < 1)
          for (var i = 0; i < 12; i++)
            Transform.translate(
              offset: Offset.fromDirection(i * math.pi / 6, 28 * t),
              child: Opacity(
                opacity: 1 - t,
                child: Icon(Icons.circle, size: 3, color: primary(c)),
              ),
            ),
        Transform.scale(
          scale: 1 - .23 * math.sin(t * math.pi * 2) * (1 - t),
          child: btn(
            '${starred ? "已收藏" : "收藏"} $count',
            press,
            icon: starred ? Icons.favorite : Icons.favorite_outline,
          ),
        ),
      ],
    ),
  );
}

class ExportDialog extends StatefulWidget {
  final String code, source;
  final bool draft;
  final String initialFormat;
  final bool auto;
  const ExportDialog(
    this.code,
    this.source,
    this.draft, {
    super.key,
    this.initialFormat = 'json',
    this.auto = false,
  });
  @override
  State<ExportDialog> createState() => _Export();
}

class _Export extends State<ExportDialog> {
  late final input = TextEditingController(text: widget.code);
  late String format = widget.initialFormat;
  bool busy = false;
  String msg = '';
  @override
  void initState() {
    super.initState();
    if (widget.auto) {
      WidgetsBinding.instance.addPostFrameCallback((_) => save());
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || input.text.length != 8) return;
    setState(() {
      busy = true;
      msg = '';
    });
    final code = input.text;
    try {
      final cap = await api.detail(code);
      if (!mounted) return;
      if (detailKey.currentState?.widget.code != code) {
        final shell = shellKey.currentState!;
        final f = format;
        if (widget.draft) {
          writer.edit(Draft());
        }
        Navigator.pop(context);
        nav.currentState!.popUntil((r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 450));
        shell.receipt = null;
        await shell.showDetail(code);
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (shell.mounted) {
          await showDialog(
            context: nav.currentContext!,
            builder: (_) => ExportDialog(
              code,
              '已从当前胶囊页带入',
              false,
              initialFormat: f,
              auto: true,
            ),
          );
        }
        return;
      }
      final data = format == 'png'
          ? await png(detailCapture, 2)
          : utf8.encode(exportText(cap, format, DateTime.now()));
      final downloads = await getDownloadsDirectory();
      final path = await getSaveLocation(
        initialDirectory: downloads?.path,
        suggestedName: 'capsule-$code.$format',
        acceptedTypeGroups: [
          XTypeGroup(label: format.toUpperCase(), extensions: [format]),
        ],
      );
      if (path == null) return;
      await File(path.path).writeAsBytes(data, flush: true);
      if (mounted) setState(() => msg = '已保存到 ${path.path}');
    } catch (e) {
      if (mounted) {
        setState(() => msg = e is ApiError && e.status == 404 ? '查无此胶囊' : '$e');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
    title: const Text('导出胶囊'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('把一枚胶囊存成文件。未开启的胶囊只导出公开信息。'),
          gap,
          TextField(
            controller: input,
            decoration: const InputDecoration(labelText: '胶囊码'),
            onChanged: (s) {
              final v = normalize(s);
              input.value = TextEditingValue(
                text: v,
                selection: TextSelection.collapsed(offset: v.length),
              );
              setState(() => msg = '');
            },
          ),
          Text(widget.source),
          gap,
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'json', label: Text('JSON')),
              ButtonSegment(value: 'md', label: Text('Markdown')),
              ButtonSegment(value: 'png', label: Text('卡片图 PNG')),
            ],
            selected: {format},
            onSelectionChanged: (v) => setState(() => format = v.first),
          ),
          if (widget.draft) ...[gap, const Text('导出会离开创建页，未封存内容将丢失。')],
          if (msg.isNotEmpty) ...[gap, SelectableText(msg)],
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('关闭')),
      btn(
        widget.draft ? '离开并导出' : '导出',
        busy || input.text.length != 8 ? null : save,
        filled: true,
      ),
    ],
  );
}
