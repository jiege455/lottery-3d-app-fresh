import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';

void main() {
  test('探针：448 转圈组六 1倍 实际产出', () {
    final items = BatchParser.parse('448 转圈组六 1倍');
    print('共${items.length}条：');
    for (final i in items) {
      print('  number=${i.number} playType=${i.playType} name=${i.playTypeName} mult=${i.multiplier} base=${i.baseAmount}');
    }
  });

  test('对照：458 转圈组六 1倍（无重复数字）', () {
    final items = BatchParser.parse('458 转圈组六 1倍');
    print('共${items.length}条，号码=${(items.map((i) => i.number).toList()..sort()).join(",")}');
  });

  test('对照：48 转圈组六 1倍（2码）', () {
    final items = BatchParser.parse('48 转圈组六 1倍');
    print('共${items.length}条');
    for (final i in items) {
      print('  number=${i.number} playType=${i.playType} name=${i.playTypeName}');
    }
  });
}
