import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../stores/providers.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import '../widgets/main_layout.dart';
import '../widgets/mobile_shell.dart';
import '../widgets/remote_svg.dart';

final _health = FutureProvider.autoDispose<HealthData>(
  (ref) => ref.read(apiClientProvider).health(),
);

class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final health = ref.watch(_health);
    final api = ref.read(apiClientProvider);
    final data = health.asData?.value;
    final db = data?.stack.items
        .where((i) => i.role == 'database')
        .firstOrNull
        ?.name;
    return Container2(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text('关于 HelloTime Pro', style: context.heading(27)),
          Text(
            '写下一段话，把它封存到未来。HelloTime Pro 是多技术栈教学项目，各端共用 API 契约和设计令牌。',
            style: TextStyle(color: c.textSecondary, height: 1.6),
          ),
          MobileCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Text('移动端技术栈', style: context.heading(20)),
                const Wrap(
                  spacing: 14,
                  runSpacing: 5,
                  children: [
                    Text('Flutter'),
                    Text('Dart'),
                    Text('Riverpod'),
                    Text('go_router'),
                  ],
                ),
                Text(
                  'Flutter 负责 iOS 与 Android 的界面和动画，Riverpod 管理外观、会话与胶囊状态。',
                  style: TextStyle(color: c.textSecondary),
                ),
              ],
            ),
          ),
          if (health.isLoading) const Text('正在检查后端…'),
          if (health.hasError) ...[
            const HtAlert(variant: AlertVariant.danger, text: '无法连接后端，请重试。'),
            HtButton(
              label: '重试',
              variant: HtVariant.ghost,
              onPressed: () => ref.invalidate(_health),
            ),
          ],
          if (data != null)
            MobileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Text('后端技术栈', style: context.heading(20)),
                  Text(
                    '服务在线 · API ${data.version} · ${db ?? '—'}',
                    style: TextStyle(color: c.successFg),
                  ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      for (final item in data.stack.items)
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 4,
                          children: [
                            if (item.iconUrl != null)
                              SvgIcon(
                                url: api.resolveAsset(item.iconUrl!),
                                size: 32,
                              ),
                            Text(
                              '${item.name} ${item.version}',
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  Text(
                    data.stack.summary,
                    style: TextStyle(color: c.textSecondary, height: 1.6),
                  ),
                ],
              ),
            ),
          Text('MIT', style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
      ),
    );
  }
}
