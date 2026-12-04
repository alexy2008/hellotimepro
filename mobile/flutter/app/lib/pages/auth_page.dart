import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/models.dart';
import '../stores/auth.dart';
import '../stores/providers.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import '../utils/format.dart';
import '../widgets/avatar_picker.dart';
import '../widgets/main_layout.dart';
import '../widgets/mobile_shell.dart';

class AuthPage extends ConsumerStatefulWidget {
  const AuthPage({super.key, this.register = false, this.redirect});
  final bool register;
  final String? redirect;
  @override
  ConsumerState<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends ConsumerState<AuthPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  late bool _register = widget.register;
  List<Avatar>? _avatars;
  String? _avatar, _error;
  bool _avatarFailed = false, _busy = false, _avatarBusy = false;

  @override
  void initState() {
    super.initState();
    if (_register) _loadAvatars();
  }

  Future<void> _loadAvatars() async {
    if (_avatarBusy || _avatars != null) return;
    setState(() {
      _avatarBusy = true;
      _avatarFailed = false;
    });
    try {
      final list = await ref.read(apiClientProvider).avatars();
      if (mounted) {
        setState(() {
          _avatars = list;
          _avatar ??= list.firstOrNull?.id;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _avatarFailed = true);
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final nickname = _nickname.text.trim();
    final password = _password.text;
    final email = _email.text.trim();
    final error = email.isEmpty || password.isEmpty
        ? '请填写邮箱和密码。'
        : _register && !validNickname(nickname)
        ? '昵称须为 2–20 位字母、数字、下划线或连字符。'
        : _register && !validNewPassword(password)
        ? '密码须为 8–128 位，并含字母和数字。'
        : _register && _avatar == null
        ? '请选择一个头像。'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = ref.read(apiClientProvider);
    final revision = ref.read(authProvider).revision;
    try {
      final tokens = _register
          ? await api.register(
              RegisterRequest(
                email: email,
                password: password,
                nickname: nickname,
                avatarId: _avatar!,
              ),
            )
          : await api.login(LoginRequest(email: email, password: password));
      if (!mounted || revision != ref.read(authProvider).revision) return;
      ref.read(authProvider.notifier).setTokens(tokens);
      context.go(authReturn(widget.redirect, _register ? '/create' : '/me'));
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is ApiException ? e.message : '暂时无法提交，请重试。');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _nickname.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Container2(
      child: MobileCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 13,
          children: [
            SkinSegments(
              choices: const [('login', '登录'), ('register', '注册')],
              selected: _register ? 'register' : 'login',
              tag: 'auth-mode',
              onSelect: (v) {
                if (_busy) return;
                setState(() {
                  _register = v == 'register';
                  _error = null;
                });
                if (_register) _loadAvatars();
              },
            ),
            Text(_register ? '注册新身份' : '欢迎回来', style: context.heading(26)),
            const FieldLabel('邮箱'),
            Semantics(
              identifier: 'auth-email',
              child: TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: htInputDecoration(context, hint: 'you@example.com'),
                autocorrect: false,
              ),
            ),
            if (_register) ...[
              const FieldLabel('昵称'),
              Semantics(
                identifier: 'auth-nickname',
                child: TextField(
                  controller: _nickname,
                  inputFormatters: [
                    TextInputFormatter.withFunction(
                      (old, next) => next.text.runes.length <= 20 ? next : old,
                    ),
                  ],
                  decoration: htInputDecoration(context, hint: '2–20 个字符'),
                ),
              ),
            ],
            const FieldLabel('密码'),
            Semantics(
              identifier: 'auth-password',
              child: TextField(
                controller: _password,
                obscureText: true,
                onSubmitted: (_) => _submit(),
                decoration: htInputDecoration(
                  context,
                  hint: _register ? '至少 8 位，含字母和数字' : null,
                ),
              ),
            ),
            if (_register) ...[
              const FieldLabel('选择头像'),
              if (_avatarBusy)
                const Center(child: CircularProgressIndicator())
              else if (_avatarFailed)
                HtButton(
                  label: '重试加载头像',
                  variant: HtVariant.ghost,
                  onPressed: _loadAvatars,
                )
              else
                AvatarPicker(
                  avatars: _avatars ?? [],
                  value: _avatar,
                  onChange: (id) => setState(() => _avatar = id),
                ),
            ],
            if (_error != null)
              HtAlert(variant: AlertVariant.danger, text: _error!),
            Semantics(
              identifier: 'auth-submit',
              child: HtButton(
                label: _register ? '创建账号' : '登录',
                loading: _busy,
                fullWidth: true,
                onPressed: _submit,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
