import 'slang_normalize_result.dart';

class ChineseSlangPreprocessor {
  static const Map<String, String> _slangMap = {
    '来一组': '组选',
    '来个': '组选',
    '定个': '定位',
    '块钱': '元',
    '米': '元',
    '块': '元',
    '打': '投',
    '注': '倍',
  };

  static const Set<String> _feiNonTermChars = {
    '机', '天', '镖', '行', '速', '船', '翔', '跃', '奔',
    '鸟', '虫', '鱼', '龙', '虎', '狼', '狐', '猫', '狗',
    '鼠', '蛇', '蛾', '碟', '盘', '弹', '逝', '舞', '檐',
    '鹰', '鸿', '雁', '毛', '沙', '灾', '腿', '吻', '针',
    '雪', '雨', '云', '霞', '虹', '光', '箭', '刀',
  };

  static final RegExp _feiContextRegex = RegExp(r'[\d\s,，、;；|]');

  static String translate(String text) {
    return translateWithDiagnostics(text).normalizedText;
  }

  static SlangNormalizeResult translateWithDiagnostics(String text) {
    var result = text;
    final hits = <SlangHit>[];

    for (final entry in _slangMap.entries) {
      if (!result.contains(entry.key)) continue;

      final count = result.split(entry.key).length - 1;
      if (count <= 0) continue;

      result = result.replaceAll(entry.key, entry.value);
      hits.add(SlangHit(
        original: entry.key,
        replacement: entry.value,
        count: count,
      ));
    }

    int feiCount = 0;
    final feiBuffer = StringBuffer();
    for (int i = 0; i < result.length; i++) {
      if (result[i] == '飞') {
        if (i > 0 && result[i - 1] == '双') {
          feiBuffer.write(result[i]);
          continue;
        }
        bool isTermContext = false;
        if (i + 1 < result.length) {
          final nextChar = result[i + 1];
          if (_feiContextRegex.hasMatch(nextChar) || !_feiNonTermChars.contains(nextChar)) {
            isTermContext = true;
          }
        } else {
          isTermContext = true;
        }
        if (isTermContext) {
          feiBuffer.write('双飞');
          feiCount++;
          continue;
        }
      }
      feiBuffer.write(result[i]);
    }
    if (feiCount > 0) {
      result = feiBuffer.toString();
      hits.add(SlangHit(
        original: '飞',
        replacement: '双飞',
        count: feiCount,
      ));
    }

    return SlangNormalizeResult(normalizedText: result, hits: hits);
  }
}