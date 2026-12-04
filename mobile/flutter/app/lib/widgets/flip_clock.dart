import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../utils/format.dart';

class FlipClock extends StatelessWidget {
  const FlipClock({super.key, required this.countdown});
  final Countdown countdown;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 7,
    children: [
      _unit(context, countdown.days, '天'),
      _unit(context, countdown.hours, '时'),
      _unit(context, countdown.minutes, '分'),
      _unit(context, countdown.seconds, '秒'),
    ],
  );

  Widget _unit(BuildContext context, int value, String label) {
    final c = context.colors;
    final paper = context.paper;
    final text = pad2(value);
    return Expanded(
      flex: label == '天' && value > 99 ? 14 : 10,
      child: Column(
        spacing: 5,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(c.radiusSm),
            child: Container(
              color: c.surface3,
              alignment: Alignment.center,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: context.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    transitionBuilder: (child, animation) {
                      if (paper) {
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, .26),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      }
                      return AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (context, child) {
                          final value = animation.value;
                          final incoming =
                              animation.status != AnimationStatus.reverse;
                          final shown = incoming ? value >= .5 : value > .5;
                          final angle =
                              (1 - value) * math.pi * (incoming ? 1 : -1);
                          return Opacity(
                            opacity: shown ? 1 : 0,
                            child: Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, .002)
                                ..rotateX(angle),
                              child: child,
                            ),
                          );
                        },
                      );
                    },
                    child: Text(
                      text,
                      key: ValueKey(text),
                      maxLines: 1,
                      style: TextStyle(
                        color: c.capsuleSealedAccent,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                        fontFamilyFallback: AppFont.mono,
                      ),
                    ),
                  ),
                  if (!paper)
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment.center,
                        child: SizedBox(
                          width: double.infinity,
                          height: 1,
                          child: ColoredBox(color: c.borderSubtle),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Text(label, style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
      ),
    );
  }
}
