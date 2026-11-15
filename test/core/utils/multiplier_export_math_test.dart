// MultiplierExportMath 单元测试（生产实现 lib/core/utils/multiplier_export_math.dart）。
// 覆盖：分整数换算、0.5 档 floor 规则、合并卡整档拆账（不超提 / 不漏导 / 预览与实际同口径）。
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/multiplier_export_math.dart';

const double _eps = 1e-9;

double _sum(Iterable<double> values) =>
    values.fold<double>(0.0, (sum, value) => sum + value);

Map<int, double> _alloc(List<double> values, {double keep = 0}) =>
    allocateMergedExport(
      remainingById: {for (var i = 0; i < values.length; i++) i + 1: values[i]},
      keep: keep,
    );

String _show(List<double> values) =>
    values.map((value) => value.toStringAsFixed(2)).join('+');

void main() {
  group('multiplierToCents', () {
    test('按分四舍五入，规避 0.45+0.45 的浮点尾巴', () {
      expect(multiplierToCents(0), 0);
      expect(multiplierToCents(0.1), 10);
      expect(multiplierToCents(0.45), 45);
      expect(multiplierToCents(1.58), 158);
      expect(multiplierToCents(0.125), 13);
      expect(multiplierToCents(0.005), 1);
    });

    test('0.45 相加在分整数下精确等于 0.9', () {
      final cents = multiplierToCents(0.45) + multiplierToCents(0.45);
      expect(cents, 90);
      expect(cents / 100.0, 0.9);
    });
  });

  group('floorToHalfStep（单条 / 卡片预览）', () {
    test('留下为 0 时按 0.5 档向下取整', () {
      final cases = <double, double>{
        0.0: 0.0,
        0.45: 0.0,
        0.48: 0.0,
        0.49: 0.0,
        0.5: 0.5,
        0.70: 0.5,
        0.85: 0.5,
        1.0: 1.0,
        1.25: 1.0,
        1.52: 1.5,
        1.58: 1.5,
        1.70: 1.5,
        2.0: 2.0,
      };
      cases.forEach((remaining, expected) {
        expect(floorToHalfStep(remaining, 0), closeTo(expected, _eps),
            reason: '剩余 $remaining 应提 $expected');
      });
    });

    test('扣掉留下额度后再取整档', () {
      expect(floorToHalfStep(1.25, 0.5), closeTo(0.5, _eps));
      expect(floorToHalfStep(1.52, 0.5), closeTo(1.0, _eps));
      expect(floorToHalfStep(2.0, 1.0), closeTo(1.0, _eps));
      expect(floorToHalfStep(1.58, 0.08), closeTo(1.5, _eps));
      expect(floorToHalfStep(1.0, 1.0), closeTo(0.0, _eps));
    });

    test('留下超过剩余时提取为 0，不出现负数', () {
      expect(floorToHalfStep(0.4, 0.5), closeTo(0.0, _eps));
      expect(floorToHalfStep(0.0, 2.0), closeTo(0.0, _eps));
    });

    test('留下为负值时按 0 处理，且提取不超过剩余', () {
      expect(floorToHalfStep(1.0, -1.0), closeTo(1.0, _eps));
      expect(floorToHalfStep(1.58, -5.0), closeTo(1.5, _eps));
    });

    test('结果始终落在剩余范围内', () {
      for (var cents = 0; cents <= 300; cents++) {
        final remaining = cents / 100.0;
        final export = floorToHalfStep(remaining, 0);
        expect(export, greaterThanOrEqualTo(0.0));
        expect(export, lessThanOrEqualTo(remaining + _eps));
        expect(remaining - export, lessThan(0.5), reason: '提后剩余必须小于 0.5 档');
      }
    });
  });

  group('allocateMergedExport（合并卡拆账）', () {
    test('空输入返回空 Map', () {
      expect(allocateMergedExport(remainingById: const {}), isEmpty);
    });

    test('合计不足 0.5 档时返回空 Map', () {
      expect(_alloc([0.48]), isEmpty);
      expect(_alloc([0.2, 0.2]), isEmpty);
      expect(_alloc([]), isEmpty);
    });

    test('单条 1.58 提取 1.5，提后剩 0.08', () {
      final result = _alloc([1.58]);
      expect(result[1], closeTo(1.5, _eps));
      expect(1.58 - result[1]!, closeTo(0.08, _eps));
    });

    test('0.48 + 0.48 合并凑满 0.5 档，且每条不超自身剩余', () {
      const values = [0.48, 0.48];
      final result = _alloc(values);
      expect(_sum(result.values), closeTo(0.5, _eps));
      expect(result[1], closeTo(0.48, _eps));
      expect(result[2], closeTo(0.02, _eps));
      for (var i = 0; i < values.length; i++) {
        expect(result[i + 1]!, lessThanOrEqualTo(values[i] + _eps));
      }
    });

    test('按剩余从大到小装满：1.0 先提满，零头再分给小额', () {
      const values = [0.29, 1.0, 0.29];
      final result = _alloc(values);
      expect(_sum(result.values), closeTo(1.5, _eps));
      expect(result[2], closeTo(1.0, _eps), reason: '最大额记录优先装满');
      expect(result[1], closeTo(0.29, _eps));
      expect(result[3], closeTo(0.21, _eps));
    });

    test('剩余为 0 的记录被跳过，不出现在结果中', () {
      final result = _alloc([0.0, 1.0, 0.0]);
      expect(result.containsKey(1), isFalse);
      expect(result.containsKey(3), isFalse);
      expect(result[2], closeTo(1.0, _eps));
    });

    test('留下额度不足 0.5 档时整卡不可提', () {
      expect(
        allocateMergedExport(remainingById: const {1: 0.6}, keep: 0.4),
        isEmpty,
      );
      expect(_alloc([0.4, 0.4, 0.45, 0.45], keep: 1.5), isEmpty);
    });

    test('留下额度部分占用时只提整档，预留不可被动用', () {
      // 合计 1.7，留 0.5 → 可提 1.2 → 整档 1.0
      final result = _alloc([0.4, 0.4, 0.45, 0.45], keep: 0.5);
      expect(_sum(result.values), closeTo(1.0, _eps));
      expect(1.7 - _sum(result.values), closeTo(0.7, _eps));
    });

    test('浮点相加不丢分：0.45 + 0.45 = 0.9 → 提 0.5', () {
      final result = _alloc([0.45, 0.45]);
      expect(_sum(result.values), closeTo(0.5, _eps));
      expect(result[1], closeTo(0.45, _eps));
      expect(result[2], closeTo(0.05, _eps));
    });

    test('合计恰好整档时全额提取，无零头', () {
      final result = _alloc([0.5, 0.5, 0.5]);
      expect(_sum(result.values), closeTo(1.5, _eps));
      expect(result.values.every((value) => (value * 100) % 1 == 0), isTrue);
    });

    test('用户案例：0.49×3+0.11 / 0.40×3+0.38 / 0.48×3+0.14 均提 1.5、卡片剩 0.08', () {
      const cases = <List<double>>[
        [0.49, 0.49, 0.49, 0.11],
        [0.40, 0.40, 0.40, 0.38],
        [0.48, 0.48, 0.48, 0.14],
      ];
      for (final values in cases) {
        final result = _alloc(values);
        final actual = _sum(result.values);
        expect(actual, closeTo(1.5, _eps), reason: '${_show(values)} 应提 1.5');
        expect(_sum(values) - actual, closeTo(0.08, _eps));
        for (var i = 0; i < values.length; i++) {
          expect(values[i] - (result[i + 1] ?? 0.0), lessThan(0.5));
        }
      }
    });

    test('不变量穷举 N=2：不漏导、不超提、预览与实际一致', () {
      const values = <double>[
        0, 0.08, 0.11, 0.29, 0.38, 0.4, 0.45, 0.48, 0.49,
        0.5, 0.58, 0.7, 0.79, 0.85, 0.88, 1.0, 1.58,
      ];
      var checked = 0;
      for (final a in values) {
        for (final b in values) {
          _expectInvariants([a, b]);
          checked++;
        }
      }
      expect(checked, 289);
    });

    test('不变量穷举 N=3：不漏导、不超提、预览与实际一致', () {
      const values = <double>[0, 0.11, 0.29, 0.4, 0.48, 0.5, 0.58, 0.79, 0.88, 1.0];
      var checked = 0;
      for (final a in values) {
        for (final b in values) {
          for (final c in values) {
            _expectInvariants([a, b, c]);
            checked++;
          }
        }
      }
      expect(checked, 1000);
    });

    test('不变量穷举 N=4：不漏导、不超提、预览与实际一致', () {
      const values = <double>[0, 0.11, 0.29, 0.4, 0.48, 0.5, 0.58, 0.79, 1.0];
      var checked = 0;
      for (final a in values) {
        for (final b in values) {
          for (final c in values) {
            for (final d in values) {
              _expectInvariants([a, b, c, d]);
              checked++;
            }
          }
        }
      }
      expect(checked, 6561);
    });
  });
}

/// 校验合并拆账的四条不变量（keep=0 场景）。
void _expectInvariants(List<double> values) {
  final result = _alloc(values);
  final total = _sum(values);
  final actual = _sum(result.values);
  final expected = floorToHalfStep(total, 0);

  expect(actual, closeTo(expected, _eps),
      reason: '${_show(values)} 实际合计应与预览同口径');
  expect(actual, lessThanOrEqualTo(total + _eps), reason: '不得超出合计剩余');

  for (var i = 0; i < values.length; i++) {
    final take = result[i + 1];
    if (take == null) continue;
    expect(take, greaterThanOrEqualTo(0.0));
    expect(take, lessThanOrEqualTo(values[i] + _eps),
        reason: '${_show(values)} 第${i + 1}条超提');
    expect(values[i] - take, lessThan(0.5),
        reason: '${_show(values)} 第${i + 1}条提后仍剩 >=0.5 档');
  }
  expect(total - actual, lessThan(0.5), reason: '${_show(values)} 卡片提后仍剩 >=0.5 档');
}