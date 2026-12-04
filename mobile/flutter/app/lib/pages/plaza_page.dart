import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../stores/capsule.dart';
import '../stores/plaza.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import '../utils/format.dart';
import '../widgets/capsule_artwork.dart';
import '../widgets/capsule_card.dart';
import '../widgets/capsule_code_input.dart';
import '../widgets/main_layout.dart';
import '../widgets/mobile_shell.dart';
import '../widgets/pagination.dart';
import '../widgets/plaza_toolbar.dart';

class PlazaPage extends ConsumerStatefulWidget {
  const PlazaPage({super.key});
  @override
  ConsumerState<PlazaPage> createState() => _PlazaPageState();
}

class _PlazaPageState extends ConsumerState<PlazaPage> {
  bool _active = false;
  late final _notifier = ref.read(plazaProvider.notifier);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (_active == active) return;
    _active = active;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _active == active) {
        if (active) {
          _notifier.activate();
        } else {
          _notifier.deactivate();
        }
      }
    });
  }

  @override
  void dispose() {
    _notifier.deactivate();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(capsuleRevisionProvider, (_, _) {
      if (_active) _notifier.fetch();
    });
    final view = ref.watch(plazaProvider);
    final c = context.colors;
    final paper = context.paper;
    final data = view.result;
    final stats = view.stats;
    return MobileList(
      children: [
        MobileCard(
          decoration: cardDecoration(context).copyWith(
            gradient: paper
                ? null
                : LinearGradient(
                    colors: [
                      c.surface1,
                      Color.alphaBlend(
                        c.accentPrimary.withValues(alpha: .15),
                        c.surface1,
                      ),
                      c.surface1,
                    ],
                  ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 11,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: paper
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      spacing: 6,
                      children: [
                        Text.rich(
                          TextSpan(
                            text: '把此刻，寄给',
                            children: [
                              TextSpan(
                                text: '未来',
                                style: TextStyle(color: c.signalPrimary),
                              ),
                            ],
                          ),
                          style: context.heading(27),
                          textAlign: paper ? TextAlign.start : TextAlign.center,
                        ),
                        Text(
                          paper ? '写一封信，交给未来的某一天。' : '选一个未来的时刻，把此刻封进胶囊。',
                          textAlign: paper ? TextAlign.start : TextAlign.center,
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (paper)
                    Transform.rotate(
                      angle: -.12,
                      child: const CapsuleArtwork(width: 100),
                    ),
                ],
              ),
              HtButton(
                key: const ValueKey('home-create'),
                label: '写一枚胶囊',
                fullWidth: true,
                onPressed: () => guardedTab(context, ref, '/create'),
              ),
              const Text(
                '手里有胶囊码？',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const CapsuleCodeInput(),
            ],
          ),
        ),
        Semantics(
          identifier: 'plaza-stats',
          child: MobileCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 9,
              children: [
                Text('广场概览', style: context.heading(20)),
                Row(
                  children: [
                    for (final (k, label) in const [
                      ('all', '全部'),
                      ('unopened', '封存中'),
                      ('opened', '已开启'),
                    ])
                      Expanded(
                        child: Semantics(
                          identifier: 'stat-$k',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                stats?.counts[k]?.toString() ?? '—',
                                style: TextStyle(
                                  color: c.signalPrimary,
                                  fontSize: 23,
                                ),
                              ),
                              Text(
                                label,
                                style: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                Text(
                  '最远开启 ${stats?.farthestOpenAt == null ? '—' : fmtDate(stats!.farthestOpenAt!)}',
                  style: TextStyle(color: c.textSecondary, fontSize: 13),
                ),
                Text(
                  '最近开启 ${stats?.nextOpenAt == null ? '—' : fmtDate(stats!.nextOpenAt!)}',
                  style: TextStyle(color: c.textSecondary, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        if (view.featured != null) ...[
          Text('最受期待的一枚', style: context.heading(20)),
          CapsuleCard(capsule: view.featured!),
        ],
        const PlazaToolbar(),
        if (view.error != null) ...[
          HtAlert(
            key: const ValueKey('list-error'),
            text: view.error!,
            variant: AlertVariant.danger,
          ),
          HtButton(
            key: const ValueKey('list-retry'),
            label: '重试',
            variant: HtVariant.ghost,
            onPressed: _notifier.fetch,
          ),
        ] else if (view.loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(25),
              child: CircularProgressIndicator(),
            ),
          )
        else if (data == null || data.items.isEmpty) ...[
          const Text('没有找到符合条件的胶囊', key: ValueKey('list-empty')),
          HtButton(
            label: '写一枚胶囊',
            variant: HtVariant.ghost,
            onPressed: () => guardedTab(context, ref, '/create'),
          ),
        ] else ...[
          for (final cap in data.items)
            CapsuleCard(key: ValueKey(cap.id), capsule: cap),
          Pagination(
            page: view.page,
            totalPages: data.pagination.totalPages,
            onChange: _notifier.setPage,
          ),
        ],
      ],
    );
  }
}
