import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_models.dart';
import 'package:lottery_3d_app/services/ai/pattern/user_pattern_store.dart';

void main() {
  group('UC 清除链路', () {
    test('UC-01 clear幂等语义：无DB环境连续调用不抛异常', () async {
      await UserPatternStore.clear();
      await UserPatternStore.clear();
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('UC-01b 源码级契约断言：DAO clear为全表DELETE（清除范围隔离C-04结构基础）', () {
      final source = File('lib/services/ai/pattern/learned_patterns_dao.dart').readAsStringSync();
      expect(source, contains('DELETE FROM'),
          reason: 'clear实现为全表删除，仅作用于learned_patterns单表');
      expect(source, isNot(contains('DELETE FROM bet_records')),
          reason: 'DAO不得包含投注记录表删除');
    });

    test('UC-02 枚举追加不破坏：既有两值index不变', () {
      expect(AiTriggerType.values[0], AiTriggerType.autoFallback);
      expect(AiTriggerType.values[1], AiTriggerType.manual);
      expect(AiTriggerType.values.contains(AiTriggerType.manualForce), isTrue);
    });
  });
}