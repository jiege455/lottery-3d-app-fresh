import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/keyword_rule_scanner.dart';
import 'package:lottery_3d_app/core/utils/keyword_scan_result.dart';

void main() {
  group('KeywordRuleScanner 双飞关键词识别', () {
    test('双飞完整词含对子 → shuangfei_g3', () {
      final result = KeywordRuleScanner.scan(input: '双飞112');
      expect(result.hit, true);
      expect(result.items.length, 1);
      expect(result.items[0].playType, 'shuangfei_g3');
      expect(result.items[0].multiplier, 1.0);
    });

    test('双飞完整词各不同 → shuangfei_g6', () {
      final result = KeywordRuleScanner.scan(input: '双飞258');
      expect(result.hit, true);
      expect(result.items.length, 1);
      expect(result.items[0].playType, 'shuangfei_g6');
      expect(result.items[0].multiplier, 1.0);
    });

    test('飞字简写多注 → 2条双飞结果', () {
      final result = KeywordRuleScanner.scan(input: '飞18 08');
      expect(result.hit, true);
      expect(result.items.length, 2);
      expect(result.matchedKeyword, '飞');
    });

    test('飞字+各X金额 → 每条multiplier=5.0', () {
      final result = KeywordRuleScanner.scan(input: '飞18，08各50');
      expect(result.hit, true);
      expect(result.items.length, 2);
      for (final item in result.items) {
        expect(item.multiplier, 5.0);
      }
    });

    test('飞字+共X金额 → 每条multiplier=5.0', () {
      final result = KeywordRuleScanner.scan(input: '飞18，08共100');
      expect(result.hit, true);
      expect(result.items.length, 2);
      for (final item in result.items) {
        expect(item.multiplier, 5.0);
      }
    });
  });

  group('KeywordRuleScanner 金额表达识别', () {
    test('直选+各X金额 → multiplier=3.0', () {
      final result = KeywordRuleScanner.scan(input: '358各6');
      expect(result.hit, true);
      expect(result.items.length, 1);
      expect(result.items[0].playType, 'single');
      expect(result.items[0].multiplier, 3.0);
    });

    test('金额非整除 → 保留小数', () {
      final result = KeywordRuleScanner.scan(input: '358各5');
      expect(result.hit, true);
      expect(result.items[0].multiplier, 2.5);
    });

    test('各X优先于共X', () {
      final result = KeywordRuleScanner.scan(input: '358各6共10');
      expect(result.hit, true);
      expect(result.items[0].multiplier, 3.0);
    });
  });

  group('KeywordRuleScanner 负例', () {
    test('无术语关键词 → hit=false', () {
      final result = KeywordRuleScanner.scan(input: '来个358');
      expect(result.hit, false);
    });

    test('飞字非术语上下文 → hit=false', () {
      final result = KeywordRuleScanner.scan(input: '飞机号358');
      expect(result.hit, false);
    });

    test('标准格式无术语关键词 → hit=false', () {
      final result = KeywordRuleScanner.scan(input: '358直选2倍');
      expect(result.hit, false);
    });

    test('双飞号码不完整 → hit=false', () {
      final result = KeywordRuleScanner.scan(input: '双飞');
      expect(result.hit, false);
      expect(result.missReason, '未提取到有效号码');
    });
  });

  group('KeywordRuleScanner 工具方法', () {
    test('determineShuangfeiSubPlay 3位含对子 → shuangfei_g3', () {
      expect(KeywordRuleScanner.determineShuangfeiSubPlay('112'), 'shuangfei_g3');
    });

    test('determineShuangfeiSubPlay 3位各不同 → shuangfei_g6', () {
      expect(KeywordRuleScanner.determineShuangfeiSubPlay('258'), 'shuangfei_g6');
    });

    test('determineShuangfeiSubPlay 2位 → null', () {
      expect(KeywordRuleScanner.determineShuangfeiSubPlay('18'), null);
    });

    test('convertToMultiplier baseAmount<=0 → 1.0', () {
      expect(KeywordRuleScanner.convertToMultiplier(50, 0), 1.0);
    });

    test('isFeiInTermContext 飞字后跟数字 → true', () {
      expect(KeywordRuleScanner.isFeiInTermContext('飞258'), true);
    });

    test('isFeiInTermContext 飞字后跟机 → false', () {
      expect(KeywordRuleScanner.isFeiInTermContext('飞机号358'), false);
    });
  });
}