import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/models.dart';
import '../stores/auth.dart';
import '../stores/capsule.dart';
import '../stores/providers.dart';
import '../theme/app_theme.dart';
import '../theme/capsule_colors.dart';
import '../theme/components.dart';
import '../theme/tokens.dart';
import '../utils/format.dart';
import '../widgets/capsule_artwork.dart';
import '../widgets/capsule_card.dart';
import '../widgets/capsule_copy.dart';
import '../widgets/favorite_button.dart';
import '../widgets/flip_clock.dart';
import '../widgets/main_layout.dart';
import '../widgets/mobile_shell.dart';
import '../widgets/remote_svg.dart';

typedef CapsuleHandoff = ({CapsuleDetail capsule, int revision});

class CapsuleByCodePage extends ConsumerStatefulWidget {
  const CapsuleByCodePage({super.key, required this.code, this.handoff});
  final String code;
  final CapsuleHandoff? handoff;
  @override
  ConsumerState<CapsuleByCodePage> createState() => _CapsuleByCodePageState();
}

class _CapsuleByCodePageState extends ConsumerState<CapsuleByCodePage> {
  late final AppLifecycleListener _lifecycle;
  CapsuleDetail? _cap;
  bool _currentRoute = false,
      _active = false,
      _skipFirst = false,
      _missing = false,
      _failed = false;
  bool _revealing = false, _deleting = false;
  int _request = 0, _backoff = 1;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _acceptHandoff();
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _syncActive());
  }

  void _acceptHandoff() {
    final seed = widget.handoff;
    _cap =
        seed?.revision == ref.read(authProvider).revision &&
            seed?.capsule.code == widget.code
        ? seed!.capsule
        : null;
    _skipFirst = _cap != null;
  }

  @override
  void didUpdateWidget(CapsuleByCodePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) {
      _request++;
      _poll?.cancel();
      _revealing = false;
      _missing = false;
      _failed = false;
      _acceptHandoff();
      if (_active) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _load();
        });
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _currentRoute =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _syncActive();
  }

  void _syncActive() {
    final phase = WidgetsBinding.instance.lifecycleState;
    final active =
        _currentRoute && (phase == AppLifecycleState.resumed || phase == null);
    if (active == _active) return;
    _active = active;
    if (!active) {
      _request++;
      _poll?.cancel();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_active) return;
      if (_skipFirst) {
        _skipFirst = false;
        _next();
      } else {
        _load();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _request++;
    _poll?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load({bool polling = false}) async {
    if (!_active) return;
    final id = ++_request;
    _poll?.cancel();
    final code = normalizeCapsuleCode(widget.code);
    if (code.length != 8) {
      setState(() => _missing = true);
      return;
    }
    final session = ref.read(authProvider).revision;
    bool current() =>
        mounted &&
        _active &&
        id == _request &&
        session == ref.read(authProvider).revision;
    try {
      final fresh = await ref.read(apiClientProvider).capsuleByCode(code);
      if (!current()) return;
      setState(() {
        if (_cap?.isOpened == false && fresh.isOpened) {
          _revealing = !context.reduceMotion;
        }
        _cap = fresh;
        _missing = false;
        _failed = false;
      });
      _next(withBackoff: polling);
    } catch (e) {
      if (!current()) return;
      setState(() {
        _missing = e is ApiException && e.status == 404;
        _failed = !_missing;
        if (_missing) _cap = null;
      });
      if (polling && !_missing) _next(withBackoff: true);
    }
  }

  void _next({bool withBackoff = false}) {
    final cap = _cap;
    if (cap == null || cap.isOpened || !_active) return;
    final opening = parseIso(cap.openAt);
    if (opening == null) return;
    final delay = opening.difference(DateTime.now());
    if (!withBackoff) _backoff = 1;
    _poll = Timer(
      delay > Duration.zero
          ? delay + const Duration(milliseconds: 110)
          : withBackoff
          ? Duration(seconds: _backoff)
          : Duration.zero,
      () => _load(polling: true),
    );
    if (withBackoff) _backoff = math.min(_backoff * 2, 5);
  }

  Future<void> _delete(CapsuleDetail cap) async {
    if (_deleting) return;
    final accepted = await confirmAction(
      context,
      '删除这枚胶囊？',
      '删除后不可恢复，收藏也会被移除。',
      '删除',
    );
    if (!accepted || !mounted) return;
    setState(() => _deleting = true);
    try {
      await ref.read(capsuleProvider.notifier).deleteCapsule(cap.id);
      if (mounted && ModalRoute.isCurrentOf(context) == true) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiException ? e.message : '删除失败，请重试。')),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    ref.listen(authProvider.select((s) => s.revision), (_, _) {
      _request++;
      _poll?.cancel();
      setState(() {
        _cap = null;
        _revealing = false;
        _missing = false;
        _failed = false;
      });
      if (_active) _load();
    });
    final c = context.colors;
    final cap = _cap;
    final revealing = _revealing && !context.reduceMotion;
    return Container2(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (_missing)
            MobileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Semantics(
                    identifier: 'detail-not-found',
                    child: Text('查无此码', style: context.heading(25)),
                  ),
                  const Text('这枚胶囊不存在，或已被创建者删除。'),
                  HtButton(
                    label: '返回输入码',
                    variant: HtVariant.ghost,
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/open'),
                  ),
                ],
              ),
            )
          else if (cap == null && !_failed)
            const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (cap != null) ...[
            MobileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      CapsuleBadge(
                        opened: cap.isOpened && !revealing,
                        detail: true,
                      ),
                      Text(
                        cap.inPlaza ? '广场公开' : '未公开',
                        style: TextStyle(color: c.signalPrimary, fontSize: 12),
                      ),
                      Text(
                        cap.code,
                        style: TextStyle(
                          color: c.textMuted,
                          fontSize: 12,
                          fontFamilyFallback: AppFont.mono,
                        ),
                      ),
                    ],
                  ),
                  Semantics(
                    identifier: 'detail-title',
                    child: Text(cap.title, style: context.heading(27)),
                  ),
                  Row(
                    spacing: 7,
                    children: [
                      AvatarView(
                        avatarId: cap.creator.avatarId,
                        nickname: cap.creator.nickname,
                        size: 30,
                      ),
                      Expanded(
                        child: Text(
                          cap.creator.nickname,
                          style: TextStyle(color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '创建于 ${fmtDateTime(cap.createdAt)}',
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (revealing)
              MobileCard(
                child: Column(
                  children: [
                    Text(
                      context.paper ? '正在启封…' : '胶囊正在开启…',
                      style: TextStyle(color: c.signalPrimary),
                    ),
                    CapsuleCeremony(
                      code: cap.code,
                      opening: true,
                      onFinish: () {
                        if (mounted) setState(() => _revealing = false);
                      },
                    ),
                  ],
                ),
              )
            else if (cap.isOpened)
              _Letter(capsule: cap)
            else
              _Sealed(capsule: cap),
            MobileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  CapsuleCopyActions(key: ValueKey(cap.code), code: cap.code),
                  Row(
                    children: [
                      FavoriteButton(
                        key: ValueKey((cap.id, auth.revision)),
                        capsuleId: cap.id,
                        favoritedByMe: cap.favoritedByMe,
                        favoriteCount: cap.favoriteCount,
                        size: FavSize.md,
                        onChange: (fav, count) {
                          if (mounted && _cap?.id == cap.id) {
                            setState(
                              () => _cap = _cap!.copyWith(
                                favoritedByMe: fav,
                                favoriteCount: count,
                              ),
                            );
                          }
                        },
                      ),
                      const Spacer(),
                      if (auth.user?.nickname == cap.creator.nickname)
                        HtButton(
                          label: '删除胶囊',
                          variant: HtVariant.danger,
                          size: HtSize.sm,
                          onPressed: _deleting ? null : () => _delete(cap),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (_failed) ...[
            const HtAlert(variant: AlertVariant.danger, text: '暂时无法读取胶囊，请重试。'),
            HtButton(label: '重试', variant: HtVariant.ghost, onPressed: _load),
          ],
        ],
      ),
    );
  }
}

class _Sealed extends ConsumerWidget {
  const _Sealed({required this.capsule});
  final CapsuleDetail capsule;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(capsuleNowProvider).value ?? DateTime.now();
    final cd = countdownToIso(capsule.openAt, now);
    final c = context.colors;
    return Semantics(
      identifier: 'countdown',
      child: MobileCard(
        child: Column(
          spacing: 11,
          children: [
            CapsuleArtwork(code: capsule.code, width: 218),
            FlipClock(countdown: cd),
            WaitingTrack(
              start: capsule.createdAt,
              end: capsule.openAt,
              now: now,
              ink: context.paper
                  ? c.capsuleSealedAccent
                  : CapsuleColors(capsule.code).accent,
            ),
            Text(
              cd.expired ? '正在确认开启状态…' : '时间未到，内容仍被封存',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _Letter extends StatelessWidget {
  const _Letter({required this.capsule});
  final CapsuleDetail capsule;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MobileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 11,
        children: [
          if (!context.paper)
            SizedBox(
              height: 6,
              child: CustomPaint(painter: _LetterEdge(c.accentPrimary)),
            ),
          Center(
            child: CapsuleArtwork(
              code: capsule.code,
              width: 153,
              separation: 1,
              letter: 1,
              seal: 0,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  '开启于 ${fmtDateTime(capsule.openAt)}',
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
              ),
              Transform.rotate(
                angle: -.15,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.capsuleOpenedAccent),
                    borderRadius: BorderRadius.circular(c.radiusSm),
                  ),
                  child: Text(
                    '启',
                    style: context
                        .heading(19)
                        .copyWith(color: c.capsuleOpenedAccent),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 1),
          if (capsule.content != null)
            Semantics(
              identifier: 'detail-content',
              child: SelectableText(
                capsule.content!,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 15,
                  height: 1.75,
                  fontFamilyFallback: context.paper ? AppFont.display : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LetterEdge extends CustomPainter {
  const _LetterEdge(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink.withValues(alpha: .65)
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 14) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(math.min(size.width, x + 8), 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LetterEdge old) => ink != old.ink;
}
