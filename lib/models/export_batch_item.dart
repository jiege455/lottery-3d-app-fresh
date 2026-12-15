/// 提取批次明细：记录一次提取中「每条原始投注记录实际被提取了多少倍」。
/// 撤回批次时据此精确回减 bet_records.exported_multiplier，不影响其他批次。
class ExportBatchItem {
  final int? id;
  final String batchUid;
  final int betId;
  final String number;
  final String playType;
  final int lotteryType;
  final double exportMultiplier;
  final double baseAmount;
  final DateTime createTime;

  ExportBatchItem({
    this.id,
    required this.batchUid,
    required this.betId,
    required this.number,
    required this.playType,
    this.lotteryType = 1,
    required this.exportMultiplier,
    this.baseAmount = 2.0,
    DateTime? createTime,
  }) : createTime = createTime ?? DateTime.now();

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'batch_uid': batchUid,
      'bet_id': betId,
      'number': number,
      'play_type': playType,
      'lottery_type': lotteryType,
      'export_multiplier': exportMultiplier,
      'base_amount': baseAmount,
      'create_time': createTime.toIso8601String(),
    };
    if (id != null) map['id'] = id;
    return map;
  }

  factory ExportBatchItem.fromMap(Map<String, dynamic> map) {
    return ExportBatchItem(
      id: map['id'] as int?,
      batchUid: (map['batch_uid'] ?? '') as String,
      betId: (map['bet_id'] as num?)?.toInt() ?? 0,
      number: (map['number'] ?? '') as String,
      playType: (map['play_type'] ?? '') as String,
      lotteryType: (map['lottery_type'] as num?)?.toInt() ?? 1,
      exportMultiplier: (map['export_multiplier'] as num?)?.toDouble() ?? 0.0,
      baseAmount: (map['base_amount'] as num?)?.toDouble() ?? 2.0,
      createTime: map['create_time'] != null
          ? (DateTime.tryParse(map['create_time'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

/// 撤回批次的结果
class ExportUndoResult {
  /// 是否找到并执行了撤回（批次不存在或旧数据返回 false）
  final bool undone;

  /// 成功回减的投注记录数
  final int restoredBets;

  /// 因记录不存在或校验不匹配而跳过的明细数
  final int skippedBets;

  /// 删除的提取历史行数
  final int removedHistoryRows;

  /// 实际退回的倍数合计
  final double restoredMultiplier;

  const ExportUndoResult({
    required this.undone,
    this.restoredBets = 0,
    this.skippedBets = 0,
    this.removedHistoryRows = 0,
    this.restoredMultiplier = 0.0,
  });

  const ExportUndoResult.none()
      : undone = false,
        restoredBets = 0,
        skippedBets = 0,
        removedHistoryRows = 0,
        restoredMultiplier = 0.0;
}
