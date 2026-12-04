import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../stores/auth.dart';
import '../stores/capsule.dart';
import '../stores/providers.dart';
import '../theme/app_theme.dart';
import '../widgets/capsule_card.dart';
import '../widgets/capsule_code_input.dart';
import '../widgets/main_layout.dart';
import '../widgets/mobile_shell.dart';

final _recent = FutureProvider.autoDispose<List<CapsuleListItem>>((ref) async {
  final auth = ref.watch(
    authProvider.select((s) => (s.revision, s.isAuthenticated)),
  );
  ref.watch(capsuleRevisionProvider);
  if (!auth.$2) return [];
  return (await ref.read(apiClientProvider).myCapsules(pageSize: 3)).items;
});

class OpenPage extends ConsumerWidget {
  const OpenPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(_recent).asData?.value ?? [];
    return Container2(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 13,
        children: [
          MobileCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Text('开启一枚胶囊', style: context.heading(26)),
                const Text('输入收到的 8 位胶囊码。时间到了，就可以读到里面的内容。'),
                const CapsuleCodeInput(),
              ],
            ),
          ),
          if (items.isNotEmpty) Text('我最近封存的', style: context.heading(20)),
          for (final item in items)
            CapsuleCard(capsule: item, key: ValueKey(item.id)),
        ],
      ),
    );
  }
}
