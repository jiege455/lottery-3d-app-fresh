import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

void main() {
  testWidgets('L2 精确定位溢出widget创建链', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final captured = <FlutterErrorDetails>[];
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      captured.add(details);
    };

    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => BetProvider())],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.4)),
          child: child!,
        ),
        home: const MultiplierOverviewPage(),
      ),
    ));
    await tester.pumpAndSettle();
    captured.clear();
    await tester.tap(find.text('福彩3D').first);
    await tester.pumpAndSettle();

    FlutterError.onError = original;
    print('捕获异常数=${captured.length}');
    for (final d in captured) {
      print('--- exception: ${d.exception.toString().split("\n").first}');
      final info = d.informationCollector?.call() ?? const [];
      for (final node in info.take(8)) {
        final s = node.toStringDeep().trimRight();
        print('    $s');
      }
    }
  });
}
