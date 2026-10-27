import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';

Widget _wrap() {
  return MultiProvider(
    providers: [ChangeNotifierProvider(create: (_) => BetProvider())],
    child: const MaterialApp(home: MultiplierOverviewPage()),
  );
}

void main() {
  testWidgets('C1 默认展开：筛选内容可见（彩种Chip+标题栏）', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();
    expect(find.text('筛选'), findsOneWidget, reason: '标题栏常显');
    expect(find.text('福彩3D'), findsOneWidget, reason: '默认展开彩种Chip可见');
    expect(find.text('搜索号码'), findsOneWidget, reason: '展开时搜索框可见');
  });

  testWidgets('C2 点击标题栏折叠：内容收起、摘要显示未设置', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();
    expect(find.text('福彩3D'), findsNothing, reason: '折叠后彩种Chip收起');
    expect(find.text('搜索号码'), findsNothing, reason: '折叠后搜索框收起');
    expect(find.text('· 未设置'), findsOneWidget, reason: '无筛选时摘要显示未设置');
    expect(find.byIcon(Icons.expand_more), findsOneWidget, reason: '折叠态箭头向下(可展开)');
  });

  testWidgets('C3 再点展开恢复：内容重现', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();
    expect(find.text('福彩3D'), findsOneWidget, reason: '再点展开彩种Chip恢复');
    expect(find.byIcon(Icons.expand_less), findsOneWidget, reason: '展开态箭头向上(可折叠)');
  });

  testWidgets('C4 有筛选时折叠：摘要显示生效筛选与计数徽标', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();
    // 点福彩3D设置彩种筛选
    await tester.tap(find.text('福彩3D'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();
    expect(find.text('福彩3D'), findsNothing, reason: '折叠后内容收起');
    expect(find.text('· 彩种:福彩3D'), findsOneWidget, reason: '摘要显示生效筛选');
    expect(find.text('1'), findsOneWidget, reason: '计数徽标显示1项筛选');
  });

  testWidgets('C5 条件框卡折叠时保持可用（开关与管理名单入口）', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();
    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();
    expect(find.text('条件框'), findsOneWidget, reason: '折叠时条件框卡仍显示（独立卡片保持可操作）');
    expect(find.text('管理名单'), findsOneWidget, reason: '条件框管理入口可用');
  });
}