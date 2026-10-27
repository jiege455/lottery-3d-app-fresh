import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/services/ai/ai_config_service.dart';
import 'package:lottery_3d_app/services/ai/ai_provider_registry.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('per-provider 开关缺省语义', () {
    test('无键时三家全部返回 true（存量升级零动作）', () async {
      for (final config in AiProviderRegistry.all) {
        expect(await AiConfigService.getProviderEnabledFor(config.providerId), isTrue);
      }
    });

    test('读取异常回退 true（不误伤可用提供商）', () async {
      SharedPreferences.setMockInitialValues({
        'ai_provider_deepseek_enabled': 'oops',
      });
      expect(await AiConfigService.getProviderEnabledFor('deepseek'), isTrue);
      expect(await AiConfigService.getProviderEnabledFor('zhipu'), isTrue);
    });
  });

  group('per-provider 开关读写与隔离', () {
    test('写 false 后读回 false 且其他家不受影响', () async {
      await AiConfigService.saveProviderEnabledFor('deepseek', false);
      expect(await AiConfigService.getProviderEnabledFor('deepseek'), isFalse);
      expect(await AiConfigService.getProviderEnabledFor('zhipu'), isTrue);
      expect(await AiConfigService.getProviderEnabledFor('agnes'), isTrue);
    });

    test('resetAllProviderEnabled 后回到缺省 true（键被 remove）', () async {
      await AiConfigService.saveProviderEnabledFor('deepseek', false);
      await AiConfigService.saveProviderEnabledFor('zhipu', false);
      await AiConfigService.resetAllProviderEnabled();
      for (final config in AiProviderRegistry.all) {
        expect(await AiConfigService.getProviderEnabledFor(config.providerId), isTrue);
      }
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('ai_provider_deepseek_enabled'), isNull);
      expect(prefs.getBool('ai_provider_zhipu_enabled'), isNull);
    });

    test('禁用不清配置：Key 与模型原样保留', () async {
      await AiConfigService.saveApiKeyFor('deepseek', 'test-ds-key');
      await AiConfigService.saveModelFor('deepseek', 'deepseek-chat');
      await AiConfigService.saveProviderEnabledFor('deepseek', false);
      expect(await AiConfigService.getApiKeyFor('deepseek'), 'test-ds-key');
      expect(await AiConfigService.getModelFor('deepseek'), 'deepseek-chat');
    });
  });

  group('上次识别记录', () {
    test('saveLastUsedProvider 后 getLastUsedProvider 三元组正确', () async {
      await AiConfigService.saveLastUsedProvider(
          providerId: 'zhipu', primaryProviderId: 'deepseek');
      final info = await AiConfigService.getLastUsedProvider();
      expect(info, isNotNull);
      expect(info!.providerId, 'zhipu');
      expect(info.primaryProviderId, 'deepseek');
      expect(info.happenedAt.difference(DateTime.now()).inMinutes.abs(), lessThan(1));
      expect(info.fallbackHappened, isTrue);
    });

    test('providerId 与 primary 相等时 fallbackHappened 为 false', () async {
      await AiConfigService.saveLastUsedProvider(
          providerId: 'deepseek', primaryProviderId: 'deepseek');
      final info = await AiConfigService.getLastUsedProvider();
      expect(info!.fallbackHappened, isFalse);
    });

    test('任一键缺失返回 null', () async {
      await AiConfigService.saveLastUsedProvider(
          providerId: 'zhipu', primaryProviderId: 'deepseek');
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('ai_last_used_at');
      expect(await AiConfigService.getLastUsedProvider(), isNull);
    });

    test('clearLastUsedProvider 后返回 null', () async {
      await AiConfigService.saveLastUsedProvider(
          providerId: 'zhipu', primaryProviderId: 'deepseek');
      await AiConfigService.clearLastUsedProvider();
      expect(await AiConfigService.getLastUsedProvider(), isNull);
    });
  });
}