class CustomParseRule {
  final int? id;
  final String name;
  final String regexPattern;
  final int numberGroup;
  final int? multiplierGroup;
  final String playType;
  final String playTypeName;
  final int priority;
  final DateTime createdAt;

  CustomParseRule({
    this.id,
    required this.name,
    required this.regexPattern,
    required this.numberGroup,
    this.multiplierGroup,
    required this.playType,
    required this.playTypeName,
    this.priority = 100,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'name': name,
      'regex_pattern': regexPattern,
      'number_group': numberGroup,
      'multiplier_group': multiplierGroup,
      'play_type': playType,
      'play_type_name': playTypeName,
      'priority': priority,
      'created_at': createdAt.toIso8601String(),
    };
    if (id != null) map['id'] = id;
    return map;
  }

  factory CustomParseRule.fromMap(Map<String, dynamic> map) {
    return CustomParseRule(
      id: map['id'] as int?,
      name: (map['name'] ?? '') as String,
      regexPattern: (map['regex_pattern'] ?? '') as String,
      numberGroup: map['number_group'] as int? ?? 1,
      multiplierGroup: map['multiplier_group'] as int?,
      playType: (map['play_type'] ?? 'single') as String,
      playTypeName: (map['play_type_name'] ?? '直选') as String,
      priority: map['priority'] as int? ?? 100,
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  CustomParseRule copyWith({
    int? id,
    String? name,
    String? regexPattern,
    int? numberGroup,
    int? multiplierGroup,
    String? playType,
    String? playTypeName,
    int? priority,
    DateTime? createdAt,
  }) {
    return CustomParseRule(
      id: id ?? this.id,
      name: name ?? this.name,
      regexPattern: regexPattern ?? this.regexPattern,
      numberGroup: numberGroup ?? this.numberGroup,
      multiplierGroup: multiplierGroup ?? this.multiplierGroup,
      playType: playType ?? this.playType,
      playTypeName: playTypeName ?? this.playTypeName,
      priority: priority ?? this.priority,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
