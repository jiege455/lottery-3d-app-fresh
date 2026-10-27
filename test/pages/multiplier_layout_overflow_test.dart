import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

Widget _wrap({double textScale = 1.0}) {
  return MultiProvider(
    providers: [ChangeNotifierProvider(create: (_) => BetProvider())],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const MultiplierOverviewPage(),
    ),
  );
}

Future<void> _collect(WidgetTester tester, String tag) async {
  final exceptions = <String>[];
  dynamic ex;
  while ((ex = tester.takeException()) != null) {
    exceptions.add(ex is FlutterError ? ex.message.split('\n').first : ex.toString().split('\n').first);
  }
  print('[$tag] 溢出异常数=${exceptions.length}');
  for (final e in exceptions) {
    print('[$tag]   → $e');
  }
  final empty = find.text('没有符合条件的记录');
  if (empty.evaluate().isNotEmpty) {
    final pos = tester.getTopLeft(empty);
    final box = tester.renderObject<RenderBox>(empty).size;
    print('[$tag] 列表空态文本: topLeft=$pos size=$box (y+$box.height=${pos.dy + box.height} vs 屏高780)');
  } else {
    print('[$tag] 列表空态文本: 未渲染（列表区被挤没）');
  }
}

Future<void> _open(WidgetTester tester, {double textScale = 1.0, String tap = ''}) async {
  await tester.pumpWidget(_wrap(textScale: textScale));
  await tester.pumpAndSettle();
  if (tap.isNotEmpty) {
    await tester.tap(find.text(tap).first);
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('一加模拟360x780：字体1.4点福彩 vs 点全部', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await _open(tester, textScale: 1.4, tap: '福彩3D');
    await _collect(tester, '字体1.4+福彩3D');

    await _open(tester, textScale: 1.4, tap: '全部');
    await _collect(tester, '字体1.4+全部');

    await _open(tester, textScale: 1.0, tap: '福彩3D');
    await _collect(tester, '字体1.0+福彩3D');
  });
}