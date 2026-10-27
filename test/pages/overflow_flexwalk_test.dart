import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

void main() {
  testWidgets('L3 渲染树遍历定位溢出Flex', (tester) async {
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
    while (tester.takeException() != null) {}

    for (final e in find.byType(Row).evaluate()) {
      final ro = e.renderObject;
      if (ro is! RenderFlex) continue;
      var maxRight = 0.0;
      ro.visitChildren((child) {
        if (child is RenderBox && child.parentData is BoxParentData) {
          final pd = child.parentData as BoxParentData;
          if (pd.offset != null) {
            maxRight = math.max(maxRight, pd.offset!.dx + child.size.width);
          }
        }
      });
      if (maxRight > ro.size.width + 1) {
        final texts = find
            .descendant(of: find.byElementPredicate((el) => identical(el, e)), matching: find.byType(Text))
            .evaluate()
            .take(4)
            .map((t) => (t.widget as Text).data)
            .toList();
        print('溢出Row: 自宽=${ro.size.width.toStringAsFixed(0)} 子内容右缘=${maxRight.toStringAsFixed(0)} 超出=${(maxRight - ro.size.width).toStringAsFixed(0)}px 子文本=$texts');
      }
    }
  });
}
