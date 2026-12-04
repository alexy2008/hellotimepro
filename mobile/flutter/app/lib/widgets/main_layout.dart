import 'package:flutter/material.dart';

class Container2 extends StatelessWidget {
  const Container2({
    super.key,
    required this.child,
    this.maxWidth = 680,
    this.padding = const EdgeInsets.all(16),
  });
  final double maxWidth;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// 保持手机端的容器宽度，只构建视口附近的列表项。
class MobileList extends StatelessWidget {
  const MobileList({super.key, required this.children, this.spacing = 14});
  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: children.length,
        itemBuilder: (_, index) => children[index],
        separatorBuilder: (_, _) => SizedBox(height: spacing),
      ),
    ),
  );
}
