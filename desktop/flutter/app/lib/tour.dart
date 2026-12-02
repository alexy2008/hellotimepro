part of 'main.dart';

// 仅由 Debug 启动分支调用。通过正常页面状态和 API 访问账号专属数据。
Future<void> snapshotTour(ShellState shell) async {
  final dir = Directory(env['HT_SNAPSHOT_DIR']!);
  final identity = shell.ref.read(session.notifier);
  Capsule? created;
  int status = 0;
  Future<void> pause(int ms) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  Future<void> waitFor(
    bool Function() check,
    String description, {
    int seconds = 18,
  }) async {
    final deadline = DateTime.now().add(Duration(seconds: seconds));
    while (!check()) {
      if (DateTime.now().isAfter(deadline)) throw TimeoutException(description);
      await pause(40);
    }
  }

  Future<void> shot(String name) async {
    await File(
      '${dir.path}/$name.png',
    ).writeAsBytes(await png(screenCapture, 1));
    debugPrint('巡检完成画面 $name');
  }

  Future<void> page(int p, String name) async {
    await shell.go(p);
    await pause(850);
    await shot(name);
  }

  try {
    await dir.create(recursive: true);
    final mail = env['HT_SNAPSHOT_EMAIL'],
        password = env['HT_SNAPSHOT_PASSWORD'];
    if (mail != null && password != null) {
      await identity.authenticate('login', {
        'email': mail,
        'password': password,
      });
    }
    if (mail != null && password != null) {
      final saved = await local.tokens();
      if (saved['refresh'] != api.refresh) throw StateError('巡检凭据回读失败');
      debugPrint('登录凭据读回成功：${local.label}');
    }
    await pause(650);
    await page(0, '01-home');
    await page(1, '02-plaza');
    await page(3, '03-open');
    await page(4, '04-about');
    if (shell.ref.read(session) != null) {
      await page(5, '05-created');
      await page(6, '06-favorites');
      await page(7, '07-settings');
      await page(2, '08-compose');
    }
    if (env['HT_SNAPSHOT_WRITE'] == '1') {
      if (shell.ref.read(session) == null) throw StateError('写入巡检需要演示账号环境变量');
      final compose = composeKey.currentState!;
      compose.edit(
        Draft(
          title: '寄给七十秒后的我',
          content: '等最后一粒沙落下，再来读这封信。\n\n此刻窗外的光，已经抵达未来。',
          at: DateTime.now().add(const Duration(seconds: 70)),
          public: false,
        ),
      );
      compose.sync();
      final submission = compose.submit();
      await waitFor(() => compose.sealed != null, '私密胶囊封存');
      created = compose.sealed!;
      await pause(1050);
      await shot('09-sealing');
      await waitFor(() => compose.receiptVisible, '封存回执');
      await pause(640);
      await shot('10-receipt');
      nav.currentState!.pop();
      await submission;
      shell.showDetail(created.code);
      await waitFor(() => detailKey.currentState?.cap != null, '详情');
      await pause(450);
      await waitFor(
        () => DateTime.now().isAfter(
          created!.at.subtract(const Duration(seconds: 59)),
        ),
        '最后一分钟',
      );
      await shot('11-last-minute');
      await waitFor(
        () => detailKey.currentState?.opening == true,
        '服务端确认开启',
        seconds: 75,
      );
      await pause(3290);
      await shot('12-sand-to-ink');
      await waitFor(() => detailKey.currentState?.opening == false, '展信完成');
      await pause(120);
      await shot('13-letter');
      await detailKey.currentState!.favorite();
      if (detailKey.currentState!.cap!.starred) {
        await detailKey.currentState!.favorite();
      }
      final letter = await api.detail(created.code);
      for (final f in ['md', 'json']) {
        await File(
          '${dir.path}/capsule.$f',
        ).writeAsString(exportText(letter, f, DateTime.now()));
      }
      await File(
        '${dir.path}/14-export-card.png',
      ).writeAsBytes(await png(detailCapture, 2));
      final dialog = shell.exportDialog();
      await pause(350);
      await shot('15-export-dialog');
      nav.currentState!.pop();
      await dialog;
    }
  } catch (e, st) {
    status = 1;
    debugPrint('巡检失败：$e\n$st');
  } finally {
    if (created != null) {
      try {
        await api.call('/me/capsules/${created.id}', method: 'DELETE');
        try {
          await api.detail(created.code);
          throw StateError('巡检胶囊仍存在');
        } on ApiError catch (e) {
          if (e.status != 404) rethrow;
        }
        debugPrint('巡检私密胶囊已删除并确认 404');
      } catch (e) {
        status = 1;
        debugPrint('清理巡检胶囊失败：$e');
      }
    }
    await identity.logout();
    await local.dir.delete(recursive: true);
    await tray.trayManager.destroy();
    exit(status);
  }
}
