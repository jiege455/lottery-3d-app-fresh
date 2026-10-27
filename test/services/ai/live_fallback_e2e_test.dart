import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/services/ai/ai_config_service.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_coordinator.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_models.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_service.dart';

void main() {
  final zhipuKey = Platform.environment['LIVE_ZHIPU_KEY'];
  final zhipuModel =
      Platform.environment['LIVE_ZHIPU_MODEL'] ?? 'glm-4.7-flash';
  final agnesKey = Platform.environment['LIVE_AGNES_KEY'];
  const testInput = '直选358 50注，组三112 5倍';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AiRecognizeService.testClient = null;
  });

  tearDown(() {
    AiRecognizeService.testClient = null;
  });

  test('E2E-1 智谱主选真实识别（coordinator全链路）', () async {
    if (zhipuKey == null) {
      markTestSkipped('未设置 LIVE_ZHIPU_KEY');
      return;
    }
    await AiConfigService.saveApiKeyFor('zhipu', zhipuKey);
    await AiConfigService.saveActiveProviderId('zhipu');

    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: testInput,
      apiKey: zhipuKey,
      model: zhipuModel,
      trigger: AiTriggerType.manual,
    );

    expect(items, hasLength(2));
    expect(items[0].number, '358');
    expect(items[0].playType, 'single');
    expect(items[0].multiplier, 50.0);
    expect(items[1].number, '112');
    expect(items[1].playType, 'group3');
    expect(coordinator.state, AiRecognizeState.success);
    expect(coordinator.lastFallbackHappened, isFalse);
    expect(coordinator.lastRecognizeProviderId, 'zhipu');
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'zhipu');
    expect(lastUsed.fallbackHappened, isFalse);
    expect(await AiConfigService.getActiveProviderId(), 'zhipu');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('E2E-2 Agnes主选真实识别（coordinator全链路）', () async {
    if (agnesKey == null) {
      markTestSkipped('未设置 LIVE_AGNES_KEY');
      return;
    }
    await AiConfigService.saveApiKeyFor('agnes', agnesKey);
    await AiConfigService.saveActiveProviderId('agnes');

    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: testInput,
      apiKey: agnesKey,
      model: 'agnes-3.0-flash',
      trigger: AiTriggerType.manual,
    );

    expect(items, hasLength(2));
    expect(items[0].number, '358');
    expect(items[0].playType, 'single');
    expect(items[0].multiplier, 50.0);
    expect(items[1].number, '112');
    expect(items[1].playType, 'group3');
    expect(coordinator.lastFallbackHappened, isFalse);
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'agnes');
    expect(lastUsed.fallbackHappened, isFalse);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('E2E-3 真实401兜底：主选Key无效自动切Agnes成功', () async {
    if (agnesKey == null) {
      markTestSkipped('未设置 LIVE_AGNES_KEY');
      return;
    }
    await AiConfigService.saveApiKeyFor('deepseek', 'sk-invalid-primary-key');
    await AiConfigService.saveApiKeyFor('agnes', agnesKey);
    await AiConfigService.saveActiveProviderId('deepseek');

    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: testInput,
      apiKey: 'sk-invalid-primary-key',
      trigger: AiTriggerType.manual,
    );

    expect(items, hasLength(2), reason: '主选401应兜底至Agnes并识别成功');
    expect(items[0].number, '358');
    expect(items[0].multiplier, 50.0);
    expect(coordinator.lastFallbackHappened, isTrue);
    expect(coordinator.lastRecognizeProviderId, 'agnes');
    expect(coordinator.lastFilterInfo, contains('已切换至'));
    expect(await AiConfigService.getActiveProviderId(), 'deepseek',
        reason: 'Q4: 兜底不持久改变主选');
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'agnes');
    expect(lastUsed.primaryProviderId, 'deepseek');
    expect(lastUsed.fallbackHappened, isTrue);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('E2E-4 真实链路耗尽：全部Key无效按主选authFailed报错', () async {
    await AiConfigService.saveApiKeyFor('deepseek', 'sk-invalid-primary-key');
    await AiConfigService.saveApiKeyFor('zhipu', 'zhipu-invalid-key');
    await AiConfigService.saveApiKeyFor('agnes', 'sk-invalid-agnes-key');
    await AiConfigService.saveActiveProviderId('deepseek');

    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: testInput,
      apiKey: 'sk-invalid-primary-key',
      trigger: AiTriggerType.manual,
    );

    expect(items, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.authFailed,
        reason: 'Q5: 链耗尽按主选(链首)错误类别返回');
    expect(coordinator.lastErrorMsg, 'API Key无效，请在设置中检查配置');
    expect(coordinator.lastRecognizeProviderId, 'agnes');
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'agnes');
    expect(lastUsed.primaryProviderId, 'deepseek');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('E2E-5 主选被禁用：链首自动用Agnes真实识别', () async {
    if (agnesKey == null) {
      markTestSkipped('未设置 LIVE_AGNES_KEY');
      return;
    }
    await AiConfigService.saveApiKeyFor('deepseek', 'sk-whatever');
    await AiConfigService.saveApiKeyFor('agnes', agnesKey);
    await AiConfigService.saveActiveProviderId('deepseek');
    await AiConfigService.saveProviderEnabledFor('deepseek', false);

    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: testInput,
      apiKey: 'sk-whatever',
      trigger: AiTriggerType.manual,
    );

    expect(items, hasLength(2), reason: '主选被禁用应由第一个可用家Agnes完成识别');
    expect(coordinator.lastRecognizeProviderId, 'agnes');
    expect(coordinator.lastFallbackHappened, isTrue);
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'agnes');
    expect(lastUsed.primaryProviderId, 'deepseek');
  }, timeout: const Timeout(Duration(minutes: 3)));
}