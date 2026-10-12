class SlangHit {
  final String original;
  final String replacement;
  final int count;

  const SlangHit({
    required this.original,
    required this.replacement,
    required this.count,
  });

  @override
  String toString() => 'SlangHit($original→$replacement, count=$count)';
}

class SlangNormalizeResult {
  final String normalizedText;
  final List<SlangHit> hits;

  const SlangNormalizeResult({
    required this.normalizedText,
    required this.hits,
  });

  bool get hasAnyHit => hits.isNotEmpty;

  factory SlangNormalizeResult.identity(String text) {
    return SlangNormalizeResult(normalizedText: text, hits: const []);
  }

  String get hitSummary {
    if (hits.isEmpty) return '';
    return hits.map((h) => '${h.original}→${h.replacement}×${h.count}').join(', ');
  }
}