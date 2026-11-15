// MultiplierOverviewPage 组件测试：合并卡渲染、勾选计数、提取弹窗，
// 以及本次改动的核心链路——合并卡按合计剩余整档拆账、金额按分累加、导出日志埋点。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/models/bet_record.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/services/app_log_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 只提供内存数据、跳过数据库加载的 BetProvider 替身。
class _FakeBetProvider extends BetProvider {
  _FakeBetProvider(this._data);

  final List<BetRecord> _data;

  @override
  List<BetRecord> get bets => _data;

  @override
  Future<void> loadBets({int? lotteryType}) async {}
}

BetRecord _bet({
  required int id,
  String number = '853',
  String playType = 'single',
  String playTypeName = '直选',
  int lotteryType = 1,
  double multiplier = 0.79,
  double exportedMultiplier = 0,
  double baseAmount = 2.0,
}) {
  return BetRecord(
    id: id,
    number: number,
    playType: playType,
    playTypeName: playTypeName,
    lotteryType: lotteryType,
    multiplier: multiplier,
    baseAmount: baseAmount,
    exportedMultiplier: exportedMultiplier,
  );
}

Widget _wrap(List<BetRecord> records) {
  return ChangeNotifierProvider<BetProvider>.value(
    value: _FakeBetProvider(records),
    child: const MaterialApp(home: MultiplierOverviewPage()),
  );
}

String _exportLogText() => AppLogService.instance.entries
    .where((entry) => entry.tag == '导出')
    .map((entry) => entry.toLine())
    .join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppLogService.instance.clear();
  });

  testWidgets('同号码同玩法同彩种合并为一张卡，倍数按分精确累加', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1), _bet(id: 2)]));
    await tester.pumpAndSettle();

    expect(find.text('853'), findsOneWidget);
    expect(find.text('共 1 条'), findsOneWidget);
    expect(find.text('总1.58 剩1.58'), findsOneWidget,
        reason: '0.79 + 0.79 合并后应精确显示 1.58，无浮点尾巴');
  });

  testWidgets('未勾选时提取按钮禁用', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    final button = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, '提取(0)'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('点选合并卡同时勾选底层两条记录，计数为 2', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1), _bet(id: 2)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('853'));
    await tester.pump();

    expect(find.text('提取(2)'), findsOneWidget,
        reason: '合并卡选中应展开为两条原始记录');
  });

  testWidgets('已完全导出的记录不可勾选', (tester) async {
    await tester.pumpWidget(_wrap([
      _bet(id: 1, multiplier: 1.0, exportedMultiplier: 1.0),
    ]));
    await tester.pumpAndSettle();

    expect(find.text('总1 剩0'), findsOneWidget);
    await tester.tap(find.text('853'));
    await tester.pump();

    expect(find.text('提取(0)'), findsOneWidget);
  });

  testWidgets('合并卡提取：整档拆账、金额按分累加并写入日志', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1), _bet(id: 2)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('853'));
    await tester.pump();
    await tester.tap(find.text('提取(2)'));
    await tester.pumpAndSettle();

    expect(find.text('选择提取方式'), findsOneWidget);
    expect(find.text('复制到剪贴板'), findsOneWidget);
    expect(find.text('导出 TXT 文件'), findsOneWidget);
    expect(find.text('导出 CSV 文件'), findsOneWidget);

    final logs = _exportLogText();
    expect(logs, contains('合并卡 853/直选/1 合计1.58倍'),
        reason: '合并卡按合计剩余计算');
    expect(logs, contains('实提1.5倍'), reason: '1.58 应 floor 到 1.5 档');
    expect(logs, contains('提0.79'));
    expect(logs, contains('提0.71'), reason: '零头从大到小拆账，合计恰为 1.5');
    expect(logs, contains('可导出 2 条原始记录 合计1.5倍 3.00米'),
        reason: '金额按分整数累加：1.5 × 2.00 元 = 3.00 元');
  });

  testWidgets('未勾选时不展示提取菜单（按钮禁用兜底）', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('提取(0)'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('选择提取方式'), findsNothing);
  });

  testWidgets('单条记录提取走单卡路径，不产生合并卡日志', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1, multiplier: 1.58)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('853'));
    await tester.pump();
    await tester.tap(find.text('提取(1)'));
    await tester.pumpAndSettle();

    expect(find.text('选择提取方式'), findsOneWidget);
    final logs = _exportLogText();
    expect(logs, isNot(contains('合并卡')));
    expect(logs, contains('可导出 1 条原始记录 合计1.5倍'));
  });

  testWidgets('剩余不足半档的合并卡点击提取给出提示且不弹菜单', (tester) async {
    await tester.pumpWidget(_wrap([
      _bet(id: 1, multiplier: 0.2),
      _bet(id: 2, multiplier: 0.2),
    ]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('853'));
    await tester.pump();
    await tester.tap(find.text('提取(2)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('选择提取方式'), findsNothing);
    expect(find.text('勾选的记录剩余不足，无法提取（请调小留下倍数）'), findsOneWidget);
    expect(_exportLogText(), contains('勾选记录剩余不足'));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('筛选区折叠后收起内容并显示未设置摘要', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('筛选'));
    await tester.pumpAndSettle();

    expect(find.text('· 未设置'), findsOneWidget);
    expect(find.text('搜索号码'), findsNothing);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
  });

  testWidgets('切到排列三无数据时展示生效筛选与一键清除', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('排列三'));
    await tester.pumpAndSettle();

    expect(find.text('没有符合条件的记录'), findsOneWidget);
    expect(find.text('当前生效筛选：彩种:排列三'), findsOneWidget);

    await tester.ensureVisible(find.text('一键清除筛选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('一键清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('当前生效筛选：彩种:排列三'), findsNothing);
    expect(find.text('853'), findsOneWidget);
  });

  testWidgets('胆码筛选按“含任一选中数字”过滤', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('福彩3D'));
    await tester.pumpAndSettle();
    expect(find.text('胆码:'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, '8'));
    await tester.pumpAndSettle();
    expect(find.text('853'), findsOneWidget);
    expect(find.textContaining('已选: [8]'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, '8'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '9'));
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的记录'), findsOneWidget,
        reason: '853 不含数字 9，单独选中 9 应过滤为空');
  });

  testWidgets('形态筛选区分组六与组三', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('福彩3D'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('组六'));
    await tester.pumpAndSettle();
    expect(find.text('853'), findsOneWidget, reason: '8/5/3 互不相同属于组六');

    await tester.tap(find.text('组三'));
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的记录'), findsOneWidget);
  });

  testWidgets('号码搜索与高/低倍数快捷筛选联动', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '999');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的记录'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('853'), findsOneWidget);

    await tester.tap(find.text('高倍数(>10)'));
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的记录'), findsOneWidget);

    await tester.tap(find.text('低倍数(≤5)'));
    await tester.pumpAndSettle();
    expect(find.text('853'), findsOneWidget);
  });

  testWidgets('排序按钮切换降序/升序图标', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_downward));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
  });

  testWidgets('开启条件框后按钮切换为非直选口径', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1), _bet(id: 2, number: '835')]));
    await tester.pumpAndSettle();
    expect(find.text('全选'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('全选(非直选)'), findsOneWidget);
    expect(find.text('提取(0)'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('统一设置留下倍数后按钮与卡片按留下值计算', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1, multiplier: 2.0)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置留下倍数'));
    await tester.pumpAndSettle();
    expect(find.text('统一设置留下倍数'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '0.5');
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.text('留下0.5倍'), findsOneWidget);

    await tester.tap(find.text('853'));
    await tester.pump();
    expect(find.text('提1.5倍'), findsOneWidget, reason: '2.0 - 0.5 = 1.5');
    expect(find.text('金3元'), findsOneWidget, reason: '1.5 × 2.0 元');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('全选与取消全选同步提取计数', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1), _bet(id: 2, number: '835')]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('全选'));
    await tester.pump();
    expect(find.text('提取(2)'), findsOneWidget);

    await tester.tap(find.text('取消全选'));
    await tester.pump();
    expect(find.text('提取(0)'), findsOneWidget);
  });

  testWidgets('导出 TXT：文档目录不可用时提示失败而非崩溃', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1), _bet(id: 2)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('853'));
    await tester.pump();
    await tester.tap(find.text('提取(2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出 TXT 文件'));
    await tester.pump();
    // 文档目录调用需要真实事件循环完成（FakeAsync 不推进平台异步）
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('导出失败'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('导出 CSV：文档目录不可用时提示失败而非崩溃', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1), _bet(id: 2)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('853'));
    await tester.pump();
    await tester.tap(find.text('提取(2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出 CSV 文件'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('导出失败'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('条件框名单弹窗展示空态并可关闭', (tester) async {
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('管理名单'));
    await tester.pumpAndSettle();

    expect(find.text('条件框名单（福彩3D · 0个）'), findsOneWidget);
    expect(find.text('（名单为空）'), findsOneWidget);
    expect(find.text('确认保存'), findsOneWidget);
    expect(find.text('一键清空'), findsOneWidget);
    expect(find.text('关闭'), findsOneWidget);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('条件框名单（福彩3D · 0个）'), findsNothing);
    expect(find.text('福 0 / 体 0'), findsOneWidget);
  });

  testWidgets('条件框开启且名单命中：直选自动计入并可导出', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'multiplier_condition_filter_enabled': true,
      'multiplier_condition_filter_numbers_fu': <String>['853'],
    });
    await tester.pumpWidget(_wrap([_bet(id: 1, multiplier: 1.58)]));
    await tester.pumpAndSettle();

    expect(find.text('福 1 / 体 0'), findsOneWidget);
    expect(find.text('全选(非直选)'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsWidgets,
        reason: '命中名单的直选卡显示勾选圈');

    await tester.tap(find.text('提取(1)'));
    await tester.pumpAndSettle();

    expect(find.text('选择提取方式'), findsOneWidget);
    final logs = _exportLogText();
    expect(logs, contains('可导出 1 条原始记录 合计1.5倍'));
    expect(logs, isNot(contains('无可导出记录')));
  });

  testWidgets('条件框开启但名单未命中：直选不计入提取数', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'multiplier_condition_filter_enabled': true,
      'multiplier_condition_filter_numbers_fu': <String>['999'],
    });
    await tester.pumpWidget(_wrap([_bet(id: 1)]));
    await tester.pumpAndSettle();

    expect(find.text('福 1 / 体 0'), findsOneWidget);
    expect(find.text('提取(0)'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsNothing);

    final button = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, '提取(0)'),
    );
    expect(button.onPressed, isNull, reason: '无命中直选且未勾选其他玩法时禁用');
  });
}