class AppSettings {
  double defaultMultiplier;
  int defaultLotteryType;
  String lastBackupTime;
  String quickAmounts;

  AppSettings({
    this.defaultMultiplier = 2.0,
    this.defaultLotteryType = 1,
    this.lastBackupTime = '',
    this.quickAmounts = '2,5,10,0.1,0.2,0.05',
  });

  List<String> get quickAmountList => quickAmounts.split(',').where((s) => s.isNotEmpty).toList();

  Map<String, dynamic> toMap() {
    return {
      'default_multiplier': defaultMultiplier,
      'default_lottery_type': defaultLotteryType,
      'last_backup_time': lastBackupTime,
      'quick_amounts': quickAmounts,
    };
  }

  factory AppSettings.fromMap(Map<String, dynamic> map) {
    return AppSettings(
      defaultMultiplier: (map['default_multiplier'] is num ? (map['default_multiplier'] as num).toDouble() : (double.tryParse(map['default_multiplier']?.toString() ?? '2.0') ?? 2.0)),
      defaultLotteryType: (map['default_lottery_type'] is int ? map['default_lottery_type'] : (int.tryParse(map['default_lottery_type']?.toString() ?? '1') ?? 1)),
      lastBackupTime: (map['last_backup_time'] ?? '') as String,
      quickAmounts: (map['quick_amounts'] ?? '2,5,10,0.1,0.2,0.05') as String,
    );
  }
}
