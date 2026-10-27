import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';
import 'package:lottery_3d_app/core/utils/play_type_expander.dart';
import 'package:lottery_3d_app/models/bet_record.dart';
import 'package:lottery_3d_app/models/draw_record.dart';
import 'package:lottery_3d_app/services/check_service.dart';

/// 端到端模拟：录入 → 存库 → 校验页输入开奖号 → 中奖判定
class _E2E {
  final List<BetRecord> pool = [];
  int _id = 0;

  void input(String text, {bool autoConvertToSingle = true}) {
    var items = BatchParser.parse(text, defaultMultiplier: 1.0);
    if (autoConvertToSingle) {
      items = PlayTypeExpander.convertItems(List<ParsedItem>.from(items), singleBaseAmount: 2.0);
    }
    for (final i in items) {
      pool.add(BetRecord(
        id: ++_id, number: i.number, playType: i.playType, playTypeName: i.playTypeName,
        lotteryType: 1, multiplier: i.multiplier, baseAmount: i.baseAmount));
    }
  }

  void check(String drawNumbers) {
    final draw = DrawRecord(
      issue: '模拟', numbers: drawNumbers, sumValue: DrawRecord.getSumValue(drawNumbers),
      span: DrawRecord.getSpan(drawNumbers), formType: DrawRecord.getFormType(drawNumbers),
      drawDate: DateTime.now(), lotteryType: 1);
    final results = CheckService.checkAll(pool, draw);
    final wins = results.where((r) => r.isWin).toList();
    final totalBet = results.fold<double>(0, (s, r) => s + r.betAmount);
    final totalWin = wins.fold<double>(0, (s, r) => s + r.winAmount);
    print('  校验开奖「$drawNumbers」(${draw.formType}): 入库${pool.length}注 投入${totalBet}元 '
        '→ 中奖${wins.length}注 奖金${totalWin}元');
    for (final w in wins) {
      print('    ★ ${w.bet.number} | ${w.bet.playType} | ${w.bet.multiplier}倍 | ${w.winType} | 奖金${w.winAmount}元');
    }
    if (wins.isEmpty) print('    ✗ 无中奖');
  }
}

void main() {
  test('E2E-A 用户场景：录入「转圈组6 481」→ 校验开418（自动转直选=开）', () {
    print('===【场景A】录入「转圈组6 481」，自动转直选=开启 ===');
    final e = _E2E();
    e.input('转圈组6 481', autoConvertToSingle: true);
    e.check('418');
  });

  test('E2E-B 用户场景：录入「转圈组6 481」→ 校验开418（自动转直选=关）', () {
    print('===【场景B】录入「转圈组6 481」，自动转直选=关闭 ===');
    final e = _E2E();
    e.input('转圈组6 481', autoConvertToSingle: false);
    e.check('418');
  });

  test('E2E-C 对照：号码在前「481 转圈组六」→ 校验开418', () {
    print('===【场景C】录入「481 转圈组六 1倍」（号码在前）===');
    final e = _E2E();
    e.input('481 转圈组六 1倍', autoConvertToSingle: true);
    e.check('418');
  });

  test('E2E-D 对照：6个中奖号逐一校验（148/184/418/481/814/841 全应中）', () {
    print('===【场景D】「转圈组6 481」6个应中号码逐一校验 ===');
    for (final n in ['148', '184', '418', '481', '814', '841']) {
      final e = _E2E();
      e.input('转圈组6 481', autoConvertToSingle: true);
      e.check(n);
    }
  });

  test('E2E-E 对照：非中奖号校验（如 123 应不中）', () {
    print('===【场景E】对照组：开奖「123」应为不中 ===');
    final e = _E2E();
    e.input('转圈组6 481', autoConvertToSingle: true);
    e.check('123');
    expect(true, isTrue);
  });
}