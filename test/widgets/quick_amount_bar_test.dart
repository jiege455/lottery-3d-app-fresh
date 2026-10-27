import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/widgets/quick_amount_bar.dart';

Widget _wrap(List<String> amounts, ValueChanged<String> onSelected) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: QuickAmountBar(amounts: amounts, onSelected: onSelected),
      ),
    ),
  );
}

void main() {
  final many = ['2', '5', '10', '0.1', '0.2', '0.05', '0.5', '20'];

  testWidgets('Q1 金额≤3个：全部平铺无折叠按钮', (tester) async {
    await tester.pumpWidget(_wrap(['2', '5', '10'], (_) {}));
    await tester.pumpAndSettle();
    expect(find.text('2元'), findsOneWidget);
    expect(find.text('5元'), findsOneWidget);
    expect(find.text('10元'), findsOneWidget);
    expect(find.textContaining('更多'), findsNothing, reason: '3个不折叠');
  });

  testWidgets('Q2 默认折叠：仅前3个+更多按钮（计隐藏数）', (tester) async {
    await tester.pumpWidget(_wrap(many, (_) {}));
    await tester.pumpAndSettle();
    expect(find.text('2元'), findsOneWidget);
    expect(find.text('5元'), findsOneWidget);
    expect(find.text('10元'), findsOneWidget);
    expect(find.text('0.1元'), findsNothing, reason: '第4个起折叠');
    expect(find.text('更多5'), findsOneWidget, reason: '8-3=5个隐藏');
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
  });

  testWidgets('Q3 点更多展开：全部Chip+收起按钮', (tester) async {
    await tester.pumpWidget(_wrap(many, (_) {}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多5'));
    await tester.pumpAndSettle();
    for (final m in many) {
      expect(find.text('${m}元'), findsOneWidget, reason: '$m 展开后可见');
    }
    expect(find.text('收起'), findsOneWidget);
    expect(find.byIcon(Icons.expand_less), findsOneWidget);
  });

  testWidgets('Q4 点收起折叠：恢复前3个+更多', (tester) async {
    await tester.pumpWidget(_wrap(many, (_) {}));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收起'));
    await tester.pumpAndSettle();
    expect(find.text('0.1元'), findsNothing);
    expect(find.text('更多5'), findsOneWidget);
  });

  testWidgets('Q5 折叠态点Chip回调选中值', (tester) async {
    String? selected;
    await tester.pumpWidget(_wrap(many, (m) => selected = m));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5元'));
    expect(selected, '5');
  });

  testWidgets('Q6 展开态点第4个以后的Chip回调（0.2）', (tester) async {
    String? selected;
    await tester.pumpWidget(_wrap(many, (m) => selected = m));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0.2元'));
    expect(selected, '0.2');
  });

  testWidgets('Q7 折叠态高度=单行（360dp屏宽下无换行溢出）', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(many, (_) {}));
    await tester.pumpAndSettle();
    final bar = find.byType(QuickAmountBar);
    final height = tester.renderObject<RenderBox>(bar).size.height;
    expect(height, lessThan(50), reason: '折叠态总高应≈单行Chip高度(≈32~40)，实际=$height');
    expect(tester.takeException(), isNull);
  });
}