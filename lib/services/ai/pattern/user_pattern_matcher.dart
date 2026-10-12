import '../../../core/constants/play_types.dart';
import 'user_pattern.dart';
import 'user_pattern_store.dart';

class UserPatternMatcher {
  static Future<PatternMatchResult> match({
    required String input,
    int lotteryType = 1,
  }) async {
    try {
      final total = await UserPatternStore.count();
      if (total == 0) {
        return PatternMatchResult.coldStart;
      }

      final pattern = await UserPatternStore.query(input);
      if (pattern == null) {
        return const PatternMatchResult(
          hit: false,
          missReason: '无匹配的学习记录',
        );
      }

      final validCodes = PlayTypes.all.map((p) => p.code).toSet();
      if (!validCodes.contains(pattern.playTypeCode)) {
        return const PatternMatchResult(
          hit: false,
          missReason: '历史映射玩法已失效',
        );
      }

      return PatternMatchResult(hit: true, pattern: pattern);
    } catch (e) {
      return PatternMatchResult(
        hit: false,
        missReason: '查询异常: $e',
      );
    }
  }
}