import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:lottery_3d_app/models/export_history.dart';
import 'package:lottery_3d_app/pages/multiplier/export_history_page.dart';
import 'package:lottery_3d_app/services/db_service.dart';

/// 提取历史页「号码搜索框」功能测试
/// 通过 sqflite_common_ffi 走真实 SQLite 路径（临时文件库），不 mock 数据层。
/// 注意：testWidgets 运行在 FakeAsync 环境，真实 db IO 必须包在 tester.runAsync
/// 内，否则 await 真实 isolate 结果会永挂（FakeAsync 时钟不随真实 IO 推进）。
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDownAll(() async {
    final db = await DatabaseHelper.instance.database;
    await db.close();
  });

  Future<void> seedData() async {
    final db = await DatabaseHelper.instance.database;
    await DatabaseHelper.instance.clearExportHistory();
    final records = <ExportHistory>[
      // 批次 A：2026-12-10 10:00:00，福彩，853 直选两条 + 246 直选一条
      ExportHistory(number: '853', playType: 'zx', playTypeName: '直选', lotteryType: 1, exportMultiplier: 1.5, amount: 3.0, exportMode: 'copy', createTime: DateTime(2026, 12, 10, 10, 0, 0)),
      ExportHistory(number: '853', playType: 'zx', playTypeName: '直选', lotteryType: 1, exportMultiplier: 0.5, amount: 1.0, exportMode: 'copy', createTime: DateTime(2026, 12, 10, 10, 0, 0)),
      ExportHistory(number: '246', playType: 'zx', playTypeName: '直选', lotteryType: 1, exportMultiplier: 1.0, amount: 2.0, exportMode: 'txt', createTime: DateTime(2026, 12, 10, 10, 0, 0)),
      // 批次 B：2026-12-10 11:00:00，排列三，246 双飞
      ExportHistory(number: '246', playType: 'sf', playTypeName: '双飞', lotteryType: 2, exportMultiplier: 2.0, amount: 20.0, exportMode: 'csv', createTime: DateTime(2026, 12, 10, 11, 0, 0)),
      // 批次 C：2026-12-09 09:00:00，福彩，853 组六
      ExportHistory(number: '853', playType: 'z6', playTypeName: '组六', lotteryType: 1, exportMultiplier: 3.0, amount: 6.0, exportMode: 'copy', createTime: DateTime(2026, 12, 9, 9, 0, 0)),
    ];
    for (final r in records) {
      await db.insert('export_history', r.toMap());
    }
  }

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: ExportHistoryPage()));
    // 轮询等待真实 db IO（页面 _loadHistory）完成后再断言
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      final loaded = find.textContaining('个号码').evaluate().isNotEmpty ||
          find.text('暂无提取记录').evaluate().isNotEmpty;
      if (loaded) break;
    }
    await tester.pump();
  }

  group('提取历史号码搜索框', () {
    testWidgets('无搜索时显示全部批次与全量统计', (tester) async {
      await tester.runAsync(seedData);
      await pumpPage(tester);

      // 3 个批次卡（按秒分组：A、B、C）
      expect(find.text('3个号码'), findsOneWidget); // 批次 A：853×2 + 246
      expect(find.text('1个号码'), findsNWidgets(2)); // 批次 B、C
      // 全量统计：总记录 5 条
      expect(find.text('5条'), findsOneWidget);
      expect(find.text('3批'), findsOneWidget);
      // 总倍数 1.5+0.5+1+2+3 = 8
      expect(find.text('8倍'), findsOneWidget);
      // 总金额 3+1+2+20+6 = 32
      expect(find.text('32元'), findsOneWidget);
    });

    testWidgets('输入 853 只显示含该号码的批次且统计联动', (tester) async {
      await tester.runAsync(seedData);
      await pumpPage(tester);

      await tester.enterText(find.byType(TextField), '853');
      await tester.pump();

      // 批次 A（853×2）与批次 C（853）显示，批次 B（246）被滤掉
      expect(find.text('2个号码'), findsOneWidget);
      expect(find.text('1个号码'), findsOneWidget);
      expect(find.text('3个号码'), findsNothing);
      // 统计联动：3 条、总倍数 1.5+0.5+3=5、总金额 3+1+6=10
      expect(find.text('3条'), findsOneWidget);
      expect(find.text('2批'), findsOneWidget);
      expect(find.text('5倍'), findsOneWidget);
      expect(find.text('10元'), findsOneWidget);
    });

    testWidgets('展开搜索结果可见号码与倍数明细', (tester) async {
      await tester.runAsync(seedData);
      await pumpPage(tester);

      await tester.enterText(find.byType(TextField), '853');
      await tester.pump();

      // 展开第一个批次卡（按时间倒序，批次 A 在最上面）
      await tester.tap(find.text('2个号码'));
      await tester.pump();

      // 明细行：号码 853 出现 3 次 = 1 个搜索框输入文本 + 2 条明细行
      expect(find.text('853'), findsNWidgets(3));
      expect(find.text('1.5倍'), findsOneWidget);
      expect(find.text('0.5倍'), findsOneWidget);
    });

    testWidgets('清空按钮一键恢复全量显示', (tester) async {
      await tester.runAsync(seedData);
      await pumpPage(tester);

      await tester.enterText(find.byType(TextField), '853');
      await tester.pump();
      expect(find.text('3条'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.cancel));
      await tester.pump();

      expect(find.text('5条'), findsOneWidget);
      expect(find.text('3批'), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('搜索与彩种筛选叠加生效', (tester) async {
      await tester.runAsync(seedData);
      await pumpPage(tester);

      await tester.enterText(find.byType(TextField), '246');
      await tester.pump();
      // 246：批次 A 里 1 条（福彩）+ 批次 B 里 1 条（排列三）
      expect(find.text('2条'), findsOneWidget);

      // 叠加彩种「排列三」→ 触发异步重新查库，需等真实 IO 完成后再断言
      await tester.tap(find.text('排列三'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pump();
      expect(find.text('1条'), findsOneWidget);
      expect(find.text('1批'), findsOneWidget);
    });

    testWidgets('搜索无结果时显示未找到提示', (tester) async {
      await tester.runAsync(seedData);
      await pumpPage(tester);

      await tester.enterText(find.byType(TextField), '999');
      await tester.pump();

      expect(find.text('未找到号码「999」'), findsOneWidget);
      expect(find.text('0批'), findsOneWidget);
      expect(find.text('0条'), findsOneWidget);
    });
  });
}