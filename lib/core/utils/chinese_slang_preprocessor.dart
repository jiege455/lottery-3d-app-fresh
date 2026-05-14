class ChineseSlangPreprocessor {
  static const Map<String, String> _slangMap = {
    '米': '元',
    '块钱': '元',
    '块': '元',
  };

  static String translate(String text) {
    var result = text;
    for (final entry in _slangMap.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result;
  }
}