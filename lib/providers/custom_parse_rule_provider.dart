import 'package:flutter/foundation.dart';
import '../models/custom_parse_rule.dart';
import '../services/db_service.dart';

class CustomParseRuleProvider with ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<CustomParseRule> _rules = [];
  bool _isLoaded = false;

  List<CustomParseRule> get rules => _rules;
  bool get isLoaded => _isLoaded;

  Future<void> loadRules() async {
    try {
      _rules = await _db.getAllCustomParseRules();
      _isLoaded = true;
      notifyListeners();
    } catch (e) {
      print('CustomParseRuleProvider.loadRules error: $e');
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<int> addRule(CustomParseRule rule) async {
    try {
      final id = await _db.insertCustomParseRule(rule);
      await loadRules();
      return id;
    } catch (e) {
      print('CustomParseRuleProvider.addRule error: $e');
      return -1;
    }
  }

  Future<void> updateRule(CustomParseRule rule) async {
    try {
      await _db.updateCustomParseRule(rule);
      await loadRules();
    } catch (e) {
      print('CustomParseRuleProvider.updateRule error: $e');
    }
  }

  Future<void> deleteRule(int id) async {
    try {
      await _db.deleteCustomParseRule(id);
      _rules.removeWhere((r) => r.id == id);
      notifyListeners();
    } catch (e) {
      print('CustomParseRuleProvider.deleteRule error: $e');
    }
  }
}
