import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../stores/plaza.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import 'mobile_shell.dart';

class PlazaToolbar extends ConsumerStatefulWidget {
  const PlazaToolbar({super.key});
  @override
  ConsumerState<PlazaToolbar> createState() => _PlazaToolbarState();
}

class _PlazaToolbarState extends ConsumerState<PlazaToolbar> {
  late final _ctrl = TextEditingController(text: ref.read(plazaProvider).q);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(plazaProvider);
    final notifier = ref.read(plazaProvider.notifier);
    final c = context.colors;
    final paper = context.paper;
    final pill = OutlineInputBorder(
      borderRadius: BorderRadius.circular(40),
      borderSide: BorderSide(color: c.borderDefault),
    );
    final search = htInputDecoration(
      context,
      hint: '搜索标题或昵称…',
      suffix: !paper && s.q.isNotEmpty
          ? IconButton(
              tooltip: '清空搜索',
              onPressed: () {
                _ctrl.clear();
                notifier.setQ('');
              },
              icon: const Icon(Icons.close, size: 18),
            )
          : null,
    );
    Widget label(String v) =>
        Text(v, style: TextStyle(color: c.textMuted, fontSize: 12));
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 7,
      children: [
        label('排序'),
        SkinSegments(
          choices: const [('new', '最新'), ('hot', '热门')],
          selected: s.sort,
          tag: 'sort-option',
          onSelect: notifier.setSort,
        ),
        label('状态'),
        SkinSegments(
          choices: [
            for (final (key, label) in const [
              ('all', '全部'),
              ('unopened', '封存中'),
              ('opened', '已开启'),
            ])
              (
                key,
                s.stats?.counts[key] == null
                    ? label
                    : '$label ${s.stats!.counts[key]}',
              ),
          ],
          selected: s.filter,
          tag: 'filter-option',
          onSelect: notifier.setFilter,
        ),
        Semantics(
          identifier: 'plaza-search',
          child: TextField(
            key: const ValueKey('plaza-search'),
            controller: _ctrl,
            autocorrect: false,
            onChanged: notifier.setQ,
            textInputAction: TextInputAction.search,
            inputFormatters: [
              TextInputFormatter.withFunction(
                (old, next) => next.text.runes.length <= 50 ? next : old,
              ),
            ],
            decoration: paper
                ? search
                : search.copyWith(
                    prefixIcon: const Icon(Icons.search, size: 18),
                    border: pill,
                    enabledBorder: pill,
                    focusedBorder: pill.copyWith(
                      borderSide: BorderSide(color: c.signalPrimary),
                    ),
                  ),
          ),
        ),
      ],
    );
    return paper
        ? fields
        : MobileCard(padding: const EdgeInsets.all(12), child: fields);
  }
}
