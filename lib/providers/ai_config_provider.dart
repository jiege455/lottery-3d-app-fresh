import 'package:flutter/foundation.dart';
import '../services/ai/ai_config_service.dart';
import '../services/ai/ai_recognize_service.dart';

class AiConfigProvider extends ChangeNotifier {
  String? _apiKey;
  String _model = 'deepseek-chat';
  bool _enabled = false;
  int _timeoutSeconds = 30;
  bool _loaded = false;

  bool get isEnabled => _enabled;
  bool get hasApiKey => _apiKey != null && _apiKey!.isNotEmpty;
  String get maskedApiKey => hasApiKey ? AiConfigService.maskApiKey(_apiKey!) : '';
  String get model => _model;
  int get timeoutSeconds => _timeoutSeconds;
  bool get isLoaded => _loaded;
  String? get apiKeyForRequest => hasApiKey ? _apiKey : null;

  Future<void> loadConfig() async {
    try {
      _apiKey = await AiConfigService.getApiKey();
      _model = await AiConfigService.getModel();
      _enabled = await AiConfigService.getEnabled();
      _timeoutSeconds = await AiConfigService.getTimeout();
      _loaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.loadConfig error: $e');
      _loaded = true;
    }
  }

  Future<bool> saveApiKey(String apiKey) async {
    if (apiKey.trim().isEmpty) return false;
    try {
      await AiConfigService.saveApiKey(apiKey.trim());
      _apiKey = apiKey.trim();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('AiConfigProvider.saveApiKey error: $e');
      return false;
    }
  }

  Future<void> saveModel(String model) async {
    try {
      final value = model.trim().isEmpty ? 'deepseek-chat' : model.trim();
      await AiConfigService.saveModel(value);
      _model = value;
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.saveModel error: $e');
    }
  }

  Future<void> saveEnabled(bool enabled) async {
    try {
      await AiConfigService.saveEnabled(enabled);
      _enabled = enabled;
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.saveEnabled error: $e');
    }
  }

  Future<void> saveTimeout(int seconds) async {
    try {
      await AiConfigService.saveTimeout(seconds);
      _timeoutSeconds = await AiConfigService.getTimeout();
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.saveTimeout error: $e');
    }
  }

  Future<void> clearConfig() async {
    try {
      await AiConfigService.clearApiKey();
      await AiConfigService.saveEnabled(false);
      _apiKey = null;
      _enabled = false;
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.clearConfig error: $e');
    }
  }

  Future<bool> testConnection() async {
    if (!hasApiKey) return false;
    try {
      return await AiRecognizeService.testConnection(
        apiKey: _apiKey!,
        model: _model,
        timeoutSeconds: 10,
      );
    } catch (e) {
      debugPrint('AiConfigProvider.testConnection error: $e');
      return false;
    }
  }
}