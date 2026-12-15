
class ExportHistory {
  final int? id;
  final String number;
  final String playType;
  final String playTypeName;
  final int lotteryType;
  final double exportMultiplier;
  final double amount;
  final double baseAmount;
  final String batchId;
  final String exportMode;
  /// 提取批次标识：同一次提取写入的历史行共用同一个值；旧数据为空字符串（不可撤回）
  final String batchUid;
  final DateTime createTime;
  ExportHistory({
    this.id,
    required this.number,
    required this.playType,
    required this.playTypeName,
    this.lotteryType = 1,
    this.exportMultiplier = 0.0,
    this.amount = 0.0,
    this.baseAmount = 2.0,
    this.batchId = "",
    this.exportMode = "copy",
    this.batchUid = "",
    DateTime? createTime,
  }) : createTime = createTime ?? DateTime.now();
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      "number": number,
      "play_type": playType,
      "play_type_name": playTypeName,
      "lottery_type": lotteryType,
      "export_multiplier": exportMultiplier,
      "amount": amount,
      "base_amount": baseAmount,
      "batch_id": batchId,
      "export_mode": exportMode,
      "batch_uid": batchUid,
      "create_time": createTime.toIso8601String(),
    };
    if (id != null) map["id"] = id;
    return map;
  }
  factory ExportHistory.fromMap(Map<String, dynamic> map) {
    return ExportHistory(
      id: map["id"] as int?,
      number: (map["number"] ?? "") as String,
      playType: (map["play_type"] ?? "") as String,
      playTypeName: (map["play_type_name"] ?? "") as String,
      lotteryType: (map["lottery_type"] ?? 1) as int,
      exportMultiplier: (map["export_multiplier"] as num?)?.toDouble() ?? 0.0,
      amount: (map["amount"] as num?)?.toDouble() ?? 0.0,
      baseAmount: (map["base_amount"] as num?)?.toDouble() ?? 2.0,
      batchId: (map["batch_id"] ?? "") as String,
      exportMode: (map["export_mode"] ?? "copy") as String,
      batchUid: (map["batch_uid"] ?? "") as String,
      createTime: map["create_time"] != null
          ? (DateTime.tryParse(map["create_time"].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
  ExportHistory copyWith({
    int? id,
    String? number,
    String? playType,
    String? playTypeName,
    int? lotteryType,
    double? exportMultiplier,
    double? amount,
    double? baseAmount,
    String? batchId,
    String? exportMode,
    String? batchUid,
    DateTime? createTime,
  }) {
    return ExportHistory(
      id: id ?? this.id,
      number: number ?? this.number,
      playType: playType ?? this.playType,
      playTypeName: playTypeName ?? this.playTypeName,
      lotteryType: lotteryType ?? this.lotteryType,
      exportMultiplier: exportMultiplier ?? this.exportMultiplier,
      amount: amount ?? this.amount,
      baseAmount: baseAmount ?? this.baseAmount,
      batchId: batchId ?? this.batchId,
      exportMode: exportMode ?? this.exportMode,
      batchUid: batchUid ?? this.batchUid,
      createTime: createTime ?? this.createTime,
    );
  }
}
