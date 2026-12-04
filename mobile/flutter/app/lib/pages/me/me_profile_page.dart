import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/models.dart';
import '../../stores/auth.dart';
import '../../stores/providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/components.dart';
import '../../utils/format.dart';
import '../../widgets/avatar_picker.dart';
import '../../widgets/main_layout.dart';
import '../../widgets/mobile_shell.dart';

final _avatars = FutureProvider.autoDispose<List<Avatar>>(
  (ref) => ref.read(apiClientProvider).avatars(),
);

class MeProfilePage extends ConsumerWidget {
  const MeProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    return auth.user == null
        ? const SizedBox()
        : _ProfileForm(key: ValueKey(auth.revision), user: auth.user!);
  }
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm({super.key, required this.user});
  final User user;
  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  late final _nickname = TextEditingController(text: widget.user.nickname);
  late String _avatar = widget.user.avatarId;
  final _current = TextEditingController(),
      _new = TextEditingController(),
      _confirmation = TextEditingController();
  bool _saving = false, _changing = false;
  ({String text, AlertVariant tone})? _profileNote, _passwordNote;

  @override
  void dispose() {
    for (final field in [_nickname, _current, _new, _confirmation]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final user = ref.read(authProvider).user;
    if (user == null) return;
    final nick = _nickname.text.trim();
    if (nick != user.nickname && !validNickname(nick)) {
      setState(
        () => _profileNote = (
          text: '昵称须为 2–20 位字母、数字、下划线或连字符。',
          tone: AlertVariant.danger,
        ),
      );
      return;
    }
    if (nick == user.nickname && _avatar == user.avatarId) {
      setState(() => _profileNote = (text: '没有改动', tone: AlertVariant.info));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _profileNote = null;
    });
    try {
      final updated = await ref
          .read(apiClientProvider)
          .updateProfile(
            UpdateProfileRequest(
              nickname: nick == user.nickname ? null : nick,
              avatarId: _avatar == user.avatarId ? null : _avatar,
            ),
          );
      if (!mounted) return;
      ref.read(authProvider.notifier).updateUser(updated);
      setState(() => _profileNote = (text: '已保存', tone: AlertVariant.success));
    } catch (e) {
      if (mounted) {
        setState(
          () => _profileNote = (
            text: e is ApiException ? e.message : '保存失败，请重试。',
            tone: AlertVariant.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    if (_changing) return;
    final error = _current.text.isEmpty
        ? '请填写当前密码。'
        : !validNewPassword(_new.text)
        ? '新密码须为 8–128 位，并含字母和数字。'
        : _new.text != _confirmation.text
        ? '两次输入的新密码不一致。'
        : null;
    if (error != null) {
      setState(() => _passwordNote = (text: error, tone: AlertVariant.danger));
      return;
    }
    FocusScope.of(context).unfocus();
    final session = ref.read(authProvider.notifier);
    setState(() {
      _changing = true;
      _passwordNote = null;
    });
    try {
      await ref
          .read(apiClientProvider)
          .changePassword(
            ChangePasswordRequest(
              currentPassword: _current.text,
              newPassword: _new.text,
            ),
          );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('密码已更新，请重新登录。')));
        context.go(loginLocation('/me'));
      }
      await session.logout(callServer: false);
    } catch (e) {
      if (mounted) {
        setState(
          () => _passwordNote = (
            text: e is ApiException ? e.message : '修改失败，请重试。',
            tone: AlertVariant.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatars = ref.watch(_avatars);
    final user = widget.user;
    final c = context.colors;
    return Container2(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          MobileCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text('基本信息', style: context.heading(20)),
                const FieldLabel('邮箱'),
                Text(user.email, style: TextStyle(color: c.textMuted)),
                const FieldLabel('昵称'),
                TextField(
                  controller: _nickname,
                  decoration: htInputDecoration(context),
                  inputFormatters: [
                    TextInputFormatter.withFunction(
                      (old, next) => next.text.runes.length <= 20 ? next : old,
                    ),
                  ],
                ),
                const FieldLabel('头像'),
                if (avatars.isLoading)
                  const Center(child: CircularProgressIndicator()),
                if (avatars.hasError)
                  HtButton(
                    label: '重试加载头像',
                    variant: HtVariant.ghost,
                    onPressed: () => ref.invalidate(_avatars),
                  ),
                if (avatars.asData != null)
                  AvatarPicker(
                    avatars: avatars.asData!.value,
                    value: _avatar,
                    onChange: (id) => setState(() => _avatar = id),
                  ),
                if (_profileNote != null)
                  HtAlert(
                    text: _profileNote!.text,
                    variant: _profileNote!.tone,
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 8,
                  children: [
                    HtButton(
                      label: '重置',
                      variant: HtVariant.ghost,
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                              _nickname.text = user.nickname;
                              _avatar = user.avatarId;
                            }),
                    ),
                    HtButton(label: '保存更改', loading: _saving, onPressed: _save),
                  ],
                ),
              ],
            ),
          ),
          MobileCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text('修改密码', style: context.heading(20)),
                for (final (label, field) in [
                  ('当前密码', _current),
                  ('新密码', _new),
                  ('确认新密码', _confirmation),
                ]) ...[
                  FieldLabel(label),
                  TextField(
                    controller: field,
                    obscureText: true,
                    decoration: htInputDecoration(context),
                  ),
                ],
                if (_passwordNote != null)
                  HtAlert(
                    text: _passwordNote!.text,
                    variant: _passwordNote!.tone,
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: HtButton(
                    label: '更新密码',
                    loading: _changing,
                    onPressed: _changePassword,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
