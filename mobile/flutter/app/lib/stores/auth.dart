import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import 'providers.dart';

class AuthState {
  const AuthState({
    this.user,
    this.accessToken,
    this.refreshToken,
    this.revision = 0,
  });
  final User? user;
  final String? accessToken, refreshToken;
  final int revision;
  bool get isAuthenticated => user != null;
}

class AuthNotifier extends Notifier<AuthState> {
  static const _key = 'hellotime.auth';

  @override
  AuthState build() {
    final api = ref.read(apiClientProvider);
    api.sessionRevision = () => state.revision;
    api.getAccessToken = () => state.accessToken;
    api.getRefreshToken = () => state.refreshToken;
    api.onTokensRefreshed = patchTokens;
    api.onAuthLost = _clear;
    final raw = ref.read(sharedPrefsProvider).getString(_key);
    if (raw != null) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        final rt = json['refreshToken'] as String?;
        if (rt != null && json['user'] != null) {
          return AuthState(
            user: User.fromJson(json['user'] as Map<String, dynamic>),
            refreshToken: rt,
          );
        }
      } catch (_) {
        // 损坏的会话按匿名状态处理。
      }
    }
    return const AuthState();
  }

  void _persist() {
    ref
        .read(sharedPrefsProvider)
        .setString(
          _key,
          jsonEncode({
            'user': state.user?.toJson(),
            'refreshToken': state.refreshToken,
          }),
        );
  }

  void setTokens(AuthTokens t) {
    state = AuthState(
      user: t.user,
      accessToken: t.accessToken,
      refreshToken: t.refreshToken,
      revision: state.revision + 1,
    );
    _persist();
  }

  void patchTokens(String accessToken, String refreshToken) {
    state = AuthState(
      user: state.user,
      accessToken: accessToken,
      refreshToken: refreshToken,
      revision: state.revision,
    );
    _persist();
  }

  void _clear() {
    final owner = state.user?.id;
    ref.read(sharedPrefsProvider).remove(_key);
    if (owner != null) {
      ref.read(sharedPrefsProvider).remove('hellotime.draft.$owner');
    }
    state = AuthState(revision: state.revision + 1);
  }

  void updateUser(User u) {
    if (u.id != state.user?.id) return;
    state = AuthState(
      user: u,
      accessToken: state.accessToken,
      refreshToken: state.refreshToken,
      revision: state.revision,
    );
    _persist();
  }

  Future<void> logout({bool callServer = true}) async {
    final rt = state.refreshToken;
    final api = ref.read(apiClientProvider);
    _clear();
    if (callServer && rt != null) {
      try {
        await api.logout(rt);
      } catch (_) {
        // 本机已退出，远端登出只在令牌可用时补做。
      }
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
