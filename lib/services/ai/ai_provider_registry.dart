class AiPresetModel {
  final String modelId;
  final String label;
  final bool isFree;

  const AiPresetModel({
    required this.modelId,
    required this.label,
    this.isFree = false,
  });
}

class AiProviderConfig {
  final String providerId;
  final String displayName;
  final String shortName;
  final String endpoint;
  final String defaultModel;
  final List<AiPresetModel> presetModels;
  final String keyGuide;
  final String? freeNote;

  const AiProviderConfig({
    required this.providerId,
    required this.displayName,
    required this.shortName,
    required this.endpoint,
    required this.defaultModel,
    required this.presetModels,
    required this.keyGuide,
    this.freeNote,
  });
}

class AiProviderRegistry {
  static const String defaultProviderId = 'deepseek';

  static const AiProviderConfig deepseek = AiProviderConfig(
    providerId: 'deepseek',
    displayName: 'DeepSeek',
    shortName: 'DeepSeek',
    endpoint: 'https://api.deepseek.com/chat/completions',
    defaultModel: 'deepseek-chat',
    presetModels: [
      AiPresetModel(modelId: 'deepseek-chat', label: 'DeepSeek-Chat'),
    ],
    keyGuide: '在 deepseek.com 获取API Key',
  );

  static const AiProviderConfig zhipu = AiProviderConfig(
    providerId: 'zhipu',
    displayName: '智谱（Zhipu）',
    shortName: '智谱',
    endpoint: 'https://open.bigmodel.cn/api/paas/v4/chat/completions',
    defaultModel: 'glm-4.7-flash',
    presetModels: [
      AiPresetModel(
        modelId: 'glm-4.7-flash',
        label: 'GLM-4.7-Flash（免费）',
        isFree: true,
      ),
      AiPresetModel(
        modelId: 'glm-4.5-flash',
        label: 'GLM-4.5-Flash（免费）',
        isFree: true,
      ),
      AiPresetModel(
        modelId: 'glm-4-flash-250414',
        label: 'GLM-4-Flash-250414（免费）',
        isFree: true,
      ),
    ],
    keyGuide: '在 bigmodel.cn 获取API Key',
    freeNote: '免费模型',
  );

  static const AiProviderConfig agnes = AiProviderConfig(
    providerId: 'agnes',
    displayName: 'Agnes AI',
    shortName: 'Agnes',
    endpoint: 'https://api.agnes-ai.cn/v1/chat/completions',
    defaultModel: 'agnes-3.0-flash',
    presetModels: [
      AiPresetModel(
        modelId: 'agnes-3.0-flash',
        label: 'Agnes-3.0-Flash（免费）',
        isFree: true,
      ),
      AiPresetModel(
        modelId: 'agnes-2.5-flash',
        label: 'Agnes-2.5-Flash（免费）',
        isFree: true,
      ),
      AiPresetModel(
        modelId: 'agnes-2.0-flash',
        label: 'Agnes-2.0-Flash（免费）',
        isFree: true,
      ),
    ],
    keyGuide: '在 platform.agnes-ai.cn 获取API Key',
    freeNote: 'Free层20RPM',
  );

  static const List<AiProviderConfig> all = [deepseek, zhipu, agnes];

  static AiProviderConfig byId(String providerId) {
    for (final config in all) {
      if (config.providerId == providerId) return config;
    }
    return deepseek;
  }

  static bool exists(String providerId) {
    return all.any((config) => config.providerId == providerId);
  }

  static String endpointOf(String providerId) => byId(providerId).endpoint;

  static bool isPresetModel(String providerId, String modelId) {
    return byId(providerId).presetModels.any((m) => m.modelId == modelId);
  }
}