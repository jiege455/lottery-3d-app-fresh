import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';
import 'package:lottery_3d_app/core/utils/play_type_expander.dart';
import 'package:lottery_3d_app/models/bet_record.dart';
import 'package:lottery_3d_app/models/draw_record.dart';
import 'package:lottery_3d_app/services/check_service.dart';

BetRecord _toBet(ParsedItem i, int id) => BetRecord(
    id: id, number: i.number, playType: i.playType, playTypeName: i.playTypeName,
    lotteryType: 1, multiplier: i.multiplier, baseAmount: i.baseAmount);

void _probe(String input) {
  print('===== 录入「$input」 =====');
  var items = BatchParser.parse(input, defaultMultiplier: 1.0);
  // App 自动转直选开启时的入库形态
  final converted = PlayTypeExpander.convertItems(List<ParsedItem>.from(items), singleBaseAmount: 2.0);
  print('  解析${items.length}条(原始): ${items.map((i) => "${i.number}|${i.playType}").join("  ")}');
  print('  入库${converted.length}条(转直选后): ${converted.map((i) => "${i.number}|${i.playType}").join("  ")}');
  final draw = DrawRecord(
      issue: 't', numbers: '418', sumValue: 13, span: 7,
      formType: '组六', drawDate: DateTime.now(), lotteryType: 1);
  var id = 0;
  var winCount = 0;
  for (final i in converted) {
    final r = CheckService.checkSingle(_toBet(i, ++id), draw);
    if (r.isWin) { winCount++; print('  ★ 开418 → 中奖: ${i.number} (${i.playType}) ${r.winAmount}元'); }
  }
  if (winCount == 0) print('  ✗ 开418 → 无中奖');
}

void main() {
  test('用户精确输入复现：转圈组6 481（玩法名在前+数字6）', () {
    _probe('转圈组6 481');
    _probe('转圈组六 481');
    _probe('转圈组6 481 1倍');
    _probe('481 转圈组六 1倍');
  });
}
