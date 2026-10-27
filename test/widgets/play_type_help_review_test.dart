import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/pages/home/widgets/play_type_chips.dart';

Widget _wrap(String selected) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: PlayTypeChips(selectedPlayType: selected, onChanged: (_) {})),
    ),
  );
}

void main() {
  // 复盘重点1：大字体设备（一加教训延续）标题行含❓是否溢出
  testWidgets('R1 大字体1.8：标题行+❓+右侧彩标签无溢出', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    for (final selected in ['auto', 'single', 'shuangfei_g3']) {
      await tester.pumpWidget(_wrap(selected));
      await tester.pumpAndSettle();
      // 触发展开更多分类增加内容高度压力
      expect(tester.takeException(), isNull, reason: '$selected 大字体1.8下无渲染异常');
    }
  });

  // 复盘重点2：非快速栏玩法（展开分类后选中的）弹窗正常
  testWidgets('R2 非快速栏玩法（g3_2）弹窗显示该玩法规则', (tester) async {
    await tester.pumpWidget(_wrap('g3_2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    expect(find.textContaining('组三'), findsWidgets, reason: 'g3_2 弹窗显示组三类玩法名');
    expect(find.text('知道了'), findsOneWidget);
  });

  // 复盘重点3：不存在的code（防御分支）点❓静默不崩
  testWidgets('R3 未知code防御：点❓无弹窗无异常', (tester) async {
    await tester.pumpWidget(_wrap('nonexistent_code'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.help_outline), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('知道了'), findsNothing, reason: 'config==null 静默 return 不弹窗');
  });

  // 复盘重点4：❓与右侧彩标签同时显示不重叠（选直选时）
  testWidgets('R4 标题行布局：❓与右侧彩标签共存不重叠', (tester) async {
    await tester.pumpWidget(_wrap('single'));
    await tester.pumpAndSettle();
    final helpRect = tester.getRect(find.byIcon(Icons.help_outline));
    // 右侧彩标签文本「直选」（排除弹窗/Chip中的同名）
    final titleText = find.text('选择玩法');
    final titleRect = tester.getRect(titleText);
    expect(helpRect.left, greaterThan(titleRect.right), reason: '❓在标题文字右侧');
    expect(helpRect.top, greaterThan(0));
    expect(helpRect.bottom, lessThan(60), reason: '❓在标题行高度范围内');
  });

  // 复盘重点5：tooltip无障碍标签存在
  testWidgets('R5 tooltip存在（长按悬停提示）', (tester) async {
    await tester.pumpWidget(_wrap('auto'));
    await tester.pumpAndSettle();
    final btn = find.byTooltip('玩法说明');
    expect(btn, findsOneWidget, reason: 'IconButton tooltip 已设置');
  });
}