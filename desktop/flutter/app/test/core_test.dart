import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timesand/core/api.dart';
import 'package:timesand/core/format.dart';
import 'package:timesand/core/writer.dart';

typedef Handler = FutureOr<ResponseBody> Function(RequestOptions);

class Adapter implements HttpClientAdapter {
  final Handler handler;
  Adapter(this.handler);
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? cancel,
  ) async => await handler(o);
  @override
  void close({bool force = false}) {}
}

Api mock(Handler h) => Api(
  dio: Dio(BaseOptions(baseUrl: 'http://test.invalid/api/v1'))
    ..httpClientAdapter = Adapter(h),
);
ResponseBody reply(dynamic data, {int status = 200}) => ResponseBody.fromString(
  status == 204
      ? ''
      : jsonEncode(
          status < 300
              ? {'success': true, 'data': data}
              : {
                  'success': false,
                  'errorCode': 'UNAUTHORIZED',
                  'message': '请求失败',
                  'details': [
                    {'field': 'nickname', 'message': '昵称已存在'},
                  ],
                },
        ),
  status,
  headers: {
    'content-type': ['application/json'],
  },
);
final raw = <String, dynamic>{
  'id': '1',
  'code': 'ABCDEFG1',
  'title': '信',
  'createdAt': '2026-11-29T01:02:03Z',
  'openAt': '2026-12-01T01:02:03Z',
  'creator': {'nickname': '旅人', 'avatarId': 'neo'},
  'isOpened': false,
  'favoriteCount': 0,
  'inPlaza': false,
  'content': null,
};
void main() {
  test(
    '成功信封解包',
    () async =>
        expect(await mock((_) => reply({'x': 1})).call('/health'), {'x': 1}),
  );
  test(
    '错误保留 HTTP 状态与字段',
    () async => expect(
      mock((_) => reply(null, status: 409)).call('/me'),
      throwsA(
        isA<ApiError>()
            .having((e) => e.status, 'status', 409)
            .having((e) => e.details.first['field'], 'field', 'nickname'),
      ),
    ),
  );
  test(
    '错误信封即使 HTTP 200 也拒绝',
    () async => expect(
      mock(
        (_) => ResponseBody.fromString(
          '{"success":false}',
          200,
          headers: {
            'content-type': ['application/json'],
          },
        ),
      ).call('/me'),
      throwsA(isA<ApiError>()),
    ),
  );
  test(
    '204 无响应体',
    () async => expect(
      await mock((_) => reply(null, status: 204)).call('/me', method: 'DELETE'),
      null,
    ),
  );
  test('并发 401 单飞刷新、两次重放', () async {
    int refreshes = 0, replays = 0;
    final api = mock((o) async {
      if (o.path == '/auth/refresh') {
        refreshes++;
        return reply({'accessToken': 'new', 'refreshToken': 'next'});
      }
      if (o.headers['Authorization'] == 'Bearer new') {
        replays++;
        return reply(o.path);
      }
      return reply(null, status: 401);
    })..replace('old', 'original');
    expect(await Future.wait([api.call('/a'), api.call('/b')]), ['/a', '/b']);
    expect(refreshes, 1);
    expect(replays, 2);
    expect(api.refresh, 'next');
  });
  test('刷新失败清会话并通知一次', () async {
    int losses = 0;
    final api = mock((_) => reply(null, status: 401))
      ..replace('old', 'refresh')
      ..lost = () {
        losses++;
      };
    await expectLater(api.call('/me'), throwsA(isA<ApiError>()));
    expect(api.access, null);
    expect(api.refresh, null);
    expect(losses, 1);
  });
  test('启动仅有 refresh 时先恢复访问令牌', () async {
    final api = mock(
      (o) => o.path == '/auth/refresh'
          ? reply({'accessToken': 'a', 'refreshToken': 'r'})
          : reply(o.headers['Authorization']),
    )..replace(null, 'refresh');
    expect(await api.call('/me'), 'Bearer a');
  });
  test('退出后迟到的刷新不能恢复会话', () async {
    final start = Completer<void>(), stop = Completer<void>();
    final api = mock((o) async {
      if (o.path == '/auth/refresh') {
        start.complete();
        await stop.future;
        return reply({'accessToken': 'stale', 'refreshToken': 'stale'});
      }
      return reply(null, status: 401);
    })..replace('old', 'r');
    final future = api.call('/me');
    await start.future;
    api.replace(null, null);
    stop.complete();
    await expectLater(future, throwsA(isA<ApiError>()));
    expect(api.access, null);
  });
  for (final title in ['', '  ', ' 我的信 ']) {
    test('代笔请求标题「$title」', () async {
      final api = mock((o) {
        expect(o.data, title.trim().isEmpty ? {} : {'title': title.trim()});
        expect(o.headers.containsKey('Authorization'), false);
        return reply({});
      })..replace('a', 'r');
      await api.suggest(title);
    });
  }
  test('删除后按实际条数续页', () async {
    final ids = ['a', 'b', 'c', 'd', 'e'];
    final pages = <int>[];
    final api = mock((o) {
      if (o.method == 'DELETE') {
        ids.remove(o.path.split('/').last);
        return reply(null, status: 204);
      }
      final p = o.queryParameters['page'] as int;
      pages.add(p);
      return reply({
        'items': ids.skip((p - 1) * 2).take(2).map((id) => {'id': id}).toList(),
        'pagination': {
          'total': ids.length,
          'totalPages': (ids.length / 2).ceil(),
        },
      });
    });
    final list = MyList(api, '/me/capsules', size: 2);
    await list.more();
    await list.remove(list.items.first);
    await list.more();
    await list.more();
    expect(pages, [1, 1, 2]);
    expect(list.items.map((i) => i.id), ['b', 'c', 'd', 'e']);
  });
  test('归零按 1 到 5 秒退避，读到正文才停止', () async {
    final waits = <int>[];
    int n = 0;
    final api = mock((_) => reply({...raw, 'isOpened': ++n == 8}));
    final c = await awaitOpened(
      api,
      'ABCDEFG1',
      () => true,
      wait: (d) async => waits.add(d.inSeconds),
    );
    expect(c!.opened, true);
    expect(waits, [1, 2, 3, 4, 5, 5, 5]);
  });
  test('归零遇 404 停止', () async {
    int n = 0;
    await expectLater(
      awaitOpened(
        mock((_) {
          n++;
          return reply(null, status: 404);
        }),
        'AAAAAAAA',
        () => true,
      ),
      throwsA(isA<ApiError>()),
    );
    expect(n, 1);
  });
  test('离页取消轮询', () async {
    var active = true;
    final c = await awaitOpened(
      mock((_) => reply(raw)),
      'AAAAAAAA',
      () => active,
      wait: (_) async {
        active = false;
      },
    );
    expect(c, null);
  });
  test('修改表单取消进行中的代笔', () async {
    final gate = Completer<void>();
    final w = Writer(
      mock((_) async {
        await gate.future;
        return reply({'title': '旧', 'content': '旧', 'openAt': raw['openAt']});
      }),
    );
    final pending = w.suggest(() {}, reduced: true);
    w.edit(w.draft.withValues(content: '我自己写'));
    gate.complete();
    await pending;
    expect(w.draft.content, '我自己写');
  });
  test('提交锁和在途修改保留', () async {
    final gate = Completer<void>();
    int sent = 0;
    final w = Writer(
      mock((_) async {
        sent++;
        await gate.future;
        return reply(raw);
      }),
    )..edit(Draft(title: '提交', content: '正文'));
    final pending = w.submit();
    expect(await w.submit(), null);
    w.edit(w.draft.withValues(title: '另一份'));
    gate.complete();
    expect((await pending)!.code, 'ABCDEFG1');
    expect(sent, 1);
    expect(w.draft.title, '另一份');
  });
  test('提交成功清除同一份草稿', () async {
    final w = Writer(mock((_) => reply(raw)))
      ..edit(Draft(title: '信', content: '信'));
    await w.submit();
    expect(w.draft.title, '');
  });
  test('失败保留草稿并释放提交锁', () async {
    final w = Writer(mock((_) => reply(null, status: 500)))
      ..edit(Draft(title: '信', content: '信'));
    await expectLater(w.submit(), throwsA(isA<ApiError>()));
    expect(w.draft.content, '信');
    expect(w.submitting, false);
  });
  test('JSON 导出保序、转义和末尾换行', () {
    final s = exportText(
      Capsule({'z': '中文\u2028\n"\\', 'a': '\u0001'}),
      'json',
      DateTime.utc(2024),
    );
    expect(
      s,
      '{\n  "exportedAt": "2024-01-01T00:00:00.000Z",\n  "exportedBy": "Flutter",\n  "capsule": {\n    "z": "中文\u2028\\n\\"\\\\",\n    "a": "\\u0001"\n  }\n}\n',
    );
  });
  test('Markdown 未开启占位及字段顺序', () {
    final s = exportText(Capsule(raw), 'md', DateTime.utc(2024));
    expect(s, startsWith('# 信\n\n- 胶囊码：`ABCDEFG1`\n- 创建者：旅人\n'));
    expect(
      s,
      contains('---\n\n（未到开启时间，正文尚未解封。）\n\n> 由 HelloTime Pro · Flutter 桌面壳导出于'),
    );
    expect(s, endsWith('（2024-01-01T00:00:00.000Z）\n'));
  });
  test('码规整、剪贴板优先完整匹配', () {
    expect(normalize('  ab-c1d2e3f4'), 'ABC1D2E3');
    expect(clipboardCode(' abc12345 '), 'ABC12345');
    expect(clipboardCode('https://test/capsules/abc12345?q=1'), 'ABC12345');
    expect(clipboardCode('/capsules/abc123451'), '');
  });
  for (final entry in [
    (0, '不到 1 分钟'),
    (59, '59 分钟'),
    (61, '1 小时 1 分'),
    (420, '7 小时'),
    (2880, '2 天'),
    (144000, '3 个月'),
    (525600, '1 年'),
  ]) {
    test(
      '时长 ${entry.$1} 分钟',
      () => expect(span(Duration(minutes: entry.$1)), entry.$2),
    );
  }
  test(
    '闰日向后十个 UTC 日历年',
    () => expect(
      years(DateTime.utc(2028, 2, 29, 23, 59, 59), 10).toUtc(),
      DateTime.utc(2038, 2, 28, 23, 59, 59),
    ),
  );
  test('所有快捷项均落入校验边界', () {
    for (final n in [
      DateTime(2028, 2, 29),
      DateTime(2024, 12, 31, 23, 59),
      DateTime(2026, 1, 31),
    ]) {
      for (var i = 0; i < 7; i++) {
        expect(
          Draft(title: '信', content: '信', at: preset(i, n)).validate(n),
          null,
        );
      }
      expect(preset(0, n).difference(n).inSeconds, 125);
      expect(preset(1, n).hour, 9);
    }
  });
  test('边界外拒绝，端点允许', () {
    final n = DateTime.utc(2028, 2, 29);
    String? check(DateTime d) =>
        Draft(title: '信', content: '信', at: d).validate(n);
    expect(check(n.add(const Duration(seconds: 59))), isNotNull);
    expect(check(n.add(const Duration(seconds: 60))), null);
    expect(check(years(n, 10)), null);
    expect(check(years(n, 10).add(const Duration(seconds: 1))), isNotNull);
  });
  test('昵称按 Unicode 码点、密码与邮箱校验', () {
    expect(nickValid('时间_2'), true);
    expect(nickValid('旅'), false);
    expect(nickValid('旅!'), false);
    expect(emailValid('a@b.c'), true);
    expect(passwordValid('abcdefgh'), false);
    expect(passwordValid('abc12345'), true);
  });
}
