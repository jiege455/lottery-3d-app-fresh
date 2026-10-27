import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

void main() {
  testWidgets('1.8字体完整异常打印', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => BetProvider())],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.8)),
          child: child!,
        ),
        home: const MultiplierOverviewPage(),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('福彩3D').first);
    await tester.pumpAndSettle();
    dynamic ex;
    while ((ex = tester.takeException()) != null) {
      print('=== 异常完整内容 ===');
      print(ex.toString());
    }
  });
}
