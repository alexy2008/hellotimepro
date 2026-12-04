import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/models.dart';
import '../stores/auth.dart';
import '../stores/capsule.dart';
import '../stores/providers.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import '../theme/tokens.dart';
import '../utils/format.dart';
import '../widgets/capsule_artwork.dart';
import '../widgets/capsule_copy.dart';
import '../widgets/date_time_picker.dart';
import '../widgets/main_layout.dart';
import '../widgets/mobile_shell.dart';
import '../widgets/recommendation_strip.dart';

class CreatePage extends ConsumerWidget {
  const CreatePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final owner = auth.user?.id;
    return owner == null
        ? const SizedBox()
        : _CreateForm(
            key: ValueKey((owner, auth.revision)),
            owner: owner,
            session: auth.revision,
          );
  }
}

class _CreateForm extends ConsumerStatefulWidget {
  const _CreateForm({super.key, required this.owner, required this.session});
  final String owner;
  final int session;
  @override
  ConsumerState<_CreateForm> createState() => _CreateFormState();
}

class _CreateFormState extends ConsumerState<_CreateForm> {
  final _title = TextEditingController(), _content = TextEditingController();
  final _top = GlobalKey();
  DateTime _openAt = _preset('1y');
  bool _inPlaza = true,
      _busy = false,
      _writing = false,
      _recoBusy = false,
      _recoFailed = false,
      _ready = false;
  String? _error, _aiInfo;
  CapsuleDetail? _receipt;
  int _aiRequest = 0, _recoRequest = 0;
  List<CapsuleRecommendation> _recos = [];
  String get _draftKey => 'hellotime.draft.${widget.owner}';
  bool get _sessionCurrent =>
      mounted && ref.read(authProvider).revision == widget.session;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(sharedPrefsProvider);
    try {
      final raw = prefs.getString(_draftKey);
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        _title.text = limitScalars(data['title'] as String, 60);
        _content.text = limitScalars(data['content'] as String, 5000);
        _openAt = DateTime.parse(data['openAt'] as String).toLocal();
        _inPlaza = data['inPlaza'] as bool;
      }
    } catch (_) {
      // 损坏的草稿恢复为默认值。
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadRecos();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (!active && _active) {
      _aiRequest++;
      _writing = false;
    }
    _active = active;
  }

  @override
  void dispose() {
    _aiRequest++;
    _recoRequest++;
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  String _snapshot() => jsonEncode({
    'title': _title.text,
    'content': _content.text,
    'openAt': isoFrom(_openAt),
    'inPlaza': _inPlaza,
  });
  void _save() {
    if (_sessionCurrent) {
      ref.read(sharedPrefsProvider).setString(_draftKey, _snapshot());
    }
  }

  void _edit([VoidCallback? change]) {
    _aiRequest++;
    setState(() {
      _writing = false;
      _error = null;
      _aiInfo = null;
      change?.call();
    });
    _save();
  }

  Future<void> _loadRecos() async {
    if (_recoBusy) return;
    final id = ++_recoRequest;
    setState(() {
      _recoBusy = true;
      _recoFailed = false;
    });
    try {
      final result = await ref
          .read(apiClientProvider)
          .capsuleRecommendations(count: 4, locale: 'zh-CN');
      if (mounted && id == _recoRequest) setState(() => _recos = result.items);
    } catch (_) {
      if (mounted && id == _recoRequest) setState(() => _recoFailed = true);
    } finally {
      if (mounted && id == _recoRequest) setState(() => _recoBusy = false);
    }
  }

  Future<void> _write([CapsuleRecommendation? reco]) async {
    if (_writing || _busy) return;
    final id = ++_aiRequest;
    final animate = !context.reduceMotion;
    if (reco != null) {
      _title.text = limitScalars(reco.title, 60);
      _save();
    }
    setState(() {
      _writing = true;
      _error = null;
      _aiInfo = null;
    });
    final title = _title.text.trim();
    bool current() => _sessionCurrent && id == _aiRequest;
    try {
      final result = await ref
          .read(apiClientProvider)
          .suggestCapsule(title: title.isEmpty ? null : title, locale: 'zh-CN');
      if (!current()) return;
      final opening = parseIso(result.openAt);
      final text = limitScalars(result.content, 5000);
      setState(() {
        if (title.isEmpty && result.title != null) {
          _title.text = limitScalars(result.title!, 60);
        }
        if (opening != null) _openAt = clampOpening(opening);
      });
      final chars = text.runes.toList();
      final step = ((chars.length + 79) ~/ 80).clamp(5, 5000);
      if (animate) {
        for (var length = step; length < chars.length; length += step) {
          if (!current()) return;
          setState(
            () => _content.text = String.fromCharCodes(chars.take(length)),
          );
          _save();
          await Future<void>.delayed(const Duration(milliseconds: 16));
        }
      }
      if (!current()) return;
      final source = result.generatedBy == 'local-template'
          ? '本地模板'
          : result.generatedBy;
      setState(() {
        _content.text = text;
        _aiInfo = '已为你代笔 · 建议 ${result.openInDays} 天后开启 · $source';
      });
      _save();
    } catch (_) {
      if (current()) setState(() => _error = 'AI 暂时没有回应，请稍后再试。');
    } finally {
      if (current()) setState(() => _writing = false);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final title = _title.text.trim();
    final content = _content.text;
    final validation = title.isEmpty
        ? '请填写标题。'
        : content.trim().isEmpty
        ? '请填写正文。'
        : !validOpening(_openAt, DateTime.now())
        ? '开启时间须晚于现在 1 分钟，且不超过 10 个日历年。'
        : null;
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    FocusScope.of(context).unfocus();
    final snapshot = _snapshot();
    final request = CreateCapsuleRequest(
      title: title,
      content: content,
      openAt: isoFrom(_openAt),
      inPlaza: _inPlaza,
    );
    _aiRequest++;
    setState(() {
      _writing = false;
      _busy = true;
      _error = null;
    });
    try {
      final receipt = await ref.read(apiClientProvider).createCapsule(request);
      if (!_sessionCurrent) return;
      if (_snapshot() == snapshot) {
        _title.clear();
        _content.clear();
        _inPlaza = true;
        _openAt = _preset('1y');
        ref.read(sharedPrefsProvider).remove(_draftKey);
      }
      ref.read(capsuleRevisionProvider.notifier).changed();
      setState(() {
        _receipt = receipt;
        _ready = context.reduceMotion;
        _aiInfo = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _top.currentContext != null) {
          Scrollable.ensureVisible(_top.currentContext!);
        }
      });
    } catch (e) {
      if (_sessionCurrent) {
        setState(() => _error = e is ApiException ? e.message : '封存失败，请重试。');
      }
    } finally {
      if (_sessionCurrent) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final receipt = _receipt;
    return Container2(
      child: Column(
        key: _top,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (receipt != null)
            _receiptView(receipt)
          else ...[
            MobileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 9,
                children: [
                  if (_title.text.trim().isEmpty &&
                      (_recos.isNotEmpty || _recoBusy || _recoFailed))
                    RecommendationStrip(
                      recos: _recos,
                      busy: _recoBusy,
                      disabled: _writing || _busy,
                      onPick: _write,
                      onRefresh: _loadRecos,
                    ),
                  if (_recoFailed && _title.text.trim().isEmpty)
                    Text(
                      '推荐加载失败，可以点击「换一批」重试。',
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                  FieldLabel('标题', hint: '${_title.text.runes.length}/60'),
                  _field('create-title', _title, 60, '给这枚胶囊起个名字'),
                  const FieldLabel('正文'),
                  _field(
                    'create-content',
                    _content,
                    5000,
                    '写下此刻想寄给未来的话',
                    lines: 6,
                  ),
                  Text(
                    '${_content.text.runes.length} / 5000',
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      Semantics(
                        identifier: 'ai-generate',
                        child: HtButton(
                          label: _writing ? '正在代笔…' : 'AI 代笔',
                          variant: HtVariant.ghost,
                          onPressed: _writing || _busy ? null : () => _write(),
                        ),
                      ),
                      if (_writing)
                        HtButton(
                          label: '停止代笔',
                          variant: HtVariant.ghost,
                          onPressed: () => _edit(),
                        ),
                    ],
                  ),
                  if (_aiInfo != null)
                    HtAlert(text: _aiInfo!, variant: AlertVariant.success),
                ],
              ),
            ),
            MobileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Text('何时开启？', style: context.heading(20)),
                  HtDateTimePicker(
                    value: _openAt,
                    onChanged: (value) => _edit(() => _openAt = value),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 6,
                      children: [
                        for (final (key, label) in const [
                          ('1m', '约 2 分钟'),
                          ('tm', '明天 9:00'),
                          ('1w', '一周后'),
                          ('1mo', '一月后'),
                          ('1y', '一年后'),
                          ('5y', '五年后'),
                          ('10y', '十年后'),
                        ])
                          Semantics(
                            identifier: 'openat-preset-$key',
                            child: HtButton(
                              label: label,
                              size: HtSize.sm,
                              variant: HtVariant.ghost,
                              onPressed: () =>
                                  _edit(() => _openAt = _preset(key)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('公开到广场'),
                    value: _inPlaza,
                    onChanged: (value) {
                      setState(() => _inPlaza = value);
                      _save();
                    },
                  ),
                ],
              ),
            ),
            if (_error != null)
              HtAlert(text: _error!, variant: AlertVariant.danger),
            Text(
              '封存后，内容和开启时间都不能再修改。可以在「我创建的」里删除。',
              style: TextStyle(color: c.textSecondary, fontSize: 13),
            ),
            Semantics(
              identifier: 'create-submit',
              child: HtButton(
                label: _busy ? '封存中…' : '封存胶囊',
                loading: _busy,
                fullWidth: true,
                onPressed: _submit,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _field(
    String key,
    TextEditingController ctrl,
    int limit,
    String hint, {
    int lines = 1,
  }) => Semantics(
    identifier: key,
    child: TextField(
      controller: ctrl,
      maxLines: lines,
      inputFormatters: [
        TextInputFormatter.withFunction(
          (old, next) => next.text.runes.length <= limit ? next : old,
        ),
      ],
      onChanged: (_) => _edit(),
      decoration: htInputDecoration(context, hint: hint),
    ),
  );

  Widget _receiptView(CapsuleDetail cap) {
    final c = context.colors;
    final paper = context.paper;
    if (!_ready && !context.reduceMotion) {
      return MobileCard(
        child: Column(
          children: [
            CapsuleCeremony(
              code: cap.code,
              opening: false,
              onFinish: () {
                if (mounted) setState(() => _ready = true);
              },
            ),
            const Text('正在封存…'),
          ],
        ),
      );
    }
    return MobileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Center(child: CapsuleArtwork(code: cap.code, width: 235)),
          Semantics(
            identifier: 'sealed-receipt',
            child: Text('封存完成', style: context.heading(27)),
          ),
          Text(
            paper ? '《${cap.title}》' : cap.title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 620),
            builder: (context, elapsed, _) => Semantics(
              label: cap.code,
              identifier: 'seal-code',
              child: ExcludeSemantics(
                child: Row(
                  spacing: 4,
                  children: [
                    for (var index = 0; index < cap.code.length; index++) ...[
                      if (index == 4) const SizedBox(width: 4),
                      Expanded(
                        child: _digit(
                          cap.code[index],
                          ((elapsed - index * .07) / .50).clamp(0.0, 1.0),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Text(
            '开启于 ${fmtDateTime(cap.openAt)}',
            style: TextStyle(color: c.textSecondary, fontSize: 13),
          ),
          CapsuleCopyActions(key: ValueKey(cap.code), code: cap.code),
          HtButton(
            label: '查看这枚胶囊',
            fullWidth: true,
            onPressed: () => context.push(
              detailLocation(context, cap.code),
              extra: (capsule: cap, revision: widget.session),
            ),
          ),
          HtButton(
            label: '再写一枚',
            fullWidth: true,
            variant: HtVariant.ghost,
            onPressed: () => setState(() => _receipt = null),
          ),
        ],
      ),
    );
  }

  Widget _digit(String text, double progress) {
    final c = context.colors;
    final transform = Matrix4.identity();
    if (!context.paper) {
      transform
        ..setEntry(3, 2, .002)
        ..rotateX((1 - progress) * 1.48);
    }
    return Opacity(
      opacity: progress,
      child: Transform(
        alignment: Alignment.center,
        transform: transform,
        child: Transform.translate(
          offset: Offset(0, context.paper ? 8 * (1 - progress) : 0),
          child: Container(
            alignment: Alignment.center,
            height: 43,
            decoration: BoxDecoration(
              color: c.surface3,
              border: Border.all(color: c.borderSubtle),
              borderRadius: BorderRadius.circular(c.radiusSm),
            ),
            child: Text(
              text,
              style: TextStyle(
                color: c.signalPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 19,
                fontFamilyFallback: AppFont.mono,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

DateTime _preset(String key) {
  final now = DateTime.now();
  DateTime yearMonthDay(int year, int month, int day) {
    final monthStart = DateTime(year, month);
    final last = DateTime(monthStart.year, monthStart.month + 1, 0).day;
    return DateTime(monthStart.year, monthStart.month, day.clamp(1, last), 9);
  }

  return clampOpening(switch (key) {
    '1m' => now.add(const Duration(seconds: 125)),
    'tm' => DateTime(now.year, now.month, now.day + 1, 9),
    '1w' => DateTime(now.year, now.month, now.day + 7, 9),
    '1mo' => yearMonthDay(now.year, now.month + 1, now.day),
    '1y' => yearMonthDay(now.year + 1, now.month, now.day),
    '5y' => yearMonthDay(now.year + 5, now.month, now.day),
    _ => latestOpening(now).subtract(const Duration(minutes: 1)),
  }, now);
}
