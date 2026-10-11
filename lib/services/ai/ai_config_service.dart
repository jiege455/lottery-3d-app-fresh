import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:encrypt/encrypt.dart';

class AiConfigService {
  static const String _keyPrefix = 'ai_deepseek_';
  static const String _keyApiKey = '${_keyPrefix}api_key';
  static const String _keyModel = '${_keyPrefix}model';
  static const String _keyEnabled = '${_keyPrefix}enabled';
  static const String _keyTimeout = '${_keyPrefix}timeout';
  static const String _keyEncKey = '${_keyPrefix}enc_key';

  static const String _defaultModel = 'deepseek-chat';
  static const int _defaultTimeout = 30;
  static const int _minTimeout = 10;
  static const int _maxTimeout = 60;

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
      final result = List<int>.generate(bytes.length, (i) => bytes[i] ^ keyBytes[i % keyBytes.length]);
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

  static Future<String?> getApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString(_keyApiKey);
      if (encoded == null || encoded.isEmpty) return null;
      if (encoded.startsWith('v2:')) {
        final plain = await _decrypt(encoded);
        return plain != null && plain.isNotEmpty ? plain : null;
      }
      final plain = _legacyDeobfuscate(encoded);
      if (plain.isEmpty) return null;
      await saveApiKey(plain);
      return plain;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveApiKey(String apiKey) async {
    try {
      final encoded = await _encrypt(apiKey);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyApiKey, encoded);
    } catch (_) {}
  }

  static Future<void> clearApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyApiKey);
    } catch (_) {}
  }

  static Future<String> getModel() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_keyModel) ?? _defaultModel;
    } catch (_) {
      return _defaultModel;
    }
  }

  static Future<void> saveModel(String model) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyModel, model);
    } catch (_) {}
  }

  static Future<bool> getEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_keyEnabled) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> saveEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyEnabled, enabled);
    } catch (_) {}
  }

  static Future<int> getTimeout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return _clampTimeout(prefs.getInt(_keyTimeout) ?? _defaultTimeout);
    } catch (_) {
      return _defaultTimeout;
    }
  }

  static Future<void> saveTimeout(int seconds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyTimeout, _clampTimeout(seconds));
    } catch (_) {}
  }
}