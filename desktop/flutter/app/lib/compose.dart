part of 'main.dart';

class Compose extends StatefulWidget {
  const Compose({super.key});
  @override
  State<Compose> createState() => ComposeState();
}

class ComposeState extends State<Compose> {
  late final owner = writer;
  late final subject = TextEditingController(text: owner.draft.title),
      body = TextEditingController(text: owner.draft.content);
  String error = '';
  List<Json> ideas = [];
  bool fetching = false;
  int generation = 0;
  Capsule? sealed;
  bool receiptVisible = false;
  @override
  void initState() {
    super.initState();
    recommend();
  }

  @override
  void dispose() {
    owner.interrupt();
    generation++;
    subject.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> recommend() async {
    final epoch = ++generation;
    setState(() => fetching = true);
    try {
      final r = await api.call(
        '/capsule-recommendations',
        query: {'count': 4},
        auth: false,
      );
      if (mounted && generation == epoch && (r['items'] as List).isNotEmpty) {
        setState(() => ideas = (r['items'] as List).cast<Json>());
      }
    } catch (_) {
    } finally {
      if (mounted && generation == epoch) setState(() => fetching = false);
    }
  }

  void sync() {
    if (!mounted) return;
    final d = owner.draft;
    for (final entry in [(subject, d.title), (body, d.content)]) {
      if (entry.$1.text != entry.$2) {
        entry.$1.value = TextEditingValue(
          text: entry.$2,
          selection: TextSelection.collapsed(offset: entry.$2.length),
        );
      }
    }
    setState(() {});
  }

  void edit(Draft d) {
    owner.edit(d);
    if (mounted) setState(() => error = '');
  }

  Future<void> ai([String? topic]) async {
    try {
      await owner.suggest(sync, reduced: reduced(context), topic: topic);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<Capsule?> submit() async {
    if (owner.submitting) return null;
    try {
      final pending = owner.submit();
      setState(() => error = '');
      final c = await pending;
      if (c == null || !mounted) return c;
      setState(() => sealed = c);
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (bc) => SealDialog(
          c,
          ready: () {
            receiptVisible = true;
            shellKey.currentState!.receipt = c.code;
          },
        ),
      );
      if (!mounted) return c;
      receiptVisible = false;
      shellKey.currentState!.receipt = null;
      setState(() => sealed = null);
      sync();
      return c;
    } catch (e) {
      if (mounted) setState(() => error = '$e');
      return null;
    }
  }

  @override
  Widget build(BuildContext c) {
    final d = owner.draft;
    return view([
      title('写一枚胶囊'),
      gap,
      const Text('写给未来的自己，或者某个还没出现的人。合上之后，在开启时间到来之前，没有任何人能读到它。'),
      gap,
      columns(
        c,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '写给未来的一封信',
                    style: TextStyle(
                      color: primary(c),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  gap,
                  TextField(
                    controller: subject,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      hintText: '给这枚胶囊起个标题',
                      border: InputBorder.none,
                    ),
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                    onChanged: (v) => edit(d.withValues(title: v)),
                  ),
                  TextField(
                    controller: body,
                    maxLength: 5000,
                    minLines: 7,
                    maxLines: 14,
                    decoration: const InputDecoration(
                      hintText: '此刻，你想说些什么？',
                      border: InputBorder.none,
                    ),
                    onChanged: (v) => edit(owner.draft.withValues(content: v)),
                  ),
                ],
              ),
              tint: primary(c).withValues(alpha: .10),
            ),
            gap,
            Wrap(
              spacing: 8,
              children: [
                btn(
                  owner.thinking ? '正在代笔…' : 'AI 代笔',
                  owner.thinking ? null : ai,
                  icon: Icons.auto_awesome_outlined,
                ),
                const Text('标题留空时，AI 会顺便起个标题'),
              ],
            ),
            if (owner.note.isNotEmpty) Text(owner.note),
            if (d.title.trim().isEmpty && ideas.isNotEmpty) ...[
              gap,
              Row(
                children: [
                  const Expanded(child: Text('没有头绪？试试这些')),
                  TextButton(
                    onPressed: fetching ? null : recommend,
                    child: const Text('换一批'),
                  ),
                ],
              ),
              for (final v in ideas)
                ListTile(
                  title: Text(v['title']),
                  subtitle: Text(v['hint']),
                  trailing: Text('${v["openInDays"]} 天后'),
                  onTap: () => ai(v['title']),
                ),
            ],
          ],
        ),
        Panel(
          TimeSpiral(
            at: d.at,
            change: (at) => edit(owner.draft.withValues(at: at)),
          ),
        ),
      ),
      gap,
      Panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('发布到胶囊广场'),
              subtitle: Text(d.public ? '任何人都可以在广场看到标题。' : '仅凭码可见。'),
              value: d.public,
              onChanged: (v) => edit(d.withValues(public: v)),
            ),
            const Text('封存后不可修改　·　开启前无人可读　·　你可以随时删除'),
            gap,
            if (error.isNotEmpty)
              Text(
                error,
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
            btn(
              owner.submitting ? '正在封存…' : '封存胶囊',
              owner.submitting ? null : submit,
              filled: true,
              icon: Icons.hourglass_bottom,
            ),
          ],
        ),
      ),
    ]);
  }
}

class SealDialog extends StatefulWidget {
  final Capsule cap;
  final VoidCallback ready;
  const SealDialog(this.cap, {super.key, required this.ready});
  @override
  State<SealDialog> createState() => _SealDialog();
}

class _SealDialog extends State<SealDialog> {
  bool receipt = false;
  @override
  Widget build(BuildContext c) {
    final cap = widget.cap;
    return PopScope(
      canPop: receipt,
      child: AlertDialog(
        title: Text(receipt ? '胶囊已封存' : '正在封存这封信'),
        content: SizedBox(
          width: 440,
          child: receipt
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Hourglass(height: 68),
                    gap,
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 8),
                      duration: Duration(milliseconds: reduced(c) ? 1 : 560),
                      builder: (c, n, _) => Text(
                        cap.code.substring(0, n.ceil().clamp(0, 8)),
                        style: number(34, color: primary(c)),
                      ),
                    ),
                    line('标题', cap.title),
                    line('开启时间', full(cap.at)),
                    line('沉睡时长', span(cap.at.difference(cap.created))),
                    line('属性', cap.raw['inPlaza'] ? '广场公开' : '仅凭码可见'),
                  ],
                )
              : Moment(
                  cap,
                  opening: false,
                  done: () {
                    if (mounted) {
                      setState(() => receipt = true);
                      widget.ready();
                    }
                  },
                ),
        ),
        actions: receipt
            ? [
                TextButton(
                  onPressed: () => copyCode(cap.code),
                  child: const Text('复制胶囊码'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('再写一枚'),
                ),
                btn('查看胶囊', () {
                  Navigator.pop(c);
                  shellKey.currentState!.showDetail(cap.code);
                }, filled: true),
              ]
            : [],
      ),
    );
  }
}
