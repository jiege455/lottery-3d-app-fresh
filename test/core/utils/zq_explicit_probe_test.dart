import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';

void main() {
  test('显式码数产出形态', () {
    for (final input in ['转圈组六三码 481', '转圈组六 481', '转圈组三2码 48', '转圈组三 48']) {
      final items = BatchParser.parse(input, defaultMultiplier: 1.0);
      print('[$input] → ${items.length}条: ${items.map((i) => "${i.number}|${i.playType}").join("  ")}');
    }
  });
}
