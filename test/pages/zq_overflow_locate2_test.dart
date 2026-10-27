import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/pages/home/widgets/play_type_chips.dart';

void main() {
  testWidgets('定位 shuangfei_g3@1.8 溢出Flex', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PlayTypeChips(selectedPlayType: 'shuangfei_g3', onChanged: (_) {}),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    for (final e in [...find.byType(Row).evaluate(), ...find.byType(Column).evaluate(), ...find.byType(Wrap).evaluate()]) {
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
            .take(5)
            .map((t) => (t.widget as Text).data)
            .toList();
        print('横向溢出Flex: 自宽=${ro.size.width.toStringAsFixed(0)} 子右缘=${maxRight.toStringAsFixed(0)} 超=${(maxRight - ro.size.width).toStringAsFixed(0)}px 子文本=$texts');
      }
    }
  });
}
