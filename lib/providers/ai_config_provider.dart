import 'package:flutter/foundation.dart';
import '../services/ai/ai_config_service.dart';
import '../services/ai/ai_recognize_service.dart';
import '../services/ai/ai_provider_registry.dart';

class AiConfigProvider extends ChangeNotifier {
  String _activeProviderId = AiProviderRegistry.defaultProviderId;
  final Map<String, String?> _apiKeys = {};
  final Map<String, String> _models = {};
  final Map<String, bool> _enabledStates = {};
  bool _enabled = false;
  int _timeoutSeconds = 30;
  bool _loaded = false;

  String get activeProviderId => _activeProviderId;
  AiProviderConfig get activeProvider =>
      AiProviderRegistry.byId(_activeProviderId);
  List<AiProviderConfig> get providers => AiProviderRegistry.all;
  bool get isEnabled => _enabled;
  int get timeoutSeconds => _timeoutSeconds;
  bool get isLoaded => _loaded;

  bool hasApiKeyFor(String providerId) {
    final key = _apiKeys[providerId];
    return key != null && key.isNotEmpty;
  }

  String maskedApiKeyFor(String providerId) {
    final key = _apiKeys[providerId];
    if (key == null || key.isEmpty) return '';
    return AiConfigService.maskApiKey(key);
  }

  String modelFor(String providerId) {
    final model = _models[providerId];
    if (model == null || model.isEmpty) {
      return AiProviderRegistry.byId(providerId).defaultModel;
    }
    return model;
  }

  bool get hasApiKey => hasApiKeyFor(_activeProviderId);
  String get maskedApiKey => maskedApiKeyFor(_activeProviderId);
  String get model => modelFor(_activeProviderId);
  String? get apiKeyForRequest =>
      hasApiKey ? _apiKeys[_activeProviderId] : null;

  bool enabledFor(String providerId) => _enabledStates[providerId] ?? true;

  bool get hasAnyAvailableProvider {
    for (final config in AiProviderRegistry.all) {
      if (enabledFor(config.providerId) &&
          hasApiKeyFor(config.providerId)) {
        return true;
      }
    }
    return false;
  }

  bool canSetPrimary(String providerId) =>
      AiProviderRegistry.exists(providerId) &&
      enabledFor(providerId) &&
      hasApiKeyFor(providerId);

  Future<void> loadConfig() async {
    try {
      await AiConfigService.ensureMigrated();
      _activeProviderId = await AiConfigService.getActiveProviderId();
      for (final config in AiProviderRegistry.all) {
        _apiKeys[config.providerId] =
            await AiConfigService.getApiKeyFor(config.providerId);
        _models[config.providerId] =
            await AiConfigService.getModelFor(config.providerId);
        _enabledStates[config.providerId] =
            await AiConfigService.getProviderEnabledFor(config.providerId);
      }
      _enabled = await AiConfigService.getEnabled();
      _timeoutSeconds = await AiConfigService.getTimeout();
      _loaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.loadConfig error: $e');
      _loaded = true;
    }
  }

  Future<void> switchProvider(String providerId) async {
    if (!AiProviderRegistry.exists(providerId)) return;
    if (providerId == _activeProviderId) return;
    try {
      await AiConfigService.saveActiveProviderId(providerId);
      _activeProviderId = providerId;
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.switchProvider error: $e');
    }
  }

  Future<void> setProviderEnabled(String providerId, bool enabled) async {
    try {
      await AiConfigService.saveProviderEnabledFor(providerId, enabled);
      _enabledStates[providerId] = enabled;
      if (!enabled && providerId == _activeProviderId) {
        for (final config in AiProviderRegistry.all) {
          if (config.providerId == providerId) continue;
          if (enabledFor(config.providerId) &&
              hasApiKeyFor(config.providerId)) {
            await AiConfigService.saveActiveProviderId(config.providerId);
            _activeProviderId = config.providerId;
            break;
          }
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.setProviderEnabled error: $e');
    }
  }

  Future<bool> setPrimaryProvider(String providerId) async {
    if (!canSetPrimary(providerId)) return false;
    try {
      await AiConfigService.saveActiveProviderId(providerId);
      _activeProviderId = providerId;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('AiConfigProvider.setPrimaryProvider error: $e');
      return false;
    }
  }

  Future<bool> saveApiKeyFor(String providerId, String apiKey) async {
    if (apiKey.trim().isEmpty) return false;
    try {
      await AiConfigService.saveApiKeyFor(providerId, apiKey.trim());
      _apiKeys[providerId] = apiKey.trim();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('AiConfigProvider.saveApiKeyFor error: $e');
      return false;
    }
  }

  Future<void> saveModelFor(String providerId, String model) async {
    try {
      final value = model.trim().isEmpty
          ? AiProviderRegistry.byId(providerId).defaultModel
          : model.trim();
      await AiConfigService.saveModelFor(providerId, value);
      _models[providerId] = value;
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.saveModelFor error: $e');
    }
  }

  Future<bool> saveApiKey(String apiKey) =>
      saveApiKeyFor(_activeProviderId, apiKey);

  Future<void> saveModel(String model) =>
      saveModelFor(_activeProviderId, model);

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
      await AiConfigService.clearAllApiKeys();
      await AiConfigService.saveEnabled(false);
      await AiConfigService
          .saveActiveProviderId(AiProviderRegistry.defaultProviderId);
      await AiConfigService.resetAllProviderEnabled();
      await AiConfigService.clearLastUsedProvider();
      _apiKeys.clear();
      _enabled = false;
      _activeProviderId = AiProviderRegistry.defaultProviderId;
      _enabledStates.clear();
      notifyListeners();
    } catch (e) {
      debugPrint('AiConfigProvider.clearConfig error: $e');
    }
  }

  Future<bool> testConnectionFor(String providerId) async {
    if (!hasApiKeyFor(providerId)) return false;
    try {
      return await AiRecognizeService.testConnection(
        apiKey: _apiKeys[providerId]!,
        model: modelFor(providerId),
        timeoutSeconds: 10,
        providerId: providerId,
      );
    } catch (e) {
      debugPrint('AiConfigProvider.testConnectionFor error: $e');
      return false;
    }
  }

  Future<bool> testConnection() => testConnectionFor(_activeProviderId);
}