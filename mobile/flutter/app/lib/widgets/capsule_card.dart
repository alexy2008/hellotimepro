import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/models.dart';
import '../stores/auth.dart';
import '../theme/app_theme.dart';
import '../theme/capsule_colors.dart';
import '../theme/tokens.dart';
import '../utils/format.dart';
import 'capsule_artwork.dart';
import 'favorite_button.dart';
import 'mobile_shell.dart';
import 'remote_svg.dart';

final capsuleNowProvider = StreamProvider.autoDispose<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now());
});

class CapsuleCard extends ConsumerWidget {
  const CapsuleCard({
    super.key,
    required this.capsule,
    this.showCreator = true,
    this.right,
  });
  final CapsuleListItem capsule;
  final bool showCreator;
  final Widget? right;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final paper = context.paper;
    final cap = capsule;
    final opened = cap.isOpened;
    final tone = CapsuleColors(cap.code);
    final radius = BorderRadius.circular(c.radiusLg);
    final author = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (showCreator)
          AvatarView(
            avatarId: cap.creator.avatarId,
            nickname: cap.creator.nickname,
            size: 23,
          ),
        Flexible(
          child: Text(
            showCreator
                ? cap.creator.nickname
                : '封存于 ${fmtDate(cap.createdAt)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ),
      ],
    );
    final art = CapsuleArtwork(
      code: cap.code,
      width: paper ? 110 : 132,
      separation: opened ? 1 : 0,
      letter: opened ? 1 : 0,
      seal: opened ? 0 : 1,
    );
    final title = Text(
      cap.title,
      style: context.heading(20),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final meta = Column(
      crossAxisAlignment: paper
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      spacing: 3,
      children: [
        Text(
          cap.code,
          style: TextStyle(
            color: c.textMuted,
            fontSize: 12,
            fontFamilyFallback: AppFont.mono,
          ),
        ),
        if (!cap.inPlaza)
          Text('未公开', style: TextStyle(color: c.textMuted, fontSize: 12)),
      ],
    );
    return Material(
      color: c.surface1,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: paper
              ? c.borderDefault
              : tone.accent.withValues(alpha: opened ? .56 : .36),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: paper
              ? null
              : RadialGradient(
                  center: Alignment.topLeft,
                  radius: .8,
                  colors: [
                    tone.glow.withValues(alpha: .24),
                    Colors.transparent,
                  ],
                ),
        ),
        child: Column(
          children: [
            Semantics(
              identifier: 'capsule-card',
              button: true,
              child: InkWell(
                onTap: () => context.push(detailLocation(context, cap.code)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 9,
                    children: [
                      if (paper)
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 6,
                                children: [
                                  CapsuleBadge(opened: opened),
                                  title,
                                  meta,
                                ],
                              ),
                            ),
                            art,
                          ],
                        )
                      else ...[
                        Row(
                          children: [
                            art,
                            const Spacer(),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              spacing: 5,
                              children: [
                                CapsuleBadge(opened: opened),
                                meta,
                              ],
                            ),
                          ],
                        ),
                        title,
                        author,
                      ],
                      if (opened) ...[
                        if (cap.contentPreview?.trim().isNotEmpty ?? false)
                          Text(
                            cap.contentPreview!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textSecondary),
                          ),
                        if (paper)
                          Text(
                            '启于 ${fmtDate(cap.openAt)}',
                            style: TextStyle(
                              color: c.capsuleOpenedAccent,
                              fontSize: 12,
                            ),
                          ),
                      ] else
                        _Waiting(
                          capsule: cap,
                          ink: paper ? c.capsuleSealedAccent : tone.accent,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(
              height: 1,
              indent: 14,
              endIndent: 14,
              color: c.borderSubtle,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: paper
                        ? author
                        : Text(
                            fmtDateTime(cap.openAt),
                            style: TextStyle(color: c.textMuted, fontSize: 12),
                          ),
                  ),
                  right ??
                      FavoriteButton(
                        key: ValueKey((
                          ref.watch(authProvider.select((s) => s.revision)),
                          cap.id,
                        )),
                        capsuleId: cap.id,
                        favoritedByMe: cap.favoritedByMe,
                        favoriteCount: cap.favoriteCount,
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Waiting extends ConsumerWidget {
  const _Waiting({required this.capsule, required this.ink});
  final CapsuleListItem capsule;
  final Color ink;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final now = ref.watch(capsuleNowProvider).value ?? DateTime.now();
    final cd = countdownToIso(capsule.openAt, now);
    final time =
        '${cd.days > 0 ? '${cd.days} 天  ' : ''}${pad2(cd.hours)}:${pad2(cd.minutes)}:${pad2(cd.seconds)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        if (context.paper) ...[
          SizedBox(
            width: 115,
            height: 3,
            child: ColoredBox(color: c.borderSubtle),
          ),
          SizedBox(
            width: 92,
            height: 3,
            child: ColoredBox(color: c.borderSubtle),
          ),
        ],
        AnimatedSwitcher(
          duration: context.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 170),
          child: Text(
            context.paper ? '距启封  $time' : '$time  后开启',
            key: ValueKey(time),
            style: TextStyle(
              color: c.capsuleSealedAccent,
              fontSize: 13,
              fontFamilyFallback: AppFont.mono,
            ),
          ),
        ),
        WaitingTrack(
          start: capsule.createdAt,
          end: capsule.openAt,
          now: now,
          ink: ink,
        ),
        if (context.paper)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                fmtDate(capsule.createdAt),
                style: TextStyle(color: c.textMuted, fontSize: 11),
              ),
              Text(
                fmtDate(capsule.openAt),
                style: TextStyle(color: c.textMuted, fontSize: 11),
              ),
            ],
          ),
      ],
    );
  }
}

class CapsuleBadge extends StatelessWidget {
  const CapsuleBadge({super.key, required this.opened, this.detail = false});
  final bool opened, detail;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ink = opened ? c.capsuleOpenedAccent : c.capsuleSealedAccent;
    final label = opened
        ? '已开启'
        : context.paper || detail
        ? '未开启'
        : '封存中';
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (context.paper)
          Container(
            alignment: Alignment.center,
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: opened ? null : ink,
              border: Border.all(color: ink),
              borderRadius: BorderRadius.circular(c.radiusSm),
            ),
            child: Text(
              opened ? '启' : '封',
              style: context
                  .heading(13)
                  .copyWith(color: opened ? ink : c.signalOn),
            ),
          ),
        Container(
          padding: context.paper
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: context.paper
              ? null
              : BoxDecoration(
                  color: ink.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(40),
                ),
          child: Text(
            label,
            style: TextStyle(
              color: ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
