import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timesand/spiral.dart';
import 'package:timesand/visual.dart';

void main() {
  testWidgets('时间螺旋提供 slider 语义、七个快捷项和键盘边界', (t) async {
    DateTime at = DateTime.now().add(const Duration(days: 1));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (c, set) =>
                  TimeSpiral(at: at, change: (v) => set(() => at = v)),
            ),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('开启时间'), findsOneWidget);
    expect(find.byType(FilterChip), findsNWidgets(7));
    await t.tap(find.text('明早 9 点'));
    await t.pump(const Duration(milliseconds: 500));
    expect(at.hour, 9);
    final gesture = await t.startGesture(
      t.getCenter(find.bySemanticsLabel('开启时间')),
    );
    await gesture.up();
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await t.pump();
    expect(at.difference(DateTime.now()).inSeconds, inInclusiveRange(59, 61));
  });
  testWidgets('减少动态时绘制静态沙漏', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(child: Hourglass()),
        ),
      ),
    );
    expect(find.byType(Hourglass), findsOneWidget);
    expect(t.takeException(), null);
  });
}
