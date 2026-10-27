import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

void main() {
  testWidgets('纵向遍历定位溢出Row(1.8字体)', (tester) async {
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

    for (final e in [...find.byType(Row).evaluate(), ...find.byType(Column).evaluate(), ...find.byType(Wrap).evaluate()]) {
      final ro = e.renderObject;
      if (ro is! RenderFlex) continue;
      var maxBottom = 0.0;
      ro.visitChildren((child) {
        if (child is RenderBox && child.parentData is BoxParentData) {
          final pd = child.parentData as BoxParentData;
          if (pd.offset != null) {
            maxBottom = math.max(maxBottom, pd.offset!.dy + child.size.height);
          }
        }
      });
      if (maxBottom > ro.size.height + 1) {
        final texts = find
            .descendant(of: find.byElementPredicate((el) => identical(el, e)), matching: find.byType(Text))
            .evaluate()
            .take(4)
            .map((t) => (t.widget as Text).data)
            .toList();
        print('纵向溢出Flex: 自高=${ro.size.height.toStringAsFixed(0)} 子底缘=${maxBottom.toStringAsFixed(0)} 超=${(maxBottom - ro.size.height).toStringAsFixed(0)}px 子文本=$texts');
      }
    }
  });
}
