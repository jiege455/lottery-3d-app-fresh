class BetRecord {
  final int? id;
  final String number;
  final String playType;
  final String playTypeName;
  final int lotteryType;
  final double multiplier; // 总倍数（录入时设置的原始倍数）
  final double baseAmount; // 基础金额
  final String batchId; // 批次ID
  final DateTime createTime; // 创建时间
  final bool paidStatus; // 是否已付款
  final String checkedIssue; // 已校验期号
  final double exportedMultiplier; // 已导出的倍数（默认0，导出后累加）

  BetRecord({
    this.id,
    required this.number,
    required this.playType,
    required this.playTypeName,
    this.lotteryType = 1,
    this.multiplier = 1.0,
    this.baseAmount = 2.0,
    this.batchId = '',
    DateTime? createTime,
    this.paidStatus = false,
    this.checkedIssue = '',
    this.exportedMultiplier = 0.0,
  }) : createTime = createTime ?? DateTime.now();

  double get totalAmount => baseAmount * multiplier;

  double get remainingMultiplier => multiplier - exportedMultiplier; // 剩余可用倍数 = 总倍数 - 已导出倍数

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'number': number,
      'play_type': playType,
      'play_type_name': playTypeName,
      'lottery_type': lotteryType,
      'multiplier': multiplier,
      'base_amount': baseAmount,
      'batch_id': batchId,
      'create_time': createTime.toIso8601String(),
      'paid_status': paidStatus ? 1 : 0,
      'checked_issue': checkedIssue,
      'exported_multiplier': exportedMultiplier,
    };
    if (id != null) map['id'] = id;
    return map;
  }

  factory BetRecord.fromMap(Map<String, dynamic> map) {
    return BetRecord(
      id: map['id'] as int?,
      number: (map['number'] ?? '') as String,
      playType: (map['play_type'] ?? '') as String,
      playTypeName: (map['play_type_name'] ?? '') as String,
      lotteryType: (map['lottery_type'] ?? 1) as int,
      multiplier: (map['multiplier'] ?? 1.0) as double,
      baseAmount: (map['base_amount'] ?? 2.0) as double,
      batchId: (map['batch_id'] ?? '') as String,
      paidStatus: (map['paid_status'] ?? 0) == 1,
      checkedIssue: (map['checked_issue'] ?? '') as String,
      exportedMultiplier: (map['exported_multiplier'] as num?)?.toDouble() ?? 0.0, // 安全读取数据库已导出倍数，支持int/double/null，默认0
      createTime: map['create_time'] != null
          ? (DateTime.tryParse(map['create_time'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  BetRecord copyWith({
    int? id,
    String? number,
    String? playType,
    String? playTypeName,
    int? lotteryType,
    double? multiplier,
    double? baseAmount,
    String? batchId,
    DateTime? createTime,
    bool? paidStatus,
    String? checkedIssue,
    double? exportedMultiplier,
  }) {
    return BetRecord(
      id: id ?? this.id,
      number: number ?? this.number,
      playType: playType ?? this.playType,
      playTypeName: playTypeName ?? this.playTypeName,
      lotteryType: lotteryType ?? this.lotteryType,
      multiplier: multiplier ?? this.multiplier,
      baseAmount: baseAmount ?? this.baseAmount,
      batchId: batchId ?? this.batchId,
      createTime: createTime ?? this.createTime,
      paidStatus: paidStatus ?? this.paidStatus,
      checkedIssue: checkedIssue ?? this.checkedIssue,
      exportedMultiplier: exportedMultiplier ?? this.exportedMultiplier,
    );
  }
}
