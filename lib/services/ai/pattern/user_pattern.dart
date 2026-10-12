class UserPattern {
  final String inputText;
  final String playTypeCode;
  final String playTypeName;
  final DateTime createdAt;
  final DateTime lastUsedAt;
  final int useCount;

  const UserPattern({
    required this.inputText,
    required this.playTypeCode,
    required this.playTypeName,
    required this.createdAt,
    required this.lastUsedAt,
    this.useCount = 0,
  });

  factory UserPattern.fromMap(Map<String, dynamic> map) {
    return UserPattern(
      inputText: (map['input_text'] ?? '').toString(),
      playTypeCode: (map['play_type_code'] ?? '').toString(),
      playTypeName: (map['play_type_name'] ?? '').toString(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ?? DateTime.now(),
      lastUsedAt: DateTime.tryParse((map['last_used_at'] ?? '').toString()) ?? DateTime.now(),
      useCount: (map['use_count'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
    'input_text': inputText,
    'play_type_code': playTypeCode,
    'play_type_name': playTypeName,
    'created_at': createdAt.toIso8601String(),
    'last_used_at': lastUsedAt.toIso8601String(),
    'use_count': useCount,
  };
}

class PatternMatchResult {
  final bool hit;
  final UserPattern? pattern;
  final String? missReason;

  const PatternMatchResult({
    required this.hit,
    this.pattern,
    this.missReason,
  });

  static const PatternMatchResult coldStart = PatternMatchResult(
    hit: false,
    missReason: '冷启动：学习记录为空',
  );
}