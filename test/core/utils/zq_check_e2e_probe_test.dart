import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';
import 'package:lottery_3d_app/core/utils/play_type_expander.dart';
import 'package:lottery_3d_app/models/bet_record.dart';
import 'package:lottery_3d_app/models/draw_record.dart';
import 'package:lottery_3d_app/services/check_service.dart';

BetRecord _toBet(ParsedItem i) => BetRecord(
    id: 1, number: i.number, playType: i.playType, playTypeName: i.playTypeName,
    lotteryType: 1, multiplier: i.multiplier, baseAmount: i.baseAmount);

void _probe(String input, {bool autoConvert = true}) {
  print('=== 输入「$input」 (autoConvertToSingle=$autoConvert) ===');
  var items = BatchParser.parse(input);
  if (autoConvert) {
    items = PlayTypeExpander.convertItems(items, singleBaseAmount: 2.0);
  }
  print('  入库${items.length}条: ${items.map((i) => "${i.number}|${i.playType}|${i.multiplier}倍").join("  ")}');
  final draw = DrawRecord(
      issue: 'test', numbers: '418', sumValue: 13, span: 7,
      formType: '组六', drawDate: DateTime.now(), lotteryType: 1);
  for (final i in items) {
    final r = CheckService.checkSingle(_toBet(i), draw);
    if (r.isWin) print('  ★ 开418中奖: ${i.number} (${i.playType}) win=${r.winType} ${r.winAmount}元');
  }
}

void main() {
  test('481转圈组六 全链校验探针', () {
    _probe('481 转圈组六 1倍');
    _probe('481 转圈组六 1倍', autoConvert: false);
  });

  test('448转圈组六 全链校验探针（垃圾bug路径）', () {
    _probe('448 转圈组六 1倍');
  });

  test('输入变体探针', () {
    _probe('481转圈组六');
    _probe('转圈组六 481');
    _probe('481 转圈组六');
  });
}
