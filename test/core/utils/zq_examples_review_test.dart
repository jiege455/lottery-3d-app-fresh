import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/constants/play_types.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';
import 'package:lottery_3d_app/core/utils/play_type_expander.dart';

void main() {
  group('转圈直选·事例核对表', () {
    test('Z1 组六全码数矩阵：注数与config基准金额', () {
      final cases = [
        ['123', 'zq6_3', 6, 12.0],
        ['1234', 'zq6_4', 24, 48.0],
        ['12345', 'zq6_5', 60, 120.0],
        ['123456', 'zq6_6', 120, 240.0],
        ['1234567', 'zq6_7', 210, 420.0],
        ['12345678', 'zq6_8', 336, 672.0],
        ['123456789', 'zq6_9', 504, 1008.0],
      ];
      for (final c in cases) {
        final items = BatchParser.parse('${c[0]} 转圈组六 1倍');
        expect(items, isNotEmpty, reason: '${c[0]}转圈组六应解析成功');
        final cfg = PlayTypes.getByCode(c[1] as String)!;
        print('${c[1]} ${c[0]}: 展开注数=${items.length} (期望${c[2]}) | config基准=${cfg.baseAmount}元(期望${c[3]}) | 注数×2元=${items.length * 2}元');
        expect(items.length, c[2] as int, reason: '${c[1]} 注数');
        expect(cfg.baseAmount, c[3] as double, reason: '${c[1]} 基准金额');
        expect(items.first.baseAmount, 2.0, reason: '展开后每注baseAmount=2元');
        expect(items.every((i) => i.playType == c[1]), isTrue);
      }
    });

    test('Z2 组三全码数矩阵：注数与config基准金额', () {
      final cases = [
        ['12', 'zq3_2', 6, 12.0],
        ['123', 'zq3_3', 18, 36.0],
        ['1234', 'zq3_4', 36, 72.0],
        ['12345', 'zq3_5', 60, 120.0],
        ['123456', 'zq3_6', 90, 180.0],
        ['1234567', 'zq3_7', 126, 252.0],
        ['12345678', 'zq3_8', 168, 336.0],
        ['123456789', 'zq3_9', 216, 432.0],
      ];
      for (final c in cases) {
        final items = BatchParser.parse('${c[0]} 转圈组三 1倍');
        expect(items, isNotEmpty);
        final cfg = PlayTypes.getByCode(c[1] as String)!;
        print('${c[1]} ${c[0]}: 展开注数=${items.length} (期望${c[2]}) | config基准=${cfg.baseAmount}元(期望${c[3]}) | 注数×2元=${items.length * 2}元');
        expect(items.length, c[2] as int, reason: '${c[1]} 注数');
        expect(cfg.baseAmount, c[3] as double);
      }
    });

    test('Z3 组六3码展开号码明细（123→6注全排列）', () {
      final items = BatchParser.parse('123 转圈组六 1倍');
      final nums = items.map((i) => i.number).toList()..sort();
      print('123转圈组六 → $nums');
      expect(nums, ['123', '132', '213', '231', '312', '321']);
      expect(items.first.playTypeName, '转圈组六 3 码');
    });

    test('Z4 组三2码展开号码明细（12→6注）', () {
      final items = BatchParser.parse('12 转圈组三 1倍');
      final nums = items.map((i) => i.number).toList()..sort();
      print('12转圈组三 → $nums');
      expect(nums, ['112', '121', '122', '211', '212', '221']);
    });

    test('Z5 组三3码展开（123→18注=3组对子×6）', () {
      final items = BatchParser.parse('123 转圈组三 1倍');
      final nums = items.map((i) => i.number).toSet();
      print('123转圈组三 → ${nums.length}个唯一号码: ${(nums.toList()..sort()).join(",")}');
      expect(nums.length, 18);
      expect(nums.containsAll(['112', '121', '211']), isTrue, reason: '对子1单2');
      expect(nums.containsAll(['122', '212', '221']), isTrue, reason: '对子2单1');
      expect(nums.containsAll(['113', '131', '311']), isTrue, reason: '对子1单3');
    });

    test('Z6 倍数语义核对·显式倍数', () {
      final items = BatchParser.parse('123 转圈组六 5倍');
      print('123转圈组六5倍 → ${items.length}注 各${items.first.multiplier}倍 每注金额=${items.first.multiplier * 2}元 总金额=${items.length * items.first.multiplier * 2}元');
      expect(items.first.multiplier, 5.0);
      expect(items.every((i) => i.multiplier == 5.0), isTrue);
    });

    test('Z7 倍数语义核对·总金额换算（100元→8.33倍/注）', () {
      final items = BatchParser.parse('123 转圈组六 100元');
      final m = items.first.multiplier;
      print('123转圈组六100元 -> ${items.length}注 各$m倍 总金额=${items.length * m * 2}元');
      expect((items.length * m * 2 - 100).abs(), lessThan(0.01), reason: '总金额守恒=100元');
    });

    test('Z8 倍数语义核对·无后缀大数（100→按元换算8.33倍）', () {
      final items = BatchParser.parse('123 转圈组六 100');
      final m = items.first.multiplier;
      print('123转圈组六100(无后缀) -> 各$m倍 总金额=${items.length * m * 2}元');
      expect((items.length * m * 2 - 100).abs(), lessThan(0.01), reason: '≥config基准(12)的裸数字按总金额换算');
    });

    test('Z9 倍数语义核对·无后缀小数（5<12→直接当倍数）', () {
      final items = BatchParser.parse('123 转圈组六 5');
      print('123转圈组六5(无后缀,5<12) -> 各${items.first.multiplier}倍 总金额=${items.length * items.first.multiplier * 2}元');
      expect(items.first.multiplier, 5.0, reason: '小于基准的裸数字直接当倍数');
    });

    test('Z10 重复数字组六降级（112→基础组三）', () {
      final items = BatchParser.parse('112 转圈组六 1倍');
      expect(items, hasLength(1), reason: '3位含重复数字自动降级group3单条');
      expect(items.first.playType, 'group3');
      expect(items.first.number, '112');
    });

    test('Z11 全包核对（10位数字=全包语义，两种顺序均720注）', () {
      final a = BatchParser.parse('0123456789 转圈组六 1倍');
      expect(a, hasLength(720), reason: '号码在前：10位唯一数字=C(10,3)×6全包');
      expect(a.first.playType, 'zq6_all');
      final b = BatchParser.parse('转圈组六 0123456789', defaultMultiplier: 1.0);
      expect(b, hasLength(720), reason: '玩法在前：同全包语义');
      final c = BatchParser.parse('转圈组六全包 1倍');
      expect(c, hasLength(1), reason: '全包名称输入=单条zq6_all记录（倍数已正确解析）');
      expect(c.first.playType, 'zq6_all');
      expect(c.first.multiplier, 1.0);
    });

    test('Z12 展开唯一性核对（各码数无重复号码）', () {
      for (final input in ['1234 转圈组六 1倍', '1234 转圈组三 1倍', '12345 转圈组六 1倍']) {
        final items = BatchParser.parse(input);
        final nums = items.map((i) => i.number).toSet();
        print('$input → ${items.length}注 唯一号码${nums.length}个 ${items.length == nums.length ? "（无重复✓）" : "（有重复✗）"}');
        expect(nums.length, items.length, reason: '$input 展开不应有重复号码');
      }
    });
  });
}