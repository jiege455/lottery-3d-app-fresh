import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:encrypt/encrypt.dart';

import 'ai_provider_registry.dart';
import 'ai_recognize_models.dart';

class AiConfigService {
  static const String _keyPrefix = 'ai_deepseek_';
  static const String _keyApiKey = '${_keyPrefix}api_key';
  static const String _keyModel = '${_keyPrefix}model';
  static const String _keyEnabled = '${_keyPrefix}enabled';
  static const String _keyTimeout = '${_keyPrefix}timeout';
  static const String _keyEncKey = '${_keyPrefix}enc_key';

  static const String _keyActiveProvider = 'ai_active_provider';
  static const String _keyEnabledGlobal = 'ai_enabled';
  static const String _keyTimeoutGlobal = 'ai_timeout';
  static const String _keyMigrated = 'ai_config_migrated';
  static const String _providerKeyPrefix = 'ai_provider_';

  static const String _defaultModel = 'deepseek-chat';
  static const int _defaultTimeout = 30;
  static const int _minTimeout = 10;
  static const int _maxTimeout = 60;

  static String _apiKeyKeyFor(String providerId) =>
      '${_providerKeyPrefix}${providerId}_api_key';

  static String _modelKeyFor(String providerId) =>
      '${_providerKeyPrefix}${providerId}_model';

  static String _enabledKeyFor(String providerId) =>
      '$_providerKeyPrefix${providerId}_enabled';

  static const String _keyLastUsedProvider = 'ai_last_used_provider';
  static const String _keyLastUsedPrimary = 'ai_last_used_primary';
  static const String _keyLastUsedAt = 'ai_last_used_at';

  static Future<Key> _getOrCreateKey() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_keyEncKey);
    if (stored != null && stored.isNotEmpty) {
      try {
        return Key(Uint8List.fromList(base64.decode(stored)));
      } catch (_) {}
    }
    final random = Random.secure();
    final keyBytes = List<int>.generate(32, (_) => random.nextInt(256));
    await prefs.setString(_keyEncKey, base64.encode(keyBytes));
    return Key(Uint8List.fromList(keyBytes));
  }

  static Future<String> _encrypt(String plain) async {
    final key = await _getOrCreateKey();
    final iv = IV.fromSecureRandom(16);
    final encrypter = Encrypter(AES(key));
    final encrypted = encrypter.encrypt(plain, iv: iv);
    return 'v2:${base64.encode(iv.bytes)}:${encrypted.base64}';
  }

  static Future<String?> _decrypt(String encoded) async {
    if (!encoded.startsWith('v2:')) return null;
    final parts = encoded.substring(3).split(':');
    if (parts.length != 2) return null;
    try {
      final key = await _getOrCreateKey();
      final iv = IV(Uint8List.fromList(base64.decode(parts[0])));
      final encrypter = Encrypter(AES(key));
      return encrypter.decrypt64(parts[1], iv: iv);
    } catch (_) {
      return null;
    }
  }

  static String _legacyDeobfuscate(String encoded) {
    try {
      final legacyKey = 'lottery3d_ai_obfuscate_v1';
      final bytes = base64.decode(encoded);
      final keyBytes = utf8.encode(legacyKey);
      final result = List<int>.generate(
          bytes.length, (i) => bytes[i] ^ keyBytes[i % keyBytes.length]);
      return utf8.decode(result);
    } catch (_) {
      return '';
    }
  }

  static String maskApiKey(String apiKey) {
    if (apiKey.isEmpty) return '';
    if (apiKey.length <= 8) return '*' * apiKey.length;
    final prefix = apiKey.substring(0, 3);
    final suffix = apiKey.substring(apiKey.length - 2);
    final masked = '*' * (apiKey.length - 5);
    return '$prefix$masked$suffix';
  }

  static int _clampTimeout(int seconds) {
    if (seconds < _minTimeout) return _minTimeout;
    if (seconds > _maxTimeout) return _maxTimeout;
    return seconds;
  }

  static Future<String> getActiveProviderId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(_keyActiveProvider);
      if (id == null || id.isEmpty || !AiProviderRegistry.exists(id)) {
        return AiProviderRegistry.defaultProviderId;
      }
      return id;
    } catch (_) {
      return AiProviderRegistry.defaultProviderId;
    }
  }

  static Future<void> saveActiveProviderId(String providerId) async {
    if (!AiProviderRegistry.exists(providerId)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyActiveProvider, providerId);
    } catch (_) {}
  }

  static Future<String?> getApiKeyFor(String providerId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var encoded = prefs.getString(_apiKeyKeyFor(providerId));
      var fromLegacy = false;
      if ((encoded == null || encoded.isEmpty) &&
          providerId == AiProviderRegistry.defaultProviderId) {
        encoded = prefs.getString(_keyApiKey);
        fromLegacy = true;
      }
      if (encoded == null || encoded.isEmpty) return null;
      if (encoded.startsWith('v2:')) {
        final plain = await _decrypt(encoded);
        if (plain == null || plain.isEmpty) return null;
        if (fromLegacy) {
          await prefs.setString(_apiKeyKeyFor(providerId), encoded);
        }
        return plain;
      }
      final plain = _legacyDeobfuscate(encoded);
      if (plain.isEmpty) return null;
      await saveApiKeyFor(providerId, plain);
      return plain;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveApiKeyFor(String providerId, String apiKey) async {
    try {
      final encoded = await _encrypt(apiKey);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_apiKeyKeyFor(providerId), encoded);
    } catch (_) {}
  }

  static Future<void> clearApiKeyFor(String providerId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_apiKeyKeyFor(providerId));
      if (providerId == AiProviderRegistry.defaultProviderId) {
        await prefs.remove(_keyApiKey);
      }
    } catch (_) {}
  }

  static Future<String> getModelFor(String providerId) async {
    final fallback = AiProviderRegistry.byId(providerId).defaultModel;
    try {
      final prefs = await SharedPreferences.getInstance();
      var model = prefs.getString(_modelKeyFor(providerId));
      if ((model == null || model.isEmpty) &&
          providerId == AiProviderRegistry.defaultProviderId) {
        model = prefs.getString(_keyModel);
        if (model != null && model.isNotEmpty) {
          await prefs.setString(_modelKeyFor(providerId), model);
        }
      }
      if (model == null || model.isEmpty) return fallback;
      return model;
    } catch (_) {
      return fallback;
    }
  }

  static Future<void> saveModelFor(String providerId, String model) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_modelKeyFor(providerId), model);
    } catch (_) {}
  }

  static Future<bool> getProviderEnabledFor(String providerId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enabledKeyFor(providerId)) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> saveProviderEnabledFor(
      String providerId, bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKeyFor(providerId), enabled);
    } catch (_) {}
  }

  static Future<void> resetAllProviderEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final config in AiProviderRegistry.all) {
        await prefs.remove(_enabledKeyFor(config.providerId));
      }
    } catch (_) {}
  }

  static Future<void> saveLastUsedProvider({
    required String providerId,
    required String primaryProviderId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyLastUsedProvider, providerId);
      await prefs.setString(_keyLastUsedPrimary, primaryProviderId);
      await prefs.setString(_keyLastUsedAt, DateTime.now().toIso8601String());
    } catch (_) {}
  }

  static Future<AiLastUsedInfo?> getLastUsedProvider() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final providerId = prefs.getString(_keyLastUsedProvider);
      final primaryId = prefs.getString(_keyLastUsedPrimary);
      final at = prefs.getString(_keyLastUsedAt);
      if (providerId == null ||
          providerId.isEmpty ||
          primaryId == null ||
          primaryId.isEmpty ||
          at == null ||
          at.isEmpty) {
        return null;
      }
      final happenedAt = DateTime.tryParse(at);
      if (happenedAt == null) return null;
      return AiLastUsedInfo(
        providerId: providerId,
        primaryProviderId: primaryId,
        happenedAt: happenedAt,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearLastUsedProvider() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyLastUsedProvider);
      await prefs.remove(_keyLastUsedPrimary);
      await prefs.remove(_keyLastUsedAt);
    } catch (_) {}
  }

  static Future<void> clearAllApiKeys() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final config in AiProviderRegistry.all) {
        await prefs.remove(_apiKeyKeyFor(config.providerId));
      }
      await prefs.remove(_keyApiKey);
    } catch (_) {}
  }

  static Future<void> ensureMigrated() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_keyMigrated) ?? false) return;
      final existing =
          prefs.getString(_apiKeyKeyFor(AiProviderRegistry.defaultProviderId));
      if (existing != null && existing.isNotEmpty) {
        await prefs.setBool(_keyMigrated, true);
        return;
      }
      final legacyEncoded = prefs.getString(_keyApiKey);
      if (legacyEncoded != null && legacyEncoded.isNotEmpty) {
        if (legacyEncoded.startsWith('v2:')) {
          final plain = await _decrypt(legacyEncoded);
          if (plain != null && plain.isNotEmpty) {
            await prefs.setString(
                _apiKeyKeyFor(AiProviderRegistry.defaultProviderId),
                legacyEncoded);
          }
        } else {
          final plain = _legacyDeobfuscate(legacyEncoded);
          if (plain.isNotEmpty) {
            final encoded = await _encrypt(plain);
            await prefs.setString(
                _apiKeyKeyFor(AiProviderRegistry.defaultProviderId), encoded);
          }
        }
      }
      final newModel =
          prefs.getString(_modelKeyFor(AiProviderRegistry.defaultProviderId));
      if (newModel == null || newModel.isEmpty) {
        final legacyModel = prefs.getString(_keyModel);
        await prefs.setString(
            _modelKeyFor(AiProviderRegistry.defaultProviderId),
            (legacyModel == null || legacyModel.isEmpty)
                ? _defaultModel
                : legacyModel);
      }
      if (prefs.getBool(_keyEnabledGlobal) == null) {
        await prefs.setBool(
            _keyEnabledGlobal, prefs.getBool(_keyEnabled) ?? false);
      }
      if (prefs.getInt(_keyTimeoutGlobal) == null) {
        await prefs.setInt(_keyTimeoutGlobal,
            _clampTimeout(prefs.getInt(_keyTimeout) ?? _defaultTimeout));
      }
      final active = prefs.getString(_keyActiveProvider);
      if (active == null || active.isEmpty) {
        await prefs.setString(
            _keyActiveProvider, AiProviderRegistry.defaultProviderId);
      }
      await prefs.setBool(_keyMigrated, true);
    } catch (_) {}
  }

  static Future<bool> getEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getBool(_keyEnabledGlobal);
      if (value != null) return value;
      return prefs.getBool(_keyEnabled) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> saveEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyEnabledGlobal, enabled);
    } catch (_) {}
  }

  static Future<int> getTimeout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getInt(_keyTimeoutGlobal);
      if (value != null) return _clampTimeout(value);
      return _clampTimeout(prefs.getInt(_keyTimeout) ?? _defaultTimeout);
    } catch (_) {
      return _defaultTimeout;
    }
  }

  static Future<void> saveTimeout(int seconds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyTimeoutGlobal, _clampTimeout(seconds));
    } catch (_) {}
  }

  static Future<String?> getApiKey() =>
      getApiKeyFor(AiProviderRegistry.defaultProviderId);

  static Future<void> saveApiKey(String apiKey) =>
      saveApiKeyFor(AiProviderRegistry.defaultProviderId, apiKey);

  static Future<void> clearApiKey() =>
      clearApiKeyFor(AiProviderRegistry.defaultProviderId);

  static Future<String> getModel() =>
      getModelFor(AiProviderRegistry.defaultProviderId);

  static Future<void> saveModel(String model) =>
      saveModelFor(AiProviderRegistry.defaultProviderId, model);
}