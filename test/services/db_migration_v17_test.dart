// 数据库 v16 → v17 真实迁移测试：
// 用 sqflite_common_ffi 手工建一个 v16 老库（export_history 无 batch_uid、无 export_batch_items），
// 再用 DatabaseHelper 以 v17 打开，验证 onUpgrade 正确补列/建表、旧数据不丢、
// 旧批次不可撤回、新批次可正常写入并撤回。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:lottery_3d_app/models/export_batch_item.dart';
import 'package:lottery_3d_app/models/export_history.dart';
import 'package:lottery_3d_app/services/db_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String dbPath;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dbPath = p.join(
      Directory.systemTemp.path,
      'lottery3d_migration_v17_${DateTime.now().microsecondsSinceEpoch}.db',
    );

    // 1) 手工创建一个 v16 老库（只建迁移相关的表）
    final oldDb = await openDatabase(
      dbPath,
      version: 16,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE bet_records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            number TEXT NOT NULL,
            play_type TEXT NOT NULL,
            play_type_name TEXT NOT NULL,
            lottery_type INTEGER DEFAULT 1,
            multiplier REAL DEFAULT 1.0,
            base_amount REAL DEFAULT 2.0,
            batch_id TEXT DEFAULT '',
            create_time TEXT NOT NULL,
            paid_status INTEGER DEFAULT 0,
            checked_issue TEXT DEFAULT '',
            exported_multiplier REAL DEFAULT 0.0
          )
        ''');
        await db.execute('''
          CREATE TABLE export_history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            number TEXT NOT NULL,
            play_type TEXT NOT NULL,
            play_type_name TEXT NOT NULL,
            lottery_type INTEGER DEFAULT 1,
            export_multiplier REAL DEFAULT 0.0,
            amount REAL DEFAULT 0.0,
            base_amount REAL DEFAULT 2.0,
            batch_id TEXT DEFAULT '',
            export_mode TEXT DEFAULT 'copy',
            create_time TEXT NOT NULL
          )
        ''');
      },
    );
    await oldDb.insert('bet_records', {
      'number': '853',
      'play_type': 'single',
      'play_type_name': '直选',
      'lottery_type': 1,
      'multiplier': 3.0,
      'base_amount': 2.0,
      'create_time': '2026-12-10T10:00:00.000',
      'exported_multiplier': 1.5,
    });
    await oldDb.insert('export_history', {
      'number': '853',
      'play_type': 'single',
      'play_type_name': '直选',
      'lottery_type': 1,
      'export_multiplier': 1.5,
      'amount': 3.0,
      'base_amount': 2.0,
      'export_mode': 'copy',
      'create_time': '2026-12-10T10:00:00.000',
    });
    await oldDb.close();

    // 2) 交给 DatabaseHelper 以 v17 打开（触发 onUpgrade v17）
    DatabaseHelper.debugDatabasePathOverride = dbPath;
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    DatabaseHelper.debugDatabasePathOverride = null;
    try {
      if (File(dbPath).existsSync()) File(dbPath).deleteSync();
    } catch (_) {}
  });

  test('v16 老库升级到 v17：补 batch_uid 列、建明细表、旧数据保留', () async {
    final db = await DatabaseHelper.instance.database;

    // 版本已升到 17
    final versionRows = await db.rawQuery('PRAGMA user_version');
    expect(versionRows.first.values.first, 17);

    // export_history 已补 batch_uid 列
    final historyCols = await db.rawQuery('PRAGMA table_info(export_history)');
    expect(historyCols.any((c) => c['name'] == 'batch_uid'), isTrue);

    // export_batch_items 表已建好
    final tableRows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='export_batch_items'",
    );
    expect(tableRows.length, 1);

    // 旧历史行保留，batch_uid 默认为空（不可撤回）
    final historyRows = await db.query('export_history');
    expect(historyRows.length, 1);
    expect(historyRows.first['number'], '853');
    expect(historyRows.first['export_multiplier'], 1.5);
    expect(historyRows.first['batch_uid'], '');

    // 旧投注记录保留
    final betRows = await db.query('bet_records');
    expect(betRows.length, 1);
    expect(betRows.first['exported_multiplier'], 1.5);

    // 旧批次没有明细：撤回空 uid 不改动数据
    final legacyUndo = await DatabaseHelper.instance.undoExportBatch('');
    expect(legacyUndo.undone, isFalse);
    expect((await db.query('export_history')).length, 1);
    expect((await db.query('bet_records')).first['exported_multiplier'], 1.5);
  });

  test('升级后的库可正常写入新批次并撤回，旧历史不受影响', () async {
    final db = await DatabaseHelper.instance.database;
    final betId = (await db.query('bet_records')).first['id'] as int;

    // 新批次：从剩余 1.5 倍中提取 1.0 倍（已提取 1.5 -> 2.5）
    await DatabaseHelper.instance.saveExportBatch(
      batchUid: 'newBatchAfterUpgrade',
      createTime: DateTime(2026, 12, 15, 12, 0, 0),
      exportMode: 'copy',
      historyRows: [
        ExportHistory(
          number: '853',
          playType: 'single',
          playTypeName: '直选',
          lotteryType: 1,
          exportMultiplier: 1.0,
          amount: 2.0,
          baseAmount: 2.0,
          exportMode: 'copy',
          batchUid: 'newBatchAfterUpgrade',
          createTime: DateTime(2026, 12, 15, 12, 0, 0),
        ),
      ],
      items: [
        ExportBatchItem(
          batchUid: 'newBatchAfterUpgrade',
          betId: betId,
          number: '853',
          playType: 'single',
          lotteryType: 1,
          exportMultiplier: 1.0,
          baseAmount: 2.0,
          createTime: DateTime(2026, 12, 15, 12, 0, 0),
        ),
      ],
      betExportedUpdates: {betId: 2.5},
    );

    expect((await db.query('bet_records')).first['exported_multiplier'], 2.5);
    expect((await db.query('export_history')).length, 2);

    // 撤回新批次：只退新批次的 1.0，回到 1.5；旧历史行仍在
    final result = await DatabaseHelper.instance.undoExportBatch('newBatchAfterUpgrade');
    expect(result.undone, isTrue);
    expect(result.restoredBets, 1);
    expect(result.restoredMultiplier, 1.0);
    expect((await db.query('bet_records')).first['exported_multiplier'], 1.5);

    final remainHistory = await db.query('export_history');
    expect(remainHistory.length, 1);
    expect(remainHistory.first['batch_uid'], '');
    expect((await db.query('export_batch_items')).length, 0);
  });
}
