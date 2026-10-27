import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';
import 'package:lottery_3d_app/core/utils/play_type_expander.dart';
import 'package:lottery_3d_app/models/bet_record.dart';
import 'package:lottery_3d_app/models/draw_record.dart';
import 'package:lottery_3d_app/services/check_service.dart';

BetRecord _toBet(ParsedItem i, int id) => BetRecord(
    id: id, number: i.number, playType: i.playType, playTypeName: i.playTypeName,
    lotteryType: 1, multiplier: i.multiplier, baseAmount: i.baseAmount);

void main() {
  test('U1 用户精确场景：转圈组6 481 → 展开6注 → 开418中奖', () {
    final items = BatchParser.parse('转圈组6 481', defaultMultiplier: 1.0);
    expect(items, hasLength(6), reason: '玩法在前自动推断zq6_3展开6注');
    final converted = PlayTypeExpander.convertItems(List<ParsedItem>.from(items), singleBaseAmount: 2.0);
    final draw = DrawRecord(issue: 't', numbers: '418', sumValue: 13, span: 7,
        formType: '组六', drawDate: DateTime.now(), lotteryType: 1);
    var win = 0;
    for (final i in converted) {
      if (CheckService.checkSingle(_toBet(i, 1), draw).isWin) win++;
    }
    expect(win, 1, reason: '开418应中1注（418|single在展开中）');
  });

  test('U2 转圈组六 481（全称无倍数）', () {
    final items = BatchParser.parse('转圈组六 481', defaultMultiplier: 1.0);
    final nums = items.map((i) => i.number).toList()..sort();
    expect(nums, ['148', '184', '418', '481', '814', '841']);
    expect(items.first.playType, 'zq6_3');
    expect(items.every((i) => i.multiplier == 1.0), isTrue);
  });

  test('U3 转圈组六 481 5倍（中文倍数尾缀）', () {
    final items = BatchParser.parse('转圈组六 481 5倍');
    expect(items, hasLength(6));
    expect(items.every((i) => i.multiplier == 5.0), isTrue);
  });

  test('U4 转圈组三 48（组三自动推断zq3_2=6注对子式）', () {
    final items = BatchParser.parse('转圈组三 48', defaultMultiplier: 1.0);
    expect(items, hasLength(6), reason: 'zq3_2=4和8各做对子各3注');
    expect(items.first.playType, 'zq3_2');
  });

  test('U5 448 转圈组六（号码在前+重复数字→基础组三）', () {
    final items = BatchParser.parse('448 转圈组六 1倍');
    expect(items, hasLength(1), reason: '降级为group3单条记录');
    expect(items.first.playType, 'group3');
    expect(items.first.number, '448');
    final converted = PlayTypeExpander.convertItems(List<ParsedItem>.from(items), singleBaseAmount: 2.0);
    final nums = converted.map((i) => i.number).toList()..sort();
    expect(nums, ['448', '484', '844'], reason: 'PlayTypeExpander展开组三3注');
  });

  test('U6 转圈组六 448（玩法在前+重复数字→同U5对齐）', () {
    final items = BatchParser.parse('转圈组六 448', defaultMultiplier: 1.0);
    expect(items, hasLength(1));
    expect(items.first.playType, 'group3');
    expect(items.first.number, '448');
  });

  test('U7 多组号码：转圈组六 481 234（两组独立推断展开）', () {
    final items = BatchParser.parse('转圈组六 481 234', defaultMultiplier: 1.0);
    expect(items, hasLength(12), reason: '两组各6注');
    expect(items.where((i) => i.number.contains('418')).length, 1);
  });

  test('U8 号码在前原格式零回归：481 转圈组六 1倍', () {
    final items = BatchParser.parse('481 转圈组六 1倍');
    final nums = items.map((i) => i.number).toList()..sort();
    expect(nums, ['148', '184', '418', '481', '814', '841']);
    expect(items.first.playType, 'zq6_3');
  });

  test('U9 显式码数格式零回归（既有行为=单条未展开记录）', () {
    final a = BatchParser.parse('转圈组六三码 481', defaultMultiplier: 1.0);
    expect(a, hasLength(1), reason: '既有行为：显式码数产出单条zq记录（展开职责在PlayTypeExpander）');
    expect(a.first.playType, 'zq6_3');
    final b = BatchParser.parse('转圈组三2码 48', defaultMultiplier: 1.0);
    expect(b, hasLength(1), reason: '既有行为基线');
    expect(b.first.playType, 'zq3_2');
  });

  test('U10 全包不变：转圈组六全包（空号码）', () {
    final items = BatchParser.parse('转圈组六全包 1倍');
    expect(items, hasLength(1));
    expect(items.first.playType, 'zq6_all');
  });

  test('U11 448全链开448中奖（用户上上轮问题闭环）', () {
    for (final input in ['448 转圈组六 1倍', '转圈组六 448']) {
      final items = BatchParser.parse(input, defaultMultiplier: 1.0);
      final converted = PlayTypeExpander.convertItems(List<ParsedItem>.from(items), singleBaseAmount: 2.0);
      final draw = DrawRecord(issue: 't', numbers: '448', sumValue: 16, span: 4,
          formType: '组三', drawDate: DateTime.now(), lotteryType: 1);
      var win = 0;
      for (final i in converted) {
        if (CheckService.checkSingle(_toBet(i, 1), draw).isWin) win++;
      }
      expect(win, 1, reason: '$input 开448应中1注');
    }
  });
}
