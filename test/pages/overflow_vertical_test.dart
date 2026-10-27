import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

void main() {
  testWidgets('V 纵向阈值扫描：字体2.0/2.2下列表区高度', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    for (final c in [
      [2.0, 780], [2.2, 780], [2.0, 720], [2.2, 700],
    ]) {
      tester.view.physicalSize = Size(720, (c[1] as int) * 2);
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider(create: (_) => BetProvider())],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(c[0] as double)),
            child: child!,
          ),
          home: const MultiplierOverviewPage(),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('福彩3D').first);
      await tester.pumpAndSettle();
      var cnt = 0;
      while (tester.takeException() != null) {
        cnt++;
      }
      final empty = find.text('没有符合条件的记录');
      String info = '未渲染';
      if (empty.evaluate().isNotEmpty) {
        final p = tester.getTopLeft(empty);
        final h = tester.renderObject<RenderBox>(empty).size.height;
        info = 'y=${p.dy.toStringAsFixed(0)} 底缘=${(p.dy + h).toStringAsFixed(0)} (屏高${c[1]})';
      }
      print('[字体${c[0]} 屏高${c[1]}] 异常=$cnt 空态=$info');
    }
  });
}
