import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../stores/auth.dart';
import '../../stores/capsule.dart';
import '../../theme/app_theme.dart';
import '../../theme/components.dart';
import '../../widgets/main_layout.dart';
import '../../widgets/mobile_shell.dart';
import '../../widgets/remote_svg.dart';

class MeHomePage extends ConsumerWidget {
  const MeHomePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox();
    final stats = ref.watch(myStatsProvider);
    final c = context.colors;
    final s = stats.asData?.value;
    Widget metric(String label, int? value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value?.toString() ?? '—',
            style: TextStyle(color: c.signalPrimary, fontSize: 23),
          ),
          Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
      ),
    );
    return Container2(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          MobileCard(
            child: Row(
              spacing: 12,
              children: [
                AvatarView(
                  avatarId: user.avatarId,
                  nickname: user.nickname,
                  size: 54,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.nickname, style: context.heading(21)),
                      Text(
                        user.email,
                        style: TextStyle(color: c.textMuted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            identifier: 'me-stats',
            child: MobileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Text('个人统计', style: context.heading(20)),
                  Row(
                    children: [
                      metric('已创建', s?.created),
                      metric('已开启', s?.opened),
                      metric('封存中', s?.unopened),
                    ],
                  ),
                  Row(
                    children: [
                      metric('在广场', s?.inPlaza),
                      metric('收到收藏', s?.favoritesReceived),
                      metric('给出收藏', s?.favoritesGiven),
                    ],
                  ),
                  if (stats.hasError)
                    HtButton(
                      label: '重试统计',
                      variant: HtVariant.ghost,
                      onPressed: () => ref.invalidate(myStatsProvider),
                    ),
                ],
              ),
            ),
          ),
          for (final (path, title, icon) in const [
            ('/me/created', '我创建的', Icons.edit_note),
            ('/me/favorites', '我收藏的', Icons.favorite_border),
            ('/me/profile', '账号设置', Icons.settings_outlined),
            ('/about', '关于', Icons.info_outline),
          ])
            MobileCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(icon, color: c.signalPrimary),
                title: Text(title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(path),
              ),
            ),
          HtButton(
            label: '登出',
            variant: HtVariant.danger,
            fullWidth: true,
            onPressed: () {
              context.go('/');
              ref.read(authProvider.notifier).logout();
            },
          ),
        ],
      ),
    );
  }
}
