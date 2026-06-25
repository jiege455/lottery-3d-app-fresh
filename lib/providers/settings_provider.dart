import 'package:flutter/material.dart';
import '../models/app_settings.dart';
import '../services/db_service.dart';
import '../core/constants/play_types.dart';
import '../core/utils/custom_format.dart';

class SettingsProvider with ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;
  AppSettings _settings = AppSettings();
  bool _isLoaded = false;
  Map<String, double> _playTypeAmounts = {};
  Map<String, double> _defaultAmounts = {};
  Map<String, double> _playTypeWinAmounts = {};

  AppSettings get settings => _settings;
  double get defaultMultiplier => _settings.defaultMultiplier;
  int get defaultLotteryType => _settings.defaultLotteryType;
  bool get isLoaded => _isLoaded;
  bool get autoConvertToSingle => _settings.autoConvertToSingle;
  Map<String, double> get playTypeAmounts => _playTypeAmounts;
  Map<String, double> get playTypeWinAmounts => _playTypeWinAmounts;

  SettingsProvider() {
    _initDefaultAmounts();
  }

  void _initDefaultAmounts() {
    _defaultAmounts = {};
    for (final pt in PlayTypes.all) {
      _defaultAmounts[pt.code] = pt.baseAmount;
    }
  }

  double getPlayTypeAmount(String playType) {
    return _playTypeAmounts[playType] ?? _defaultAmounts[playType] ?? 2.0;
  }

  double getPlayTypeWinAmount(String playType) {
    return _playTypeWinAmounts[playType] ?? 0.0;
  }

  List<String> get quickAmounts => _settings.quickAmountList;

  Future<void> updateQuickAmounts(String amounts) async {
    try {
      _settings.quickAmounts = amounts;
      await _db.updateSettings(_settings);
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.updateQuickAmounts error: $e');
      notifyListeners();
    }
  }

  Future<void> loadSettings() async {
    try {
      _settings = await _db.getSettings();
      final result = await _db.getPlayTypeAmountsAndWinAmounts();
      _playTypeAmounts = result.amounts;
      _playTypeWinAmounts = result.winAmounts;
      _isLoaded = true;
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.loadSettings error: $e');
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> updateMultiplier(double value) async {
    try {
      _settings.defaultMultiplier = value;
      await _db.updateSettings(_settings);
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.updateMultiplier error: $e');
      notifyListeners();
    }
  }

  Future<void> updateLotteryType(int value) async {
    try {
      _settings.defaultLotteryType = value;
      await _db.updateSettings(_settings);
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.updateLotteryType error: $e');
      notifyListeners();
    }
  }

  Future<void> updateBackupTime(String time) async {
    try {
      _settings.lastBackupTime = time;
      await _db.updateSettings(_settings);
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.updateBackupTime error: $e');
      notifyListeners();
    }
  }

  Future<void> updateAutoConvertToSingle(bool value) async {
    try {
      _settings.autoConvertToSingle = value;
      await _db.updateSettings(_settings);
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.updateAutoConvertToSingle error: $e');
      notifyListeners();
    }
  }

  Future<void> updatePlayTypeAmount(String playType, double amount, double winAmount) async {
    try {
      await _db.setPlayTypeAmount(playType, amount, winAmount);
      _playTypeAmounts[playType] = amount;
      _playTypeWinAmounts[playType] = winAmount;
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.updatePlayTypeAmount error: $e');
      notifyListeners();
    }
  }

  Future<void> resetPlayTypeAmounts() async {
    try {
      await _db.resetPlayTypeAmounts();
      _playTypeAmounts.clear();
      _playTypeWinAmounts.clear();
      notifyListeners();
    } catch (e) {
      print('SettingsProvider.resetPlayTypeAmounts error: $e');
      notifyListeners();
    }
  }

  Future<List<CustomFormatRule>> loadCustomFormatRules() async {
    try {
      final rows = await _db.getCustomFormatRules();
      return rows.map((r) => CustomFormatRule.fromMap(r)).toList();
    } catch (e) {
      print('SettingsProvider.loadCustomFormatRules error: $e');
      return [];
    }
  }

  Future<void> saveCustomFormatRules(List<CustomFormatRule> rules) async {
    try {
      final rows = rules.map((r) => r.toMap()).toList();
      await _db.saveCustomFormatRules(rows);
    } catch (e) {
      print('SettingsProvider.saveCustomFormatRules error: $e');
    }
  }
}
