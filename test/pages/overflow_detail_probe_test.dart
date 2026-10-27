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

void main() {
  testWidgets('D1 打印完整溢出信息定位溢出的Row', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(textScale: 1.4));
    await tester.pumpAndSettle();
    await tester.tap(find.text('福彩3D').first);
    await tester.pumpAndSettle();
    dynamic ex;
    while ((ex = tester.takeException()) != null) {
      final msg = ex is FlutterError ? ex.message : ex.toString();
      print('=== 异常全文(截取) ===');
      for (final line in msg.split('\n').take(14)) {
        print('  $line');
      }
    }
  });

  testWidgets('D2 激进档位扫描：字体/屏高对空态可见性的影响', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final configs = [
      [1.4, 780], [1.6, 780], [1.8, 780], [1.6, 720], [1.8, 680],
    ];
    for (final c in configs) {
      tester.view.physicalSize = Size(720, (c[1] as int) * 2);
      await tester.pumpWidget(_wrap(textScale: c[0] as double));
      await tester.pumpAndSettle();
      await tester.tap(find.text('福彩3D').first);
      await tester.pumpAndSettle();
      var cnt = 0;
      while (tester.takeException() != null) {
        cnt++;
      }
      final empty = find.text('没有符合条件的记录');
      String pos = '未渲染';
      if (empty.evaluate().isNotEmpty) {
        final p = tester.getTopLeft(empty);
        final h = tester.renderObject<RenderBox>(empty).size.height;
        pos = 'y=${p.dy.toStringAsFixed(0)} 底=${(p.dy + h).toStringAsFixed(0)} 屏高=${c[1]}';
      }
      print('[字体${c[0]} 屏高${c[1]}] 溢出异常=$cnt 空态=$pos');
    }
  });
}
