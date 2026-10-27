import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/services/ai/ai_config_service.dart';

String buildLegacyV1(String plain) {
  final bytes = utf8.encode(plain);
  final keyBytes = utf8.encode('lottery3d_ai_obfuscate_v1');
  final result = List<int>.generate(
      bytes.length, (i) => bytes[i] ^ keyBytes[i % keyBytes.length]);
  return base64.encode(result);
}

void main() {
  group('AiConfigService 多提供商配置', () {
    test('active 缺省回退 deepseek', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await AiConfigService.getActiveProviderId(), 'deepseek');
    });

    test('active 非法存量值回退 deepseek', () async {
      SharedPreferences.setMockInitialValues({'ai_active_provider': 'garbage'});
      expect(await AiConfigService.getActiveProviderId(), 'deepseek');
    });

    test('saveActiveProviderId 合法值持久化、非法值不写入', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveActiveProviderId('zhipu');
      expect(await AiConfigService.getActiveProviderId(), 'zhipu');
      await AiConfigService.saveActiveProviderId('bad-id');
      expect(await AiConfigService.getActiveProviderId(), 'zhipu');
    });

    test('三提供商 Key/model 隔离互不覆盖', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveApiKeyFor('deepseek', 'ds-key-12345678');
      await AiConfigService.saveApiKeyFor('zhipu', 'zp-key-12345678');
      await AiConfigService.saveApiKeyFor('agnes', 'ag-key-12345678');
      await AiConfigService.saveModelFor('zhipu', 'glm-4.5-flash');
      await AiConfigService.saveModelFor('agnes', 'agnes-2.5-flash');
      expect(await AiConfigService.getApiKeyFor('deepseek'), 'ds-key-12345678');
      expect(await AiConfigService.getApiKeyFor('zhipu'), 'zp-key-12345678');
      expect(await AiConfigService.getApiKeyFor('agnes'), 'ag-key-12345678');
      expect(await AiConfigService.getModelFor('zhipu'), 'glm-4.5-flash');
      expect(await AiConfigService.getModelFor('agnes'), 'agnes-2.5-flash');
      expect(await AiConfigService.getModelFor('deepseek'), 'deepseek-chat');
    });

    test('Key 密文按提供商隔离存储且为 v2 前缀', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveApiKeyFor('zhipu', 'zp-key-12345678');
      final prefs = await SharedPreferences.getInstance();
      final cipher = prefs.getString('ai_provider_zhipu_api_key');
      expect(cipher, isNotNull);
      expect(cipher!.startsWith('v2:'), true);
      expect(cipher.contains('zp-key-12345678'), false);
    });

    test('旧方法兼容包装写新 key（deepseek 语义）', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveApiKey('ds-key-12345678');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ai_provider_deepseek_api_key'), isNotNull);
      expect(prefs.getString('ai_deepseek_api_key'), isNull);
      expect(await AiConfigService.getApiKey(), 'ds-key-12345678');
      await AiConfigService.saveModel('deepseek-reasoner');
      expect(await AiConfigService.getModel(), 'deepseek-reasoner');
      expect(
          prefs.getString('ai_provider_deepseek_model'), 'deepseek-reasoner');
    });

    test('旧 v2 密文迁移直搬且幂等、旧 key 原值保留', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveApiKeyFor('deepseek', 'sk-migrate-v2-123456');
      final seed = await SharedPreferences.getInstance();
      final encKey = seed.getString('ai_deepseek_enc_key')!;
      final cipher = seed.getString('ai_provider_deepseek_api_key')!;
      SharedPreferences.setMockInitialValues({
        'ai_deepseek_enc_key': encKey,
        'ai_deepseek_api_key': cipher,
        'ai_deepseek_model': 'deepseek-reasoner',
        'ai_deepseek_enabled': true,
        'ai_deepseek_timeout': 45,
      });
      await AiConfigService.ensureMigrated();
      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ai_provider_deepseek_api_key'), cipher);
      expect(prefs.getString('ai_provider_deepseek_model'), 'deepseek-reasoner');
      expect(prefs.getBool('ai_enabled'), true);
      expect(prefs.getInt('ai_timeout'), 45);
      expect(prefs.getString('ai_active_provider'), 'deepseek');
      expect(prefs.getBool('ai_config_migrated'), true);
      expect(prefs.getString('ai_deepseek_api_key'), cipher);
      expect(await AiConfigService.getApiKey(), 'sk-migrate-v2-123456');
      await AiConfigService.ensureMigrated();
      prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ai_provider_deepseek_api_key'), cipher);
      expect(prefs.getBool('ai_config_migrated'), true);
      expect(await AiConfigService.getApiKey(), 'sk-migrate-v2-123456');
    });

    test('旧 v1 混淆密文迁移重加密为 v2', () async {
      SharedPreferences.setMockInitialValues({
        'ai_deepseek_api_key': buildLegacyV1('sk-migrate-v1-123456'),
      });
      await AiConfigService.ensureMigrated();
      final prefs = await SharedPreferences.getInstance();
      final migrated = prefs.getString('ai_provider_deepseek_api_key');
      expect(migrated, isNotNull);
      expect(migrated!.startsWith('v2:'), true);
      expect(await AiConfigService.getApiKey(), 'sk-migrate-v1-123456');
      expect(prefs.getBool('ai_config_migrated'), true);
    });

    test('旧 Key 解密失败降级：Key 留空其余照常迁移', () async {
      SharedPreferences.setMockInitialValues({
        'ai_deepseek_api_key': 'v2:AAAA:BBBB',
        'ai_deepseek_model': 'deepseek-reasoner',
        'ai_deepseek_enabled': true,
        'ai_deepseek_timeout': 50,
      });
      await AiConfigService.ensureMigrated();
      final prefs = await SharedPreferences.getInstance();
      expect(await AiConfigService.getApiKeyFor('deepseek'), isNull);
      expect(
          prefs.getString('ai_provider_deepseek_model'), 'deepseek-reasoner');
      expect(prefs.getBool('ai_enabled'), true);
      expect(prefs.getInt('ai_timeout'), 50);
      expect(prefs.getString('ai_active_provider'), 'deepseek');
    });

    test('全新安装无旧数据：迁移置位且均为默认值', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.ensureMigrated();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('ai_config_migrated'), true);
      expect(await AiConfigService.getApiKeyFor('deepseek'), isNull);
      expect(await AiConfigService.getModel(), 'deepseek-chat');
      expect(await AiConfigService.getEnabled(), false);
      expect(await AiConfigService.getTimeout(), 30);
      expect(await AiConfigService.getActiveProviderId(), 'deepseek');
    });

    test('读路径双读回退：无标记时旧值自动迁移新 key', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveApiKeyFor('deepseek', 'sk-lazy-123456789');
      final seed = await SharedPreferences.getInstance();
      final encKey = seed.getString('ai_deepseek_enc_key')!;
      final cipher = seed.getString('ai_provider_deepseek_api_key')!;
      SharedPreferences.setMockInitialValues({
        'ai_deepseek_enc_key': encKey,
        'ai_deepseek_api_key': cipher,
        'ai_deepseek_model': 'deepseek-reasoner',
      });
      expect(await AiConfigService.getApiKey(), 'sk-lazy-123456789');
      expect(await AiConfigService.getModel(), 'deepseek-reasoner');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ai_provider_deepseek_api_key'), cipher);
      expect(
          prefs.getString('ai_provider_deepseek_model'), 'deepseek-reasoner');
    });

    test('enabled/timeout 全局新 key 双读回退旧 key 且旧值不被改写', () async {
      SharedPreferences.setMockInitialValues({
        'ai_deepseek_enabled': true,
        'ai_deepseek_timeout': 55,
      });
      expect(await AiConfigService.getEnabled(), true);
      expect(await AiConfigService.getTimeout(), 55);
      await AiConfigService.saveEnabled(false);
      await AiConfigService.saveTimeout(20);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('ai_enabled'), false);
      expect(prefs.getInt('ai_timeout'), 20);
      expect(prefs.getBool('ai_deepseek_enabled'), true);
      expect(prefs.getInt('ai_deepseek_timeout'), 55);
    });

    test('timeout 钳制规则不变（10-60）', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveTimeout(5);
      expect(await AiConfigService.getTimeout(), 10);
      await AiConfigService.saveTimeout(100);
      expect(await AiConfigService.getTimeout(), 60);
    });

    test('clearAllApiKeys 清除三提供商与旧 key', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveApiKeyFor('deepseek', 'ds-key-12345678');
      await AiConfigService.saveApiKeyFor('zhipu', 'zp-key-12345678');
      await AiConfigService.saveApiKeyFor('agnes', 'ag-key-12345678');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('ai_deepseek_api_key', 'legacy-cipher');
      await AiConfigService.clearAllApiKeys();
      expect(await AiConfigService.getApiKeyFor('deepseek'), isNull);
      expect(await AiConfigService.getApiKeyFor('zhipu'), isNull);
      expect(await AiConfigService.getApiKeyFor('agnes'), isNull);
      expect(prefs.getString('ai_provider_deepseek_api_key'), isNull);
      expect(prefs.getString('ai_provider_zhipu_api_key'), isNull);
      expect(prefs.getString('ai_provider_agnes_api_key'), isNull);
      expect(prefs.getString('ai_deepseek_api_key'), isNull);
    });

    test('clearApiKeyFor 清除后双读不复活', () async {
      SharedPreferences.setMockInitialValues({});
      await AiConfigService.saveApiKeyFor('deepseek', 'ds-key-12345678');
      final prefs = await SharedPreferences.getInstance();
      final encKey = prefs.getString('ai_deepseek_enc_key')!;
      final cipher = prefs.getString('ai_provider_deepseek_api_key')!;
      SharedPreferences.setMockInitialValues({
        'ai_deepseek_enc_key': encKey,
        'ai_deepseek_api_key': cipher,
      });
      expect(await AiConfigService.getApiKeyFor('deepseek'), 'ds-key-12345678');
      await AiConfigService.clearApiKeyFor('deepseek');
      expect(await AiConfigService.getApiKeyFor('deepseek'), isNull);
    });

    test('maskApiKey 掩码规则不变（前3后2）', () {
      expect(AiConfigService.maskApiKey('abcdefghijklmnop'), 'abc***********op');
      expect(AiConfigService.maskApiKey('12345678'), '********');
      expect(AiConfigService.maskApiKey('sk-1234567890'), 'sk-********90');
      expect(AiConfigService.maskApiKey(''), '');
    });
  });
}