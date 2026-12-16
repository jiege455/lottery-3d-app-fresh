// 回归测试：存在「已提取倍数 > 总倍数」的异常记录时，提取不应崩溃。
//
// 背景：线上报错「导出失败: Invalid argument(s): 0.0」。
// 根因：历史浮点误差 / 旧版本累加未取整，可能让个别记录的 exported_multiplier 略大于 multiplier，
// 使 remainingMultiplier 变成负数；_applyExportAndPersist 里
// exportValue.clamp(0.0, remainingMultiplier) 在 upper < lower 时抛 ArgumentError(0.0)。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:lottery_3d_app/models/bet_record.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/services/app_log_service.dart';
import 'package:lottery_3d_app/services/db_service.dart';

final DatabaseHelper _db = DatabaseHelper.instance;

Future<Database> _rawDb() => _db.database;

Future<int> _seedBet(
  String number,
  double multiplier, {
  double exported = 0.0,
  String playType = 'single',
  String playTypeName = '直选',
  int lotteryType = 1,
  double baseAmount = 2.0,
}) async {
  final db = await _rawDb();
  return db.insert(
    'bet_records',
    BetRecord(
      number: number,
      playType: playType,
      playTypeName: playTypeName,
      lotteryType: lotteryType,
      multiplier: multiplier,
      baseAmount: baseAmount,
      exportedMultiplier: exported,
    ).toMap(),
  );
}

Future<double> _exportedOf(int id) async {
  final db = await _rawDb();
  final rows = await db.query(
    'bet_records',
    columns: ['exported_multiplier'],
    where: 'id = ?',
    whereArgs: [id],
  );
  return (rows.first['exported_multiplier'] as num).toDouble();
}

Future<int> _count(String table) async {
  final db = await _rawDb();
  return (await db.query(table)).length;
}

Future<void> _waitUntil(WidgetTester tester, Future<bool> Function() check) async {
  for (var i = 0; i < 80; i++) {
    final ok = await tester.runAsync(check) ?? false;
    if (ok) {
      await tester.pump();
      return;
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
  fail('等待条件超时');
}

Future<void> _waitForText(WidgetTester tester, String text) async {
  await _waitUntil(tester, () async => find.text(text).evaluate().isNotEmpty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String dbPath;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dbPath = p.join(
      Directory.systemTemp.path,
      'lottery3d_overexport_test_${DateTime.now().microsecondsSinceEpoch}.db',
    );
    DatabaseHelper.debugDatabasePathOverride = dbPath;
    await _db.database;
  });

  tearDownAll(() async {
    await _db.close();
    DatabaseHelper.debugDatabasePathOverride = null;
    try {
      if (File(dbPath).existsSync()) File(dbPath).deleteSync();
    } catch (_) {}
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppLogService.instance.clear();
    final db = await _rawDb();
    await db.delete('bet_records');
    await db.delete('export_history');
    await db.delete('export_batch_items');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  });

  group('倍数总览导出（真实 SQLite + 真实页面）', () {
    testWidgets('合并卡里有一条已提取超过总倍数的记录：导出成功且不崩溃', (tester) async {
      // 同号码两条记录合并成一张卡：第一条正常剩 11.26，第二条 exported > multiplier（剩负数）
      final normalId = (await tester.runAsync(() => _seedBet('178', 13.26, exported: 2.0)))!;
      final badId = (await tester.runAsync(() => _seedBet('178', 13.26, exported: 13.5)))!;
      final provider = BetProvider();
      await tester.runAsync(() => provider.loadBets());

      await tester.pumpWidget(ChangeNotifierProvider<BetProvider>.value(
        value: provider,
        child: const MaterialApp(home: MultiplierOverviewPage()),
      ));
      await _waitForText(tester, '总26.52 剩11.02');

      // 勾选合并卡并提取（复制到剪贴板）
      await tester.tap(find.text('178').first);
      await tester.pump();
      expect(find.text('提取(2)'), findsOneWidget);
      await tester.tap(find.text('提取(2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制到剪贴板'));

      // 等导出流程结束
      await _waitUntil(tester, () async {
        return AppLogService.instance.entries.any((e) =>
            e.tag == '导出' && (e.message.startsWith('复制完成') || e.message.startsWith('导出失败')));
      });
      await tester.pump(const Duration(milliseconds: 300));

      // 不应出现「导出失败」日志
      final errors = AppLogService.instance.entries
          .where((e) => e.tag == '导出' && e.message.startsWith('导出失败'))
          .toList();
      expect(errors, isEmpty, reason: '不应抛异常: ${errors.map((e) => e.detail).toList()}');

      // 正常记录被提取 11 倍（11.26 向下取 0.5 档），异常记录跳过不动
      expect(await tester.runAsync(() => _exportedOf(normalId)), 13.0);
      expect(await tester.runAsync(() => _exportedOf(badId)), 13.5);

      // 历史与明细只记录实际提取的那条
      expect(await tester.runAsync(() => _count('export_history')), 1);
      expect(await tester.runAsync(() => _count('export_batch_items')), 1);

      // 释放 Toast 定时器
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('普通记录 + 已超提记录同时存在：导出成功，正常记录倍数正确', (tester) async {
      final normalId = (await tester.runAsync(() => _seedBet('246', 3.0)))!;
      final badId = (await tester.runAsync(() => _seedBet('999', 2.0, exported: 2.5)))!;
      final provider = BetProvider();
      await tester.runAsync(() => provider.loadBets());

      await tester.pumpWidget(ChangeNotifierProvider<BetProvider>.value(
        value: provider,
        child: const MaterialApp(home: MultiplierOverviewPage()),
      ));
      await _waitForText(tester, '总3 剩3');

      // 全选：已超提记录被 _isFullyExported 过滤为不可选，只选中正常记录
      await tester.tap(find.text('全选'));
      await tester.pump();
      expect(find.text('提取(1)'), findsOneWidget);
      await tester.tap(find.text('提取(1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制到剪贴板'));

      await _waitUntil(tester, () async {
        return AppLogService.instance.entries.any((e) =>
            e.tag == '导出' && (e.message.startsWith('复制完成') || e.message.startsWith('导出失败')));
      });
      await tester.pump(const Duration(milliseconds: 300));

      final errors = AppLogService.instance.entries
          .where((e) => e.tag == '导出' && e.message.startsWith('导出失败'))
          .toList();
      expect(errors, isEmpty);
      expect(await tester.runAsync(() => _exportedOf(normalId)), 3.0);
      expect(await tester.runAsync(() => _exportedOf(badId)), 2.5);

      await tester.pump(const Duration(seconds: 3));
    });
  });
}
