import 'dart:async';
import 'package:dio/dio.dart';

typedef Json = Map<String, dynamic>;

class ApiError implements Exception {
  final int status;
  final String message;
  final List details;
  const ApiError(this.status, this.message, [this.details = const []]);
  @override
  String toString() => message;
}

class Capsule {
  final Json raw;
  Capsule(this.raw);
  String get code => raw['code'];
  String get id => raw['id'];
  String get title => raw['title'];
  bool get opened => raw['isOpened'];
  DateTime get at => DateTime.parse(raw['openAt']).toLocal();
  DateTime get created => DateTime.parse(raw['createdAt']).toLocal();
  String get author => raw['creator']['nickname'];
  String get avatar => raw['creator']['avatarId'];
  bool get starred => raw['favoritedByMe'] == true;
  double progress(DateTime now) =>
      (now.difference(created).inMilliseconds /
              at.difference(created).inMilliseconds.clamp(1, 1 << 53))
          .clamp(0, 1);
}

class Api {
  final Dio http;
  late final Dio transport;
  String? access, refresh;
  int generation = 0;
  Future<bool>? _refreshing;
  Future<void> Function()? tokensChanged;
  void Function()? lost;
  Api({Dio? dio})
    : http =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'http://127.0.0.1:9080/api/v1',
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 45),
            ),
          ) {
    transport = Dio(http.options)..httpClientAdapter = http.httpClientAdapter;
    http.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.extra['auth'] == true) {
            if (access == null && refresh != null) await _renew();
            if (access != null) {
              options.headers['Authorization'] = 'Bearer $access';
            }
            options.extra['session'] = generation;
          }
          handler.next(options);
        },
        onError: (e, handler) async {
          final req = e.requestOptions;
          if (e.response?.statusCode != 401 ||
              req.extra['auth'] != true ||
              refresh == null ||
              req.extra['session'] != generation ||
              (e.response?.data is! Map ||
                  e.response?.data['errorCode'] != 'UNAUTHORIZED')) {
            return handler.next(e);
          }
          final sent = req.headers['Authorization'];
          if (sent == 'Bearer $access' && !await _renew()) {
            return handler.next(e);
          }
          if (access == null || req.extra['session'] != generation) {
            return handler.next(e);
          }
          try {
            req.headers['Authorization'] = 'Bearer $access';
            handler.resolve(await transport.fetch(req));
          } on DioException catch (err) {
            handler.reject(err);
          }
        },
      ),
    );
  }
  void replace(String? a, String? r) {
    generation++;
    _refreshing = null;
    access = a;
    refresh = r;
  }

  Future<bool> _renew() => _refreshing ??= _rotate(generation);
  Future<bool> _rotate(int epoch) async {
    try {
      final response = await transport.post(
        '/auth/refresh',
        data: {'refreshToken': refresh},
      );
      final tokens = unpack(response) as Json;
      if (epoch != generation) return false;
      access = tokens['accessToken'];
      refresh = tokens['refreshToken'];
      await tokensChanged?.call();
      return true;
    } catch (_) {
      if (epoch == generation) {
        replace(null, null);
        lost?.call();
        await tokensChanged?.call();
      }
      return false;
    } finally {
      if (epoch == generation) _refreshing = null;
    }
  }

  static dynamic unpack(Response r) {
    if (r.statusCode == 204) return null;
    final env = r.data;
    if (env is! Map) throw ApiError(r.statusCode ?? 0, '响应解析失败');
    if (env['success'] != true) {
      throw ApiError(
        r.statusCode ?? 0,
        env['message'] ?? '请求失败',
        env['details'] is List ? env['details'] : [],
      );
    }
    return env['data'];
  }

  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Object? body,
    Json? query,
    bool auth = true,
  }) async {
    try {
      return unpack(
        await http.request(
          path,
          data: body,
          queryParameters: query,
          options: Options(method: method, extra: {'auth': auth}),
        ),
      );
    } on DioException catch (e) {
      final env = e.response?.data;
      throw ApiError(
        e.response?.statusCode ?? 0,
        env is Map ? env['message'] ?? '请求失败' : '无法连接后端，请稍后重试',
        env is Map && env['details'] is List ? env['details'] : [],
      );
    }
  }

  Future<Capsule> detail(String code) async =>
      Capsule(await call('/capsules/$code'));
  Future<Json> suggest(String title) async => await call(
    '/capsule-suggestion',
    method: 'POST',
    auth: false,
    body: {if (title.trim().isNotEmpty) 'title': title.trim()},
  );
  Future<Json> list(String path, int page, int size, {Json? filters}) async =>
      await call(path, query: {'page': page, 'pageSize': size, ...?filters});
}

class MyList {
  final Api api;
  final String path;
  final int size;
  final List<Capsule> items = [];
  int total = 0;
  bool busy = false;
  int revision = 0;
  MyList(this.api, this.path, {this.size = 20});
  Future<void> more() async {
    if (busy) return;
    busy = true;
    final epoch = revision;
    try {
      var page = items.length ~/ size + 1;
      final ids = items.map((c) => c.id).toSet();
      do {
        final result = await api.list(path, page, size);
        if (epoch != revision) return;
        total = result['pagination']['total'];
        final incoming = (result['items'] as List).cast<Json>().map(
          Capsule.new,
        );
        items.addAll(incoming.where((c) => ids.add(c.id)));
        if (items.length % size == 0 ||
            items.length >= total ||
            page >= result['pagination']['totalPages']) {
          break;
        }
        page++;
      } while (true);
    } finally {
      busy = false;
    }
  }

  Future<void> remove(Capsule c) async {
    await api.call('$path/${c.id}', method: 'DELETE');
    revision++;
    items.removeWhere((v) => v.id == c.id);
    total = (total - 1).clamp(0, 1 << 32);
  }
}

Future<Capsule?> awaitOpened(
  Api api,
  String code,
  bool Function() active, {
  Future<void> Function(Duration) wait = Future.delayed,
}) async {
  for (var i = 1; active(); i++) {
    try {
      final c = await api.detail(code);
      if (!active()) return null;
      if (c.opened) return c;
    } on ApiError catch (e) {
      if (e.status == 404) rethrow;
    }
    if (active()) await wait(Duration(seconds: i.clamp(1, 5)));
  }
  return null;
}
