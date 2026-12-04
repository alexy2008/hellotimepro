import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import '../utils/format.dart';

class CapsuleCopyActions extends StatefulWidget {
  const CapsuleCopyActions({super.key, required this.code});
  final String code;
  @override
  State<CapsuleCopyActions> createState() => _CapsuleCopyActionsState();
}

class _CapsuleCopyActionsState extends State<CapsuleCopyActions> {
  String? _feedback;
  Future<void> _copy(bool link) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: link ? capsuleShareUrl(widget.code) : widget.code),
      );
      if (mounted) setState(() => _feedback = link ? '链接已复制' : '胶囊码已复制');
    } catch (_) {
      if (mounted) setState(() => _feedback = '复制失败，请重试。');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: Semantics(
              identifier: 'copy-code',
              child: HtButton(
                label: '复制胶囊码',
                fullWidth: true,
                variant: HtVariant.ghost,
                size: HtSize.sm,
                onPressed: () => _copy(false),
              ),
            ),
          ),
          Expanded(
            child: Semantics(
              identifier: 'copy-link',
              child: HtButton(
                label: '复制分享链接',
                fullWidth: true,
                variant: HtVariant.ghost,
                size: HtSize.sm,
                onPressed: () => _copy(true),
              ),
            ),
          ),
        ],
      ),
      if (_feedback != null)
        Semantics(
          liveRegion: true,
          child: Text(
            _feedback!,
            style: TextStyle(color: context.colors.successFg),
          ),
        ),
    ],
  );
}
