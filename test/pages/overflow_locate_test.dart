import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

void main() {
  testWidgets('L1 定位：各筛选行Row宽度与越界Chip', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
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
    await tester.tap(find.text('福彩3D').first);
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    for (final label in ['和值:', '胆码:', '形态:']) {
      final t = find.text(label);
      if (t.evaluate().isNotEmpty) {
        final row = find.ancestor(of: t, matching: find.byType(Row)).first;
        final rect = tester.getRect(row);
        print('[$label] 所在Row: left=${rect.left.toStringAsFixed(0)} right=${rect.right.toStringAsFixed(0)} 宽=${rect.width.toStringAsFixed(0)}');
      }
    }

    var overflowCount = 0;
    for (final chip in find.byType(ActionChip).evaluate()) {
      final rect = tester.getRect(find.byWidgetPredicate((w) => identical(w, chip.widget)).first);
      if (rect.right > 360.5) {
        overflowCount++;
        if (overflowCount <= 3) {
          print('越界Chip: label=${(chip.widget as ActionChip).label is Text ? ((chip.widget as ActionChip).label as Text).data : "?"} right=${rect.right.toStringAsFixed(0)}');
        }
      }
    }
    print('越界(右缘>360)的Chip总数=$overflowCount');
  });
}
