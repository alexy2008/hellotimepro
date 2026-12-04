import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'remote_svg.dart';

class AvatarPicker extends StatelessWidget {
  const AvatarPicker({
    super.key,
    required this.avatars,
    required this.value,
    required this.onChange,
  });
  final List<Avatar> avatars;
  final String? value;
  final ValueChanged<String> onChange;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shape = BorderRadius.circular(context.paper ? c.radiusSm : 40);
    return GridView.count(
      crossAxisCount: 5,
      crossAxisSpacing: 5,
      mainAxisSpacing: 5,
      childAspectRatio: 1.08,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final avatar in avatars)
          Semantics(
            identifier: 'avatar-${avatar.id}',
            label: avatar.name,
            selected: value == avatar.id,
            button: true,
            child: InkWell(
              borderRadius: shape,
              onTap: () => onChange(avatar.id),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: shape,
                  border: value == avatar.id
                      ? Border.all(color: c.signalPrimary, width: 2)
                      : null,
                ),
                child: Center(
                  child: AvatarView(
                    avatarId: avatar.id,
                    nickname: avatar.name,
                    size: 37,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
