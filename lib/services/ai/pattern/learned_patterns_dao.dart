import 'package:sqflite/sqflite.dart';
import 'user_pattern.dart';

class LearnedPatternsDao {
  static const String _tableName = 'learned_patterns';

  static Future<void> createTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_tableName (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        input_text TEXT NOT NULL UNIQUE,
        play_type_code TEXT NOT NULL,
        play_type_name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        last_used_at TEXT NOT NULL,
        use_count INTEGER DEFAULT 0
      )
    ''');
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_learned_input ON $_tableName(input_text)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_learned_last_used ON $_tableName(last_used_at)');
  }

  static Future<void> insertOrUpdate({
    required Database db,
    required String inputText,
    required String playTypeCode,
    required String playTypeName,
  }) async {
    final existing = await query(db, inputText);
    final now = DateTime.now().toIso8601String();
    if (existing != null) {
      await db.update(
        _tableName,
        {
          'play_type_code': playTypeCode,
          'play_type_name': playTypeName,
          'last_used_at': now,
          'use_count': existing.useCount + 1,
        },
        where: 'input_text = ?',
        whereArgs: [inputText],
      );
    } else {
      await db.insert(_tableName, {
        'input_text': inputText,
        'play_type_code': playTypeCode,
        'play_type_name': playTypeName,
        'created_at': now,
        'last_used_at': now,
        'use_count': 1,
      });
    }
  }

  static Future<UserPattern?> query(Database db, String inputText) async {
    final results = await db.query(
      _tableName,
      where: 'input_text = ?',
      whereArgs: [inputText],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return UserPattern.fromMap(results.first);
  }

  static Future<int> count(Database db) async {
    final result = await db.rawQuery('SELECT COUNT(*) as cnt FROM $_tableName');
    return (result.first['cnt'] as int?) ?? 0;
  }

  static Future<void> clear(Database db) async {
    await db.delete(_tableName);
  }

  static Future<void> evictLeastRecentlyUsed(Database db, int keepCount) async {
    final total = await count(db);
    if (total <= keepCount) return;
    final toRemove = total - keepCount;
    await db.rawDelete(
      'DELETE FROM $_tableName WHERE id IN (SELECT id FROM $_tableName ORDER BY last_used_at ASC LIMIT ?)',
      [toRemove],
    );
  }
}