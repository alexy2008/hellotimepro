import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'core/api.dart';
import 'core/writer.dart';

final api = Api();
late Writer writer;
late LocalFiles local;
final session = NotifierProvider<Session, Json?>(Session.new);

class LocalFiles {
  final Directory dir;
  final bool temporary;
  LocalFiles(this.dir, this.temporary);
  final vault = const FlutterSecureStorage();
  bool fallback = false;
  Json prefs = {};
  File file(String name) => File('${dir.path}/$name.json');
  static Future<LocalFiles> open(bool tour) async {
    final root = await getApplicationSupportDirectory();
    final dir = tour ? await root.createTemp('tour-') : root;
    final local = LocalFiles(dir, tour);
    local.prefs = await local.read('settings');
    return local;
  }

  Future<Json> read(String name) async {
    try {
      return jsonDecode(await file(name).readAsString());
    } on FileSystemException {
      return {};
    } on FormatException {
      return {};
    }
  }

  Future<void> _pending = Future.value();
  Future<void> write(String name, Json value) {
    final data = jsonEncode(value);
    return _pending = _pending.catchError((_) {}).then((_) async {
      final tmp = File('${file(name).path}.tmp');
      await tmp.writeAsString(data, flush: true);
      await Process.run('/bin/chmod', ['600', tmp.path]);
      await tmp.rename(file(name).path);
    });
  }

  String get vaultKey => temporary
      ? 'timesand.tour.${dir.uri.pathSegments.where((s) => s.isNotEmpty).last}'
      : 'timesand.session';
  String get label => fallback ? '本地凭据文件（0600）' : 'macOS 钥匙串';
  Future<Json> tokens() async {
    if (await file("session").exists()) {
      fallback = true;
      return read("session");
    }
    try {
      final saved = await vault.read(key: vaultKey);
      if (saved != null) return jsonDecode(saved);
    } catch (_) {
      fallback = true;
    }
    final saved = await read('session');
    if (saved.isNotEmpty) fallback = true;
    return saved;
  }

  Future<void> saveTokens() async {
    final value = {if (api.refresh != null) 'refresh': api.refresh};
    if (!fallback) {
      try {
        if (value.isEmpty) {
          await vault.delete(key: vaultKey);
        } else {
          await vault.write(key: vaultKey, value: jsonEncode(value));
          if (await vault.read(key: vaultKey) != jsonEncode(value)) {
            throw StateError("钥匙串写入后读回失败");
          }
        }
        if (await file('session').exists()) await file('session').delete();
        return;
      } catch (_) {
        fallback = true;
      }
    }
    await write('session', value);
  }
}

class Session extends Notifier<Json?> {
  @override
  Json? build() {
    api.lost = () => clear();
    return null;
  }

  void clear() {
    writer.interrupt();
    writer = Writer(api);
    state = null;
  }

  Future<void> restore() async {
    final saved = await local.tokens();
    if (saved['refresh'] == null) return;
    api.replace(null, saved['refresh']);
    try {
      state = await api.call('/me');
    } on ApiError {
      /* 离线时保留尚未被拒绝的会话 */
    }
  }

  Future<void> authenticate(String path, Json body) async {
    final data = await api.call(
      '/auth/$path',
      method: 'POST',
      auth: false,
      body: body,
    );
    api.replace(data['accessToken'], data['refreshToken']);
    writer = Writer(api);
    state = data['user'];
    await local.saveTokens();
  }

  void update(Json user) => state = user;
  Future<void> logout() async {
    final token = api.refresh;
    api.replace(null, null);
    clear();
    await local.saveTokens();
    try {
      await api.call(
        '/auth/logout',
        method: 'POST',
        auth: false,
        body: {'refreshToken': token},
      );
    } catch (_) {}
  }
}
