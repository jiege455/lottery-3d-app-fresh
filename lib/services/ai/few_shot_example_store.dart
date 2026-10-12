import '../../core/constants/play_types.dart';

class FewShotExample {
  final String input;
  final String expectedOutput;
  final String category;
  final String note;

  const FewShotExample({
    required this.input,
    required this.expectedOutput,
    required this.category,
    this.note = '',
  });
}

class FewShotExampleStore {
  static const List<FewShotExample> _allExamples = [
    FewShotExample(
      input: '打两注358',
      expectedOutput: '{"items":[{"number":"358","playTypeCode":"single","playTypeName":"直选","multiplier":2.0,"lotteryType":1,"confidence":0.95}]}',
      category: '口语化',
      note: '打=投，注=倍',
    ),
    FewShotExample(
      input: '来个358',
      expectedOutput: '{"items":[{"number":"358","playTypeCode":"group6","playTypeName":"组六","multiplier":1.0,"lotteryType":1,"confidence":0.9}]}',
      category: '省略语',
      note: '来个=组选，三位不同数字为组六',
    ),
    FewShotExample(
      input: '来一组112',
      expectedOutput: '{"items":[{"number":"112","playTypeCode":"group3","playTypeName":"组三","multiplier":1.0,"lotteryType":1,"confidence":0.9}]}',
      category: '省略语',
      note: '来一组=组选，含对子为组三',
    ),
    FewShotExample(
      input: '独胆5和358直选',
      expectedOutput: '{"items":[{"number":"5","playTypeCode":"dan","playTypeName":"独胆","multiplier":1.0,"lotteryType":1,"confidence":0.9},{"number":"358","playTypeCode":"single","playTypeName":"直选","multiplier":1.0,"lotteryType":1,"confidence":0.95}]}',
      category: '混合表达',
      note: '一句话含多个投注，分别识别',
    ),
    FewShotExample(
      input: '定个8',
      expectedOutput: '{"items":[{"number":"8","playTypeCode":"pos1","playTypeName":"一码定位","multiplier":1.0,"lotteryType":1,"confidence":0.85}]}',
      category: '口语化',
      note: '定个=定位',
    ),
    FewShotExample(
      input: '358组',
      expectedOutput: '{"items":[{"number":"358","playTypeCode":"group6","playTypeName":"组六","multiplier":1.0,"lotteryType":1,"confidence":0.9}]}',
      category: '反例',
      note: '常见错误：误识别为直选。正确应为组选（组六），因"组"后缀表示组选',
    ),
    FewShotExample(
      input: '112组',
      expectedOutput: '{"items":[{"number":"112","playTypeCode":"group3","playTypeName":"组三","multiplier":1.0,"lotteryType":1,"confidence":0.9}]}',
      category: '反例',
      note: '常见错误：误识别为直选。正确应为组三，含对子且"组"后缀',
    ),
    FewShotExample(
      input: '五块钱打两注组六258',
      expectedOutput: '{"items":[{"number":"258","playTypeCode":"group6","playTypeName":"组六","multiplier":2.0,"lotteryType":1,"confidence":0.85}]}',
      category: '混合表达',
      note: '口语化金额+倍数+玩法+号码混合表达',
    ),
    FewShotExample(
      input: '双飞258',
      expectedOutput: '{"items":[{"number":"258","playTypeCode":"shuangfei_g6","playTypeName":"双飞组六","multiplier":1.0,"lotteryType":1,"confidence":0.95}]}',
      category: '双飞',
      note: '完整词"双飞"，3位各不同→shuangfei_g6',
    ),
    FewShotExample(
      input: '飞112',
      expectedOutput: '{"items":[{"number":"112","playTypeCode":"shuangfei_g3","playTypeName":"双飞对子","multiplier":1.0,"lotteryType":1,"confidence":0.95}]}',
      category: '双飞',
      note: '简写"飞"=双飞，3位含对子→shuangfei_g3',
    ),
    FewShotExample(
      input: '飞18，08各50',
      expectedOutput: '{"items":[{"number":"18","playTypeCode":"shuangfei_g6","playTypeName":"双飞组六","multiplier":5.0,"lotteryType":1,"confidence":0.9},{"number":"08","playTypeCode":"shuangfei_g6","playTypeName":"双飞组六","multiplier":5.0,"lotteryType":1,"confidence":0.9}]}',
      category: '金额表达',
      note: '"各50"=每注50元，倍数=50÷10=5.0',
    ),
    FewShotExample(
      input: '358共6',
      expectedOutput: '{"items":[{"number":"358","playTypeCode":"single","playTypeName":"直选","multiplier":3.0,"lotteryType":1,"confidence":0.9}]}',
      category: '金额表达',
      note: '"共6"=总金额6元，1注，倍数=6÷1÷2=3.0',
    ),
    FewShotExample(
      input: '飞机号358',
      expectedOutput: '{"items":[{"number":"358","playTypeCode":"single","playTypeName":"直选","multiplier":1.0,"lotteryType":1,"confidence":0.85}]}',
      category: '反例',
      note: '"飞"字非术语上下文（飞机），不识别为双飞，仅识别358为直选',
    ),
  ];

  static List<FewShotExample> get allExamples => _allExamples;

  static int estimateTokens(List<FewShotExample> examples) {
    int totalChars = 0;
    for (final ex in examples) {
      totalChars += ex.input.length;
      totalChars += ex.expectedOutput.length;
      totalChars += ex.category.length;
      totalChars += ex.note.length;
    }
    return (totalChars / 1.5).ceil();
  }

  static List<FewShotExample> getExamples({int maxTokens = 1500}) {
    final all = List<FewShotExample>.from(_allExamples);
    if (estimateTokens(all) <= maxTokens) return all;

    const priority = ['双飞', '金额表达', '反例', '混合表达', '口语化', '省略语'];
    for (final cat in priority) {
      if (estimateTokens(all) <= maxTokens) break;
      all.removeWhere((e) => e.category == cat);
    }
    return all;
  }

  static bool validatePlayTypeCodes() {
    final codes = PlayTypes.all.map((p) => p.code).toSet();
    for (final ex in _allExamples) {
      try {
        final decoded = ex.expectedOutput;
        if (!decoded.contains('"playTypeCode":"')) continue;
        final regex = RegExp(r'"playTypeCode":"(\w+)"');
        for (final match in regex.allMatches(decoded)) {
          final code = match.group(1)!;
          if (!codes.contains(code)) return false;
        }
      } catch (_) {
        return false;
      }
    }
    return true;
  }
}