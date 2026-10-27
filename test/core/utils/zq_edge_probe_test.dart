import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';

void main() {
  test('探针A：112 转圈组六 1倍（含重复数字）实际产出', () {
    final items = BatchParser.parse('112 转圈组六 1倍');
    for (final i in items) {
      print('A: number=${i.number} playType=${i.playType} name=${i.playTypeName} mult=${i.multiplier} base=${i.baseAmount}');
    }
  });

  test('探针B：0123456789 转圈组六 1倍（10码）实际产出', () {
    final items = BatchParser.parse('0123456789 转圈组六 1倍');
    for (final i in items) {
      print('B: number=${i.number} playType=${i.playType} name=${i.playTypeName} mult=${i.multiplier} base=${i.baseAmount}');
    }
  });

  test('探针C：转圈组六全包 名称输入方式', () {
    for (final input in ['转圈组六全包 1倍', '0123456789 转圈组六全包 1倍']) {
      final items = BatchParser.parse(input);
      print('C[$input] → ${items.length}注, code=${items.isEmpty ? "-" : items.first.playType}');
    }
  });

  test('探针D：口语前缀 转圈直选组六 123 342', () {
    final items = BatchParser.parse('转圈直选组六 123 342');
    print('D → ${items.length}注');
    for (final i in items.take(4)) {
      print('D: ${i.number} ${i.playType} ${i.playTypeName} mult=${i.multiplier}');
    }
  });
}
