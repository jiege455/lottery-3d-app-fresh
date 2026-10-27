import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';

void main() {
  test('修复后10码行为探针', () {
    for (final input in ['0123456789 转圈组六 1倍', '转圈组六 0123456789', '转圈组六全包 1倍']) {
      final items = BatchParser.parse(input, defaultMultiplier: 1.0);
      print('[$input] → ${items.length}条: ${items.take(3).map((i) => "${i.number}|${i.playType}").join("  ")}${items.length > 3 ? " ..." : ""}');
    }
  });
}
