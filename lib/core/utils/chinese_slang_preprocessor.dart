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

    return SlangNormalizeResult(normalizedText: result, hits: hits);
  }
}