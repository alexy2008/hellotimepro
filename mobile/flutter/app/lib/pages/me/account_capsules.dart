import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/models.dart';
import '../../stores/auth.dart';
import '../../stores/capsule.dart';
import '../../theme/app_theme.dart';
import '../../theme/components.dart';
import '../../widgets/capsule_card.dart';
import '../../widgets/main_layout.dart';
import '../../widgets/mobile_shell.dart';

class AccountCapsules extends ConsumerStatefulWidget {
  const AccountCapsules({super.key, required this.favorites});
  final bool favorites;
  @override
  ConsumerState<AccountCapsules> createState() => _AccountCapsulesState();
}

class _AccountCapsulesState extends ConsumerState<AccountCapsules> {
  bool _modifying = false, _active = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (active && !_active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _active && ref.read(authProvider).isAuthenticated) {
          ref.read(capsuleProvider.notifier).fetchList(widget.favorites);
        }
      });
    }
    _active = active;
  }

  Future<void> _remove(CapsuleListItem item) async {
    if (_modifying) return;
    if (!widget.favorites &&
        !await confirmAction(context, '删除这枚胶囊？', '删除后不可恢复，收藏也会被移除。', '删除')) {
      return;
    }
    if (!mounted) return;
    setState(() => _modifying = true);
    try {
      final notifier = ref.read(capsuleProvider.notifier);
      if (widget.favorites) {
        await notifier.toggleFavorite(item.id, true, item.favoriteCount);
      } else {
        await notifier.deleteCapsule(item.id);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiException ? e.message : '操作失败，请重试。')),
        );
      }
    } finally {
      if (mounted) setState(() => _modifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(capsuleProvider);
    final favorites = widget.favorites;
    final slice = favorites ? list.favorites : list.mine;
    final c = context.colors;
    return MobileList(
      spacing: 12,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '共 ${slice.total} 条',
                style: TextStyle(color: c.textMuted),
              ),
            ),
            if (!favorites)
              HtButton(
                label: '写一枚胶囊',
                size: HtSize.sm,
                onPressed: () => context.go('/create'),
              ),
          ],
        ),
        if (slice.error != null) ...[
          HtAlert(text: slice.error!, variant: AlertVariant.danger),
          HtButton(
            label: '重试',
            variant: HtVariant.ghost,
            onPressed: () =>
                ref.read(capsuleProvider.notifier).fetchList(favorites),
          ),
        ] else if (slice.items.isEmpty && (slice.loading || slice.loaded == 0))
          const Center(child: CircularProgressIndicator())
        else if (slice.items.isEmpty)
          Text(
            favorites ? '还没有收藏任何胶囊' : '还没有创建任何胶囊',
            style: TextStyle(color: c.textMuted),
          ),
        for (final item in slice.items)
          CapsuleCard(
            key: ValueKey(item.id),
            capsule: item,
            showCreator: favorites,
            right: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (!favorites)
                  Text(
                    '♥ ${item.favoriteCount}',
                    style: TextStyle(color: c.favoriteActive),
                  ),
                HtButton(
                  label: favorites ? '取消收藏' : '删除',
                  size: HtSize.sm,
                  variant: favorites ? HtVariant.ghost : HtVariant.danger,
                  onPressed: _modifying ? null : () => _remove(item),
                ),
              ],
            ),
          ),
        if (slice.items.length < slice.total)
          Semantics(
            identifier: 'list-next',
            child: HtButton(
              label: '加载更多',
              variant: HtVariant.ghost,
              loading: slice.loading,
              onPressed: () => ref
                  .read(capsuleProvider.notifier)
                  .fetchList(favorites, more: true),
            ),
          ),
      ],
    );
  }
}
