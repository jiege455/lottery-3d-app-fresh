import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';

void main() {
  test('481 转圈组六 实际展开', () {
    final items = BatchParser.parse('481 转圈组六 1倍');
    final nums = items.map((i) => i.number).toList()..sort();
    print('共${items.length}注: ${nums.join(",")}');
    print('玩法=${items.first.playTypeName} 每注base=${items.first.baseAmount}元 mult=${items.first.multiplier}');
  });
}
