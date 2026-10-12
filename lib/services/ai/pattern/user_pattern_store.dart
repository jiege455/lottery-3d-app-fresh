import '../../db_service.dart';
import 'learned_patterns_dao.dart';
import 'user_pattern.dart';

class UserPatternStore {
  static const int maxCapacity = 1000;

  static Future<void> save({
    required String input,
    required String playTypeCode,
    required String playTypeName,
  }) async {
    try {
      final db = await DatabaseHelper.instance.database;
      await LearnedPatternsDao.insertOrUpdate(
        db: db,
        inputText: input,
        playTypeCode: playTypeCode,
        playTypeName: playTypeName,
      );
      await _evictIfNeeded();
    } catch (e) {
      print('UserPatternStore.save error: $e');
    }
  }

  static Future<UserPattern?> query(String inputText) async {
    try {
      final db = await DatabaseHelper.instance.database;
      return await LearnedPatternsDao.query(db, inputText);
    } catch (e) {
      print('UserPatternStore.query error: $e');
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      final db = await DatabaseHelper.instance.database;
      await LearnedPatternsDao.clear(db);
    } catch (e) {
      print('UserPatternStore.clear error: $e');
    }
  }

  static Future<int> count() async {
    try {
      final db = await DatabaseHelper.instance.database;
      return await LearnedPatternsDao.count(db);
    } catch (e) {
      print('UserPatternStore.count error: $e');
      return 0;
    }
  }

  static Future<void> _evictIfNeeded() async {
    try {
      final db = await DatabaseHelper.instance.database;
      final total = await LearnedPatternsDao.count(db);
      if (total > maxCapacity) {
        await LearnedPatternsDao.evictLeastRecentlyUsed(db, maxCapacity - 1);
      }
    } catch (e) {
      print('UserPatternStore._evictIfNeeded error: $e');
    }
  }
}