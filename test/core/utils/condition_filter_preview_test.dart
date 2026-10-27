import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/condition_filter_store.dart';

void main() {
  group('V组 buildNumberPreview', () {
    test('V-01 B2黄金场景：四要素+总数', () {
      final r = buildNumberPreview(
        rawText: '123 456,789 12 ab 123',
        existingNumbers: {'789'},
      );
      expect(r.netNewNumbers, ['123', '456']);
      expect(r.invalidItems, hasLength(2));
      expect(r.invalidItems[0].token, '12');
      expect(r.invalidItems[0].reason, InvalidTokenReason.digitLength);
      expect(r.invalidItems[1].token, 'ab');
      expect(r.invalidItems[1].reason, InvalidTokenReason.nonDigitChars);
      expect(r.existingDuplicates, ['789']);
      expect(r.inInputDuplicates, ['123']);
      expect(r.totalCountAfterSave, 3);
    });

    test('V-02 一致性不变量（红线）：净新增∪存量重复≡validNumbers 参数化', () {
      final cases = <String, Set<String>>{
        '': {'789'},
        '12 ab 1234': {'789'},
        '789 789': {'789'},
        '123 456,789 12 ab 123': {'789'},
        '123，456、789；000': {},
        '123 123 123 456 456': {'123'},
        List<String>.generate(1000, (i) => (i % 1000).toString().padLeft(3, '0')).join(' '): {},
      };
      cases.forEach((input, existing) {
        final r = buildNumberPreview(rawText: input, existingNumbers: existing);
        final valid = parseNumberInput(input).validNumbers;
        expect(r.netNewNumbers.length + r.existingDuplicates.length, valid.length,
            reason: '输入[$input]互补划分长度破裂');
        for (final v in valid) {
          final inNetNew = r.netNewNumbers.contains(v);
          final inExisting = r.existingDuplicates.contains(v);
          expect(inNetNew ^ inExisting, isTrue,
              reason: '输入[$input]元素$v须恰属于一侧（互补无遗漏）');
        }
        for (final n in r.netNewNumbers) {
          expect(r.existingDuplicates.contains(n), isFalse,
              reason: '输入[$input]两列表相交破裂');
        }
      });
    });

    test('V-03 Q5两类无效分类', () {
      final r = buildNumberPreview(
        rawText: '12 1234 0 00 ab 12a 1a3 -12',
        existingNumbers: {},
      );
      final digitLen = r.invalidItems
          .where((i) => i.reason == InvalidTokenReason.digitLength)
          .map((i) => i.token)
          .toList();
      final nonDigit = r.invalidItems
          .where((i) => i.reason == InvalidTokenReason.nonDigitChars)
          .map((i) => i.token)
          .toList();
      expect(digitLen, containsAll(['12', '1234', '0', '00']));
      expect(nonDigit, containsAll(['ab', '12a', '1a3', '-12']));
      expect(r.netNewNumbers, isEmpty);
    });

    test('V-04 按次列出输入内重复', () {
      final r1 = buildNumberPreview(rawText: '123 123 123', existingNumbers: {});
      expect(r1.inInputDuplicates, ['123', '123']);
      expect(r1.netNewNumbers, ['123']);
      final r2 = buildNumberPreview(rawText: '123 456 123 456', existingNumbers: {});
      expect(r2.inInputDuplicates, ['123', '456']);
    });

    test('V-05 E2纯无效', () {
      final r = buildNumberPreview(rawText: '12 ab 1234', existingNumbers: {'789', '012'});
      expect(r.netNewNumbers, isEmpty);
      expect(r.invalidItems, hasLength(3));
      expect(r.existingDuplicates, isEmpty);
      expect(r.inInputDuplicates, isEmpty);
      expect(r.totalCountAfterSave, 2);
    });

    test('V-06 E3纯重复两变体', () {
      final r1 = buildNumberPreview(
        rawText: '789 789',
        existingNumbers: {'789'},
      );
      expect(r1.netNewNumbers, isEmpty);
      expect(r1.totalCountAfterSave, 1);
      final r2 = buildNumberPreview(rawText: '456 456', existingNumbers: {});
      expect(r2.netNewNumbers, ['456']);
      expect(r2.inInputDuplicates, ['456']);
      expect(r2.totalCountAfterSave, 1);
    });

    test('V-07 E1空与纯分隔符', () {
      for (final input in ['', ' , \n']) {
        final r = buildNumberPreview(rawText: input, existingNumbers: {'123'});
        expect(r.netNewNumbers, isEmpty);
        expect(r.invalidItems, isEmpty);
        expect(r.existingDuplicates, isEmpty);
        expect(r.inInputDuplicates, isEmpty);
        expect(r.totalCountAfterSave, 1);
      }
    });

    test('V-08 超长性能与正确性（1000号码）', () {
      final numbers = List<String>.generate(1000, (i) => (i % 1000).toString().padLeft(3, '0'));
      final input = numbers.join(' ');
      final sw = Stopwatch()..start();
      final r = buildNumberPreview(rawText: input, existingNumbers: {});
      sw.stop();
      expect(r.netNewNumbers, hasLength(1000));
      expect(r.totalCountAfterSave, 1000);
      expect(sw.elapsedMilliseconds, lessThan(1000), reason: '1000号解析应<1s');
    });

    test('V-09 零落盘断言（红线）：existingNumbers只读不被修改', () {
      final existing = <String>{'789', '123', '456'};
      final before = List<String>.from(existing);
      buildNumberPreview(rawText: '123 789 999 12 ab 999', existingNumbers: existing);
      expect(existing, before);
      expect(existing.length, 3);
      expect(existing.toList(), ['789', '123', '456']);
    });

    test('V-10 总数恒等式（红线）：基数+净新增', () {
      final cases = <String, Set<String>>{
        '123 456': {'789'},
        '': {'123'},
        '12 ab': {'789', '456'},
        '789 789': {'789'},
        '012 012 0': {},
      };
      cases.forEach((input, existing) {
        final r = buildNumberPreview(rawText: input, existingNumbers: existing);
        expect(r.totalCountAfterSave, existing.length + r.netNewNumbers.length,
            reason: '输入[$input]总数恒等式破裂');
      });
    });

    test('V-11 前导零语义边界', () {
      final r = buildNumberPreview(rawText: '012 012 0', existingNumbers: {});
      expect(r.netNewNumbers, ['012']);
      expect(r.inInputDuplicates, ['012']);
      expect(r.invalidItems, hasLength(1));
      expect(r.invalidItems[0].token, '0');
      expect(r.invalidItems[0].reason, InvalidTokenReason.digitLength);
      expect(r.totalCountAfterSave, 1);
    });

    test('V-12 首现一致性兜底：inInputDuplicates元素∈合法集合', () {
      final r = buildNumberPreview(
        rawText: '123 456,789 12 ab 123 456',
        existingNumbers: {'789'},
      );
      final legal = {...r.netNewNumbers, ...r.existingDuplicates};
      for (final dup in r.inInputDuplicates) {
        expect(legal.contains(dup), isTrue, reason: '重复项$dup不在合法集合');
      }
    });

    test('V-13 invalidReasonLabel 映射', () {
      expect(invalidReasonLabel(InvalidTokenReason.digitLength), '位数不符');
      expect(invalidReasonLabel(InvalidTokenReason.nonDigitChars), '含非数字字符');
    });
  });
}