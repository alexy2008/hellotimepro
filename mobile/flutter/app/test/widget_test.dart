import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hellotime_flutter/api/client.dart';
import 'package:hellotime_flutter/main.dart';
import 'package:hellotime_flutter/models/models.dart';
import 'package:hellotime_flutter/stores/providers.dart';
import 'package:hellotime_flutter/stores/capsule.dart';
import 'package:hellotime_flutter/theme/tokens.dart';
import 'package:hellotime_flutter/utils/format.dart';
import 'package:hellotime_flutter/widgets/capsule_code_input.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PlazaApi extends ApiClient {
  @override
  Future<PaginatedCapsules> plaza({
    String? sort,
    String? filter,
    String? q,
    int? page,
    int? pageSize,
  }) async => const PaginatedCapsules(
    items: [],
    pagination: Pagination(page: 1, pageSize: 15, total: 0, totalPages: 0),
  );
  @override
  Future<PlazaStats> plazaStats(String q) async =>
      const PlazaStats({'all': 0, 'opened': 0, 'unopened': 0}, null, null);
}

class _AccountApi extends ApiClient {
  final rows = List.generate(
    21,
    (index) => CapsuleListItem(
      id: '$index',
      code: 'ABCD${index.toString().padLeft(4, '0')}',
      title: '测试 $index',
      creator: const UserBrief(nickname: '账户', avatarId: 'neo'),
      openAt: '2030-05-20T00:00:00Z',
      createdAt: '2026-12-03T00:00:00Z',
      inPlaza: false,
      favoriteCount: 0,
      isOpened: false,
      favoritedByMe: false,
    ),
  );
  final pages = <int>[];

  @override
  Future<PaginatedCapsules> myCapsules({
    int page = 1,
    int pageSize = 20,
  }) async {
    pages.add(page);
    return PaginatedCapsules(
      items: rows.skip((page - 1) * pageSize).take(pageSize).toList(),
      pagination: Pagination(
        page: page,
        pageSize: pageSize,
        total: rows.length,
        totalPages: (rows.length / pageSize).ceil(),
      ),
    );
  }

  @override
  Future<void> deleteMyCapsule(String id) async {
    rows.removeWhere((row) => row.id == id);
  }
}

void main() {
  test('倒计时拆分与零点', () {
    final now = DateTime.utc(2026, 12, 3, 12);
    final target = now.add(
      const Duration(days: 1, hours: 2, minutes: 3, seconds: 4),
    );
    final cd = countdownTo(target, now);
    expect((cd.days, cd.hours, cd.minutes, cd.seconds), (1, 2, 3, 4));
    expect(countdownTo(target, target).expired, isTrue);
    expect(countdownTo(now, target).totalSeconds, 0);
  });

  test('开启上下限按 UTC 十个日历年，闰日收敛到月末', () {
    final now = DateTime.utc(2028, 2, 29, 23, 7, 42, 123, 456);
    final max = DateTime.utc(2038, 2, 28, 23, 7, 42, 123, 456);
    expect(latestOpening(now), max);
    expect(validOpening(now.add(const Duration(seconds: 60)), now), isFalse);
    expect(
      validOpening(now.add(const Duration(seconds: 60, microseconds: 1)), now),
      isTrue,
    );
    expect(validOpening(max, now), isTrue);
    expect(
      validOpening(max.add(const Duration(microseconds: 1)), now),
      isFalse,
    );
  });

  test('Unicode 码点限长、昵称和密码校验', () {
    expect(limitScalars('a𠀋😀Z', 3), 'a𠀋😀');
    expect(validNickname('𠀋_甲'), isTrue);
    expect(validNickname('😀_甲'), isFalse);
    expect(validNickname('甲'), isFalse);
    expect(validNewPassword('capsule2026'), isTrue);
    expect(validNewPassword('capsuleonly'), isFalse);
  });

  test('整码粘贴会覆盖半截码，光标停在末尾', () {
    const format = CapsuleCodeFormatter();
    const old = TextEditingValue(
      text: 'AB12',
      selection: TextSelection.collapsed(offset: 4),
    );
    const paste = TextEditingValue(
      text: 'AB12zx98-yt67',
      selection: TextSelection.collapsed(offset: 13),
    );
    final result = format.formatEditUpdate(old, paste);
    expect(result.text, 'ZX98YT67');
    expect(result.selection.extentOffset, 8);
    expect(normalizeCapsuleCode('甲Ａab-12Cd34ZX'), 'AB12CD34');
  });

  test('广场空时间与六项个人统计解码', () {
    final plaza = PlazaStats.fromJson({
      'counts': {'all': 0},
      'farthestOpenAt': null,
      'nextOpenAt': null,
    });
    expect(plaza.counts['all'], 0);
    expect(plaza.nextOpenAt, isNull);
    final mine = MyStats.fromJson({
      'created': 5,
      'opened': 1,
      'unopened': 4,
      'inPlaza': 2,
      'favoritesReceived': 6,
      'favoritesGiven': 7,
    });
    expect(
      [
        mine.created,
        mine.opened,
        mine.unopened,
        mine.inPlaza,
        mine.favoritesReceived,
        mine.favoritesGiven,
      ],
      [5, 1, 4, 2, 6, 7],
    );
  });

  test('四套主题源自 2.0 色板', () {
    expect(paperLight.surface0, const Color(0xFFF3EFE5));
    expect(amberDark.surface0, const Color(0xFF080B1A));
    expect({
      paperLight.surface0,
      paperDark.surface0,
      amberLight.surface0,
      amberDark.surface0,
    }, hasLength(4));
    expect(paperLight.radiusSm, lessThan(amberLight.radiusSm));
  });

  test('加载第二页，删除后补齐前移的边界', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = _AccountApi();
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(api.close);
    final controller = container.read(capsuleProvider.notifier);
    await controller.fetchList(false);
    expect(container.read(capsuleProvider).mine.items, hasLength(20));
    await controller.fetchList(false, more: true);
    expect(api.pages, [1, 1, 2]);
    expect(
      container.read(capsuleProvider).mine.items.map((item) => item.id).toSet(),
      hasLength(21),
    );
    await controller.deleteCapsule('0');
    await Future<void>.delayed(Duration.zero);
    final result = container.read(capsuleProvider).mine;
    expect(result.total, 20);
    expect(result.items.first.id, '1');
    expect(result.items.last.id, '20');
    expect(result.items, hasLength(20));
  });

  testWidgets('换肤保留半截码，匿名创建可取消或继续登录', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final api = _PlazaApi();
    addTearDown(api.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          apiClientProvider.overrideWithValue(api),
        ],
        child: const HelloTimeApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('胶囊广场'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('code-input')), 'ab12');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('skin-option-amber')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('code-input')))
          .controller!
          .text,
      'AB12',
    );
    expect(prefs.getString('hellotime.skin'), 'amber');
    await tester.tap(find.byKey(const ValueKey('home-create')));
    await tester.pumpAndSettle();
    expect(find.text('请先登录'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('胶囊广场'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('home-create')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('去登录'));
    await tester.pumpAndSettle();
    expect(find.text('欢迎回来'), findsWidgets);
  });
}
