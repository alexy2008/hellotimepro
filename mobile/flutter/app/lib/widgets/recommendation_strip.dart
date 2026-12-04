import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';

class RecommendationStrip extends StatelessWidget {
  const RecommendationStrip({
    super.key,
    required this.recos,
    required this.busy,
    required this.disabled,
    required this.onPick,
    required this.onRefresh,
  });
  final List<CapsuleRecommendation> recos;
  final bool busy, disabled;
  final ValueChanged<CapsuleRecommendation> onPick;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final paper = context.paper;
    final colors = [c.accentPrimary, c.signalPrimary, c.textLink, c.successFg];
    final radius = BorderRadius.circular(paper ? c.radiusSm : c.radiusMd);
    return Semantics(
      identifier: 'ai-reco',
      child: Column(
        spacing: 8,
        children: [
          Row(
            children: [
              if (!paper)
                Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: c.signalPrimary,
                  ),
                ),
              Expanded(
                child: Text(
                  paper ? '没想好写什么？' : '从一个灵感开始',
                  style: TextStyle(
                    color: paper ? c.textSecondary : c.signalPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              HtButton(
                label: busy ? '换一批中…' : '换一批',
                variant: HtVariant.ghost,
                size: HtSize.sm,
                onPressed: busy || disabled ? null : onRefresh,
              ),
            ],
          ),
          for (var row = 0; row < recos.length; row += 2)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 7,
              children: [
                for (var i = row; i < row + 2; i++)
                  Expanded(
                    child: i >= recos.length
                        ? const SizedBox()
                        : Semantics(
                            identifier: 'reco-chip',
                            button: true,
                            child: InkWell(
                              borderRadius: radius,
                              onTap: busy || disabled
                                  ? null
                                  : () => onPick(recos[i]),
                              child: Ink(
                                decoration: BoxDecoration(
                                  color: paper ? c.surface0 : c.surface3,
                                  borderRadius: radius,
                                  border: Border.all(color: c.borderSubtle),
                                ),
                                child: ClipRRect(
                                  borderRadius: radius,
                                  child: Stack(
                                    children: [
                                      if (paper)
                                        Positioned(
                                          top: 0,
                                          bottom: 0,
                                          left: 0,
                                          width: 3,
                                          child: ColoredBox(
                                            color: colors[i % colors.length],
                                          ),
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.all(9),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          spacing: 4,
                                          children: [
                                            Text(
                                              recos[i].title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                            ),
                                            Text(
                                              recos[i].hint,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: c.textSecondary,
                                                fontSize: 11,
                                              ),
                                            ),
                                            if (!paper)
                                              Text(
                                                '◷ ${recos[i].openInDays} 天后开启',
                                                style: TextStyle(
                                                  color: c.signalPrimary,
                                                  fontSize: 11,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
