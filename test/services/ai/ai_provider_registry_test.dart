import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/services/ai/ai_provider_registry.dart';

void main() {
  group('AiProviderRegistry 静态注册表', () {
    test('all 恰三条且 providerId 唯一', () {
      expect(AiProviderRegistry.all.length, 3);
      final ids = AiProviderRegistry.all.map((p) => p.providerId).toSet();
      expect(ids.length, 3);
      expect(ids.containsAll(['deepseek', 'zhipu', 'agnes']), true);
    });

    test('defaultProviderId 为 deepseek', () {
      expect(AiProviderRegistry.defaultProviderId, 'deepseek');
    });

    test('DeepSeek 提供商定义', () {
      final p = AiProviderRegistry.byId('deepseek');
      expect(p.displayName, 'DeepSeek');
      expect(p.endpoint, 'https://api.deepseek.com/chat/completions');
      expect(p.defaultModel, 'deepseek-chat');
      expect(p.keyGuide, '在 deepseek.com 获取API Key');
      expect(p.freeNote, isNull);
      expect(p.presetModels.first.modelId, p.defaultModel);
      expect(p.presetModels.first.isFree, false);
    });

    test('智谱提供商定义与免费预置模型', () {
      final p = AiProviderRegistry.byId('zhipu');
      expect(p.displayName, '智谱（Zhipu）');
      expect(p.endpoint, 'https://open.bigmodel.cn/api/paas/v4/chat/completions');
      expect(p.defaultModel, 'glm-4.7-flash');
      expect(p.keyGuide, '在 bigmodel.cn 获取API Key');
      expect(p.freeNote, '免费模型');
      expect(p.presetModels.every((m) => m.isFree), true);
      expect(
        p.presetModels.map((m) => m.modelId).toList(),
        containsAll(['glm-4.7-flash', 'glm-4.5-flash', 'glm-4-flash-250414']),
      );
      expect(p.presetModels.first.modelId, p.defaultModel);
    });

    test('Agnes 提供商定义（默认 agnes-3.0-flash 实测修订）', () {
      final p = AiProviderRegistry.byId('agnes');
      expect(p.displayName, 'Agnes AI');
      expect(p.endpoint, 'https://api.agnes-ai.cn/v1/chat/completions');
      expect(p.defaultModel, 'agnes-3.0-flash');
      expect(p.keyGuide, '在 platform.agnes-ai.cn 获取API Key');
      expect(p.freeNote, 'Free层20RPM');
      expect(
        p.presetModels.map((m) => m.modelId).toList(),
        containsAll(['agnes-3.0-flash', 'agnes-2.5-flash', 'agnes-2.0-flash']),
      );
      expect(p.presetModels.first.modelId, p.defaultModel);
    });

    test('三端点均 HTTPS 且互不相同', () {
      for (final p in AiProviderRegistry.all) {
        expect(p.endpoint.startsWith('https://'), true, reason: p.providerId);
      }
      final endpoints = AiProviderRegistry.all.map((p) => p.endpoint).toSet();
      expect(endpoints.length, 3);
    });

    test('短名用于设置页分段标签', () {
      expect(AiProviderRegistry.deepseek.shortName, 'DeepSeek');
      expect(AiProviderRegistry.zhipu.shortName, '智谱');
      expect(AiProviderRegistry.agnes.shortName, 'Agnes');
    });

    test('byId 未知 id 回退 deepseek 不抛异常', () {
      final p = AiProviderRegistry.byId('unknown-id');
      expect(p.providerId, 'deepseek');
      expect(p.defaultModel, 'deepseek-chat');
      expect(AiProviderRegistry.byId(''), same(AiProviderRegistry.deepseek));

    });

    test('endpointOf 正常解析与未知 id 回退', () {
      expect(
        AiProviderRegistry.endpointOf('zhipu'),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      expect(
        AiProviderRegistry.endpointOf('agnes'),
        'https://api.agnes-ai.cn/v1/chat/completions',
      );
      expect(
        AiProviderRegistry.endpointOf('bad'),
        'https://api.deepseek.com/chat/completions',
      );
    });

    test('exists 边界', () {
      expect(AiProviderRegistry.exists('deepseek'), true);
      expect(AiProviderRegistry.exists('zhipu'), true);
      expect(AiProviderRegistry.exists('agnes'), true);
      expect(AiProviderRegistry.exists('siliconflow'), false);
      expect(AiProviderRegistry.exists(''), false);
    });

    test('isPresetModel 边界', () {
      expect(AiProviderRegistry.isPresetModel('zhipu', 'glm-4.7-flash'), true);
      expect(AiProviderRegistry.isPresetModel('zhipu', 'glm-4.5-flash'), true);
      expect(AiProviderRegistry.isPresetModel('zhipu', 'deepseek-chat'), false);
      expect(AiProviderRegistry.isPresetModel('agnes', 'agnes-3.0-flash'), true);
      expect(AiProviderRegistry.isPresetModel('agnes', 'agnes-2.5-flash'), true);
      expect(AiProviderRegistry.isPresetModel('deepseek', 'deepseek-chat'), true);
      expect(AiProviderRegistry.isPresetModel('deepseek', 'glm-4.7-flash'), false);
      expect(AiProviderRegistry.isPresetModel('bad-id', 'deepseek-chat'), true);
    });
  });
}