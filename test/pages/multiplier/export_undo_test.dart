// 提取历史「撤回批次」真实测试：
// 1) 数据库层：sqflite_common_ffi 走真实 SQLite，验证撤回精确回退已提取倍数、
//    不影响其他批次、记录删除/校验不匹配跳过、旧数据不可撤回；
// 2) 页面端到端：真实 BetProvider + 真实 SQLite，倍数总览提取 → 提取历史撤回 →
//    倍数总览恢复为提取前状态（可再次提取）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:lottery_3d_app/models/bet_record.dart';
import 'package:lottery_3d_app/models/export_batch_item.dart';
import 'package:lottery_3d_app/models/export_history.dart';
import 'package:lottery_3d_app/pages/multiplier/export_history_page.dart';
import 'package:lottery_3d_app/pages/multiplier/multiplier_overview_page.dart';
import 'package:lottery_3d_app/providers/bet_provider.dart';
import 'package:lottery_3d_app/services/app_log_service.dart';
import 'package:lottery_3d_app/services/db_service.dart';

final DatabaseHelper _db = DatabaseHelper.instance;

Future<Database> _rawDb() => _db.database;

Future<void> _cleanTables() async {
  final db = await _rawDb();
  await db.delete('bet_records');
  await db.delete('export_history');
  await db.delete('export_batch_items');
}

Future<int> _seedBet(
  String number,
  double multiplier, {
  String playType = 'single',
  String playTypeName = '直选',
  int lotteryType = 1,
  double baseAmount = 2.0,
  double exported = 0.0,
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

Future<int> _count(String table, {String? where, List<Object?>? whereArgs}) async {
  final db = await _rawDb();
  final rows = await db.query(table, where: where, whereArgs: whereArgs);
  return rows.length;
}

/// 模拟一次提取落库（与倍数总览 _applyExportAndPersist 相同的写入结构）
Future<void> _extractBatch({
  required String batchUid,
  required DateTime time,
  required List<({int betId, String number, String playType, int lotteryType, double mult, double baseAmount, double newExported})> rows,
  String mode = 'copy',
  List<ExportHistory>? mergedHistory,
}) async {
  final items = <ExportBatchItem>[];
  final updates = <int, double>{};
  for (final r in rows) {
    updates[r.betId] = r.newExported;
    items.add(ExportBatchItem(
      batchUid: batchUid,
      betId: r.betId,
      number: r.number,
      playType: r.playType,
      lotteryType: r.lotteryType,
      exportMultiplier: r.mult,
      baseAmount: r.baseAmount,
      createTime: time,
    ));
  }
  final historyRows = mergedHistory ??
      rows
          .map((r) => ExportHistory(
                number: r.number,
                playType: r.playType,
                playTypeName: '直选',
                lotteryType: r.lotteryType,
                exportMultiplier: r.mult,
                amount: r.mult * r.baseAmount,
                baseAmount: r.baseAmount,
                exportMode: mode,
                batchUid: batchUid,
                createTime: time,
              ))
          .toList();
  await _db.saveExportBatch(
    batchUid: batchUid,
    createTime: time,
    exportMode: mode,
    historyRows: historyRows,
    items: items,
    betExportedUpdates: updates,
  );
}

Future<void> _waitUntil(WidgetTester tester, Future<bool> Function() check) async {
  for (var i = 0; i < 60; i++) {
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
      'lottery3d_undo_test_${DateTime.now().microsecondsSinceEpoch}.db',
    );
    DatabaseHelper.debugDatabasePathOverride = dbPath;
    await _db.database; // 触发建表/升级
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
    await _cleanTables();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  });

  group('数据库撤回（真实 SQLite）', () {
    test('撤回批次精确回退已提取倍数，不影响其他批次', () async {
      // 两条同号码同玩法记录（会被历史合并成一行）+ 一条其他号码
      final b1 = await _seedBet('853', 3.0);
      final b2 = await _seedBet('853', 2.0);
      final b3 = await _seedBet('246', 2.0, playType: 'group6', playTypeName: '组六', baseAmount: 10.0);

      // 批次 A：853 合并提取 2.5 倍（b1 提 1.5 / b2 提 1.0），246 提 0.5 倍
      await _extractBatch(
        batchUid: 'batchA',
        time: DateTime(2026, 12, 15, 10, 0, 0),
        rows: [
          (betId: b1, number: '853', playType: 'single', lotteryType: 1, mult: 1.5, baseAmount: 2.0, newExported: 1.5),
          (betId: b2, number: '853', playType: 'single', lotteryType: 1, mult: 1.0, baseAmount: 2.0, newExported: 1.0),
          (betId: b3, number: '246', playType: 'group6', lotteryType: 1, mult: 0.5, baseAmount: 10.0, newExported: 0.5),
        ],
        mergedHistory: [
          ExportHistory(
            number: '853', playType: 'single', playTypeName: '直选', lotteryType: 1,
            exportMultiplier: 2.5, amount: 5.0, baseAmount: 2.0,
            exportMode: 'copy', batchUid: 'batchA', createTime: DateTime(2026, 12, 15, 10, 0, 0),
          ),
          ExportHistory(
            number: '246', playType: 'group6', playTypeName: '组六', lotteryType: 1,
            exportMultiplier: 0.5, amount: 5.0, baseAmount: 10.0,
            exportMode: 'copy', batchUid: 'batchA', createTime: DateTime(2026, 12, 15, 10, 0, 0),
          ),
        ],
      );
      // 批次 B：b1 再提取 0.5 倍（已提取 1.5 -> 2.0）
      await _extractBatch(
        batchUid: 'batchB',
        time: DateTime(2026, 12, 15, 11, 0, 0),
        rows: [
          (betId: b1, number: '853', playType: 'single', lotteryType: 1, mult: 0.5, baseAmount: 2.0, newExported: 2.0),
        ],
      );

      expect(await _exportedOf(b1), 2.0);
      expect(await _exportedOf(b2), 1.0);
      expect(await _exportedOf(b3), 0.5);
      expect(await _count('export_history'), 3);
      expect(await _count('export_batch_items'), 4);

      // 撤回批次 A
      final result = await _db.undoExportBatch('batchA');
      expect(result.undone, isTrue);
      expect(result.restoredBets, 3);
      expect(result.skippedBets, 0);
      expect(result.removedHistoryRows, 2);
      expect(result.restoredMultiplier, 3.0);

      // 关键：b1 只退掉 A 的 1.5，B 的 0.5 仍保留；b2、b3 完全回到 0
      expect(await _exportedOf(b1), 0.5);
      expect(await _exportedOf(b2), 0.0);
      expect(await _exportedOf(b3), 0.0);
      // 批次 B 的历史与明细原封不动
      expect(await _count('export_history'), 1);
      expect(await _count('export_history', where: 'batch_uid = ?', whereArgs: ['batchB']), 1);
      expect(await _count('export_batch_items', where: 'batch_uid = ?', whereArgs: ['batchB']), 1);
      expect(await _count('export_batch_items', where: 'batch_uid = ?', whereArgs: ['batchA']), 0);

      // 重复撤回同一批次：无副作用
      final again = await _db.undoExportBatch('batchA');
      expect(again.undone, isFalse);
      expect(await _exportedOf(b1), 0.5);

      // 再撤回批次 B：b1 完全归零
      final undoB = await _db.undoExportBatch('batchB');
      expect(undoB.undone, isTrue);
      expect(await _exportedOf(b1), 0.0);
      expect(await _count('export_history'), 0);
      expect(await _count('export_batch_items'), 0);
    });

    test('投注记录已被删除：跳过回减但照常清理历史，不报错', () async {
      final b = await _seedBet('123', 1.0);
      await _extractBatch(
        batchUid: 'batchDel',
        time: DateTime(2026, 12, 15, 10, 0, 0),
        rows: [
          (betId: b, number: '123', playType: 'single', lotteryType: 1, mult: 1.0, baseAmount: 2.0, newExported: 1.0),
        ],
      );
      final db = await _rawDb();
      await db.delete('bet_records', where: 'id = ?', whereArgs: [b]);

      final result = await _db.undoExportBatch('batchDel');
      expect(result.undone, isTrue);
      expect(result.restoredBets, 0);
      expect(result.skippedBets, 1);
      expect(result.removedHistoryRows, 1);
      expect(await _count('export_history'), 0);
      expect(await _count('export_batch_items'), 0);
    });

    test('记录 id 被重新分配且号码/玩法/彩种不一致：跳过回减，不误减其他记录', () async {
      final b = await _seedBet('853', 2.0);
      await _extractBatch(
        batchUid: 'batchShift',
        time: DateTime(2026, 12, 15, 10, 0, 0),
        rows: [
          (betId: b, number: '853', playType: 'single', lotteryType: 1, mult: 2.0, baseAmount: 2.0, newExported: 2.0),
        ],
      );
      // 模拟「数据恢复」：清空后重建，同一 id 现在指向另一条号码不同的记录
      final db = await _rawDb();
      await db.delete('bet_records');
      await db.insert(
        'bet_records',
        BetRecord(
          id: b,
          number: '999',
          playType: 'single',
          playTypeName: '直选',
          multiplier: 2.0,
          exportedMultiplier: 1.0,
        ).toMap(),
      );

      final result = await _db.undoExportBatch('batchShift');
      expect(result.undone, isTrue);
      expect(result.restoredBets, 0);
      expect(result.skippedBets, 1);
      // 号码不一致的记录不能被误减
      expect(await _exportedOf(b), 1.0);
      expect(await _count('export_history'), 0);
    });

    test('旧数据（无 batch_uid）不可撤回：空 uid 撤回不改动任何数据', () async {
      final db = await _rawDb();
      await db.insert(
        'export_history',
        ExportHistory(
          number: '853',
          playType: 'single',
          playTypeName: '直选',
          exportMultiplier: 1.5,
          amount: 3.0,
          exportMode: 'copy',
          createTime: DateTime(2026, 12, 10, 10, 0, 0),
        ).toMap(),
      );
      final b = await _seedBet('853', 3.0, exported: 1.5);

      final result = await _db.undoExportBatch('');
      expect(result.undone, isFalse);
      expect(await _count('export_history'), 1);
      expect(await _exportedOf(b), 1.5);
    });

    test('旧数据按秒删除：只删除该秒的旧批次行，其他秒与新批次不受影响', () async {
      final db = await _rawDb();
      Future<int> insertLegacy(String number, DateTime time) => db.insert(
            'export_history',
            ExportHistory(
              number: number,
              playType: 'single',
              playTypeName: '直选',
              exportMultiplier: 1.0,
              amount: 2.0,
              exportMode: 'copy',
              createTime: time,
            ).toMap(),
          );
      await insertLegacy('111', DateTime(2026, 12, 10, 10, 0, 0));
      await insertLegacy('222', DateTime(2026, 12, 10, 10, 0, 0, 500)); // 同一秒内
      await insertLegacy('333', DateTime(2026, 12, 10, 10, 0, 1)); // 下一秒
      final b = await _seedBet('111', 2.0, exported: 1.0);
      await _extractBatch(
        batchUid: 'batchNew',
        time: DateTime(2026, 12, 10, 10, 0, 0),
        rows: [
          (betId: b, number: '111', playType: 'single', lotteryType: 1, mult: 0.5, baseAmount: 2.0, newExported: 1.5),
        ],
      );

      final deleted = await _db.deleteLegacyExportHistoryBySecond(DateTime(2026, 12, 10, 10, 0, 0));
      expect(deleted, 2);
      final rows = await db.query('export_history');
      expect(rows.length, 2);
      expect(rows.map((r) => r['number']).toSet(), {'333', '111'});
      expect(rows.any((r) => r['batch_uid'] == 'batchNew'), isTrue);
      // 投注记录已提取倍数未被改动
      expect(await _exportedOf(b), 1.5);
    });

    test('清除全部历史时一并清空批次明细', () async {
      final b = await _seedBet('456', 1.0);
      await _extractBatch(
        batchUid: 'batchClear',
        time: DateTime(2026, 12, 15, 10, 0, 0),
        rows: [
          (betId: b, number: '456', playType: 'single', lotteryType: 1, mult: 1.0, baseAmount: 2.0, newExported: 1.0),
        ],
      );
      await _db.clearExportHistory();
      expect(await _count('export_history'), 0);
      expect(await _count('export_batch_items'), 0);
    });
  });

  group('页面端到端：倍数总览提取 → 提取历史撤回 → 倍数恢复', () {
    testWidgets('撤回后投注记录恢复为未提取前，倍数总览可再次提取', (tester) async {
      final betId = (await tester.runAsync(() => _seedBet('853', 3.0)))!;
      final provider = BetProvider();
      await tester.runAsync(() => provider.loadBets());

      Widget wrap(Widget home) => ChangeNotifierProvider<BetProvider>.value(
            value: provider,
            child: MaterialApp(home: home),
          );

      // 1) 倍数总览：初始「总3 剩3」
      await tester.pumpWidget(wrap(const MultiplierOverviewPage()));
      await _waitForText(tester, '总3 剩3');

      // 2) 勾选 853 并提取（复制到剪贴板）
      await tester.tap(find.text('853'));
      await tester.pump();
      expect(find.text('提取(1)'), findsOneWidget);
      await tester.tap(find.text('提取(1)'));
      await tester.pumpAndSettle();
      expect(find.text('选择提取方式'), findsOneWidget);
      await tester.tap(find.text('复制到剪贴板'));

      // 等待真实 DB 写入完成
      await _waitUntil(tester, () async {
        return await _count('export_history') == 1 &&
            await _count('export_batch_items') == 1 &&
            await _exportedOf(betId) == 3.0;
      });

      // 历史行与明细行共用同一批次 uid，且明细记录了原始记录 id 与实际提取倍数
      final historyRows = (await tester.runAsync(() async {
        final db = await _rawDb();
        return db.query('export_history');
      }))!;
      final itemRows = (await tester.runAsync(() async {
        final db = await _rawDb();
        return db.query('export_batch_items');
      }))!;
      expect(historyRows.length, 1);
      expect(historyRows.first['batch_uid'], isNotEmpty);
      expect(historyRows.first['export_multiplier'], 3.0);
      expect(historyRows.first['amount'], 6.0);
      expect(historyRows.first['batch_uid'], itemRows.first['batch_uid']);
      expect(itemRows.first['bet_id'], betId);
      expect(itemRows.first['export_multiplier'], 3.0);
      expect(itemRows.first['number'], '853');

      // 提取后总览变为「总3 剩0」
      await _waitForText(tester, '总3 剩0');

      // 3) 打开提取历史页：出现批次卡与「撤回」按钮
      await tester.pumpWidget(wrap(const ExportHistoryPage()));
      await _waitForText(tester, '1个号码');
      expect(find.text('撤回'), findsOneWidget);

      // 4) 点撤回 → 弹确认框 → 确认撤回
      await tester.tap(find.text('撤回'));
      await tester.pumpAndSettle();
      expect(find.text('撤回该批次'), findsOneWidget);
      await tester.tap(find.text('确认撤回'));

      // 等待撤回完成
      await _waitUntil(tester, () async {
        return await _count('export_history') == 0 &&
            await _count('export_batch_items') == 0 &&
            await _exportedOf(betId) == 0.0;
      });
      await tester.pumpAndSettle();

      // 历史页回到空状态（等待页面 _loadHistory 真实 IO 完成）
      await _waitForText(tester, '暂无提取记录');
      expect(find.text('暂无提取记录'), findsOneWidget);
      // Provider 内存同步恢复（倍数总览据此刷新）
      expect(provider.bets.first.exportedMultiplier, 0.0);
      expect(provider.bets.first.remainingMultiplier, 3.0);

      // 5) 回到倍数总览：显示恢复为「总3 剩3」，且可再次提取
      await tester.pumpWidget(wrap(const MultiplierOverviewPage()));
      await _waitForText(tester, '总3 剩3');
      await tester.tap(find.text('853'));
      await tester.pump();
      expect(find.text('提取(1)'), findsOneWidget);

      // 释放 ToastUtil 的 2 秒自动关闭定时器，避免测试结束时报 pending timer
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('确认框点取消：不撤回、数据不变', (tester) async {
      final betId = (await tester.runAsync(() => _seedBet('853', 3.0, exported: 1.5)))!;
      await tester.runAsync(() => _extractBatch(
            batchUid: 'batchCancel',
            time: DateTime(2026, 12, 15, 10, 0, 0),
            rows: [
              (betId: betId, number: '853', playType: 'single', lotteryType: 1, mult: 1.5, baseAmount: 2.0, newExported: 1.5),
            ],
          ));
      final provider = BetProvider();
      await tester.runAsync(() => provider.loadBets());

      await tester.pumpWidget(ChangeNotifierProvider<BetProvider>.value(
        value: provider,
        child: const MaterialApp(home: ExportHistoryPage()),
      ));
      await _waitForText(tester, '1个号码');

      await tester.tap(find.text('撤回'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(find.text('1个号码'), findsOneWidget);
      expect(await tester.runAsync(() => _count('export_history')), 1);
      expect(await tester.runAsync(() => _exportedOf(betId)), 1.5);
      expect(provider.bets.first.exportedMultiplier, 1.5);
    });

    testWidgets('旧数据批次卡也有撤回按钮：仅删除历史，不改动已提取倍数', (tester) async {
      final betId = (await tester.runAsync(() => _seedBet('853', 3.0, exported: 1.5)))!;
      final db = (await tester.runAsync(_rawDb))!;
      await tester.runAsync(() => db.insert(
            'export_history',
            ExportHistory(
              number: '853',
              playType: 'single',
              playTypeName: '直选',
              exportMultiplier: 1.5,
              amount: 3.0,
              exportMode: 'copy',
              createTime: DateTime(2026, 12, 10, 10, 0, 0),
            ).toMap(),
          ));
      final provider = BetProvider();
      await tester.runAsync(() => provider.loadBets());

      await tester.pumpWidget(ChangeNotifierProvider<BetProvider>.value(
        value: provider,
        child: const MaterialApp(home: ExportHistoryPage()),
      ));
      await _waitForText(tester, '1个号码');
      // 每个批次都有撤回按钮
      expect(find.text('撤回'), findsOneWidget);

      await tester.tap(find.text('撤回'));
      await tester.pumpAndSettle();
      // 旧数据弹窗明确提示无法退回倍数，按钮为「仅删除记录」
      expect(find.textContaining('旧版本数据'), findsOneWidget);
      expect(find.text('仅删除记录'), findsOneWidget);
      await tester.tap(find.text('仅删除记录'));

      await _waitUntil(tester, () async => await _count('export_history') == 0);
      await _waitForText(tester, '暂无提取记录');
      // 已提取倍数保持不变（旧数据无明细，无法回退）
      expect(await tester.runAsync(() => _exportedOf(betId)), 1.5);
      expect(provider.bets.first.exportedMultiplier, 1.5);

      // 释放 ToastUtil 的 2 秒定时器
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
