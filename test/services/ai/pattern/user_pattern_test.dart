import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/services/ai/pattern/user_pattern.dart';

void main() {
  group('UserPattern 数据模型', () {
    test('fromMap 正确解析', () {
      final map = {
        'input_text': '飞258',
        'play_type_code': 'shuangfei_g6',
        'play_type_name': '双飞组六',
        'created_at': '2026-10-12T10:00:00.000',
        'last_used_at': '2026-10-12T12:00:00.000',
        'use_count': 3,
      };
      final pattern = UserPattern.fromMap(map);
      expect(pattern.inputText, '飞258');
      expect(pattern.playTypeCode, 'shuangfei_g6');
      expect(pattern.playTypeName, '双飞组六');
      expect(pattern.useCount, 3);
    });

    test('toMap 正确序列化', () {
      final pattern = UserPattern(
        inputText: '飞112',
        playTypeCode: 'shuangfei_g3',
        playTypeName: '双飞对子',
        createdAt: DateTime(2026, 10, 12, 10),
        lastUsedAt: DateTime(2026, 10, 12, 12),
        useCount: 5,
      );
      final map = pattern.toMap();
      expect(map['input_text'], '飞112');
      expect(map['play_type_code'], 'shuangfei_g3');
      expect(map['play_type_name'], '双飞对子');
      expect(map['use_count'], 5);
    });

    test('fromMap/toMap 往返一致', () {
      final original = UserPattern(
        inputText: '来个358',
        playTypeCode: 'group6',
        playTypeName: '组六',
        createdAt: DateTime(2026, 10, 12, 10),
        lastUsedAt: DateTime(2026, 10, 12, 12),
        useCount: 2,
      );
      final roundTrip = UserPattern.fromMap(original.toMap());
      expect(roundTrip.inputText, original.inputText);
      expect(roundTrip.playTypeCode, original.playTypeCode);
      expect(roundTrip.playTypeName, original.playTypeName);
      expect(roundTrip.useCount, original.useCount);
    });

    test('fromMap 字段缺失占位补全', () {
      final pattern = UserPattern.fromMap({});
      expect(pattern.inputText, '');
      expect(pattern.playTypeCode, '');
      expect(pattern.useCount, 0);
    });
  });

  group('PatternMatchResult', () {
    test('coldStart hit=false', () {
      expect(PatternMatchResult.coldStart.hit, false);
    });

    test('coldStart missReason 含冷启动', () {
      expect(PatternMatchResult.coldStart.missReason, contains('冷启动'));
    });

    test('命中结果 hit=true', () {
      final pattern = UserPattern(
        inputText: '飞258',
        playTypeCode: 'shuangfei_g6',
        playTypeName: '双飞组六',
        createdAt: DateTime.now(),
        lastUsedAt: DateTime.now(),
      );
      final result = PatternMatchResult(hit: true, pattern: pattern);
      expect(result.hit, true);
      expect(result.pattern, isNotNull);
    });

    test('未命中结果 hit=false', () {
      const result = PatternMatchResult(hit: false, missReason: '无匹配');
      expect(result.hit, false);
      expect(result.missReason, '无匹配');
    });
  });
}