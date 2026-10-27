import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/pages/home/widgets/play_type_chips.dart';

Widget _wrap(String selected) {
  return MaterialApp(
    home: Scaffold(
      body: PlayTypeChips(selectedPlayType: selected, onChanged: (_) {}),
    ),
  );
}

Future<void> _openHelp(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.help_outline));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('H1 标题栏旁显示问号图标（默认可见）', (tester) async {
    await tester.pumpWidget(_wrap('auto'));
    await tester.pumpAndSettle();
    expect(find.text('选择玩法'), findsOneWidget);
    expect(find.byIcon(Icons.help_outline), findsOneWidget, reason: '❓图标在标题旁常显');
  });

  testWidgets('H2 选自动识别时点❓：弹窗显示自动识别说明', (tester) async {
    await tester.pumpWidget(_wrap('auto'));
    await tester.pumpAndSettle();
    await _openHelp(tester);
    expect(find.text('自动识别'), findsWidgets, reason: '弹窗标题+快速栏Chip各一处');
    expect(find.text('自动识别模式：根据输入内容智能匹配玩法'), findsOneWidget);
    expect(find.textContaining('5→独胆'), findsOneWidget, reason: '示例行显示');
    expect(find.text('知道了'), findsOneWidget);
  });

  testWidgets('H3 选直选时点❓：弹窗显示直选规则', (tester) async {
    await tester.pumpWidget(_wrap('single'));
    await tester.pumpAndSettle();
    await _openHelp(tester);
    expect(find.text('直选'), findsWidgets, reason: '标题含玩法名直选');
    expect(find.text('输入 3 位数字，顺序需一致'), findsOneWidget, reason: '直选规则文案(ruleText)');
    expect(find.textContaining('示例：'), findsOneWidget);
  });

  testWidgets('H4 选组三时点❓：弹窗显示组三规则', (tester) async {
    await tester.pumpWidget(_wrap('group3'));
    await tester.pumpAndSettle();
    await _openHelp(tester);
    expect(find.textContaining('组三'), findsWidgets);
  });

  testWidgets('H5 点「知道了」关闭弹窗', (tester) async {
    await tester.pumpWidget(_wrap('auto'));
    await tester.pumpAndSettle();
    await _openHelp(tester);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('自动识别模式：根据输入内容智能匹配玩法'), findsNothing, reason: '弹窗已关闭');
  });

  testWidgets('H6 切换玩法后❓内容联动（重开弹窗显示新玩法）', (tester) async {
    await tester.pumpWidget(_wrap('single'));
    await tester.pumpAndSettle();
    await _openHelp(tester);
    expect(find.text('输入 3 位数字，顺序需一致'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(_wrap('group6'));
    await tester.pumpAndSettle();
    await _openHelp(tester);
    expect(find.textContaining('组六'), findsWidgets, reason: '切换玩法后弹窗内容联动');
  });
}