import 'batch_parser.dart';

class KeywordScanResult {
  final bool hit;
  final List<ParsedItem> items;
  final String? missReason;
  final String? matchedKeyword;

  const KeywordScanResult({
    required this.hit,
    this.items = const [],
    this.missReason,
    this.matchedKeyword,
  });

  static const KeywordScanResult empty = KeywordScanResult(
    hit: false,
    missReason: '无术语关键词命中',
  );
}

class AmountExpression {
  final double perBetAmount;
  final String expression;

  const AmountExpression({
    required this.perBetAmount,
    required this.expression,
  });
}