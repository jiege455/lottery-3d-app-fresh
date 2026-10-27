import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/providers/ai_config_provider.dart';
import 'package:lottery_3d_app/services/ai/ai_config_service.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_coordinator.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_models.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_service.dart';

const _validContent =
    '{"items":[{"number":"358","playTypeCode":"single","playTypeName":"直选","multiplier":1,"lotteryType":1,"confidence":0.95}]}';

http.Response _okResponse() => http.Response.bytes(
      utf8.encode(jsonEncode({
        'choices': [
          {'message': {'content': _validContent}}
        ]
      })),
      200,
    );

http.Response _rateLimited() => http.Response('rate limited', 429);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AiRecognizeService.testClient = null;
  });

  tearDown(() {
    AiRecognizeService.testClient = null;
  });

  Future<AiConfigProvider> buildLoadedProvider() async {
    final provider = AiConfigProvider();
    await provider.loadConfig();
    return provider;
  }

  test('禁用主选顺延：activeProviderId变为下一可用家并持久化', () async {
    await AiConfigService.saveApiKeyFor('deepseek', 'test-ds-key');
    await AiConfigService.saveApiKeyFor('zhipu', 'test-zhipu-key');
    final provider = await buildLoadedProvider();
    expect(provider.activeProviderId, 'deepseek');

    await provider.setProviderEnabled('deepseek', false);

    expect(provider.activeProviderId, 'zhipu');
    expect(await AiConfigService.getActiveProviderId(), 'zhipu');
    expect(provider.hasApiKeyFor('zhipu'), isTrue);
    expect(provider.enabledFor('zhipu'), isTrue);
    expect(provider.hasApiKeyFor('deepseek'), isTrue);
    expect(await AiConfigService.getApiKeyFor('deepseek'), 'test-ds-key');
  });

  test('顺延顺序：主选zhipu禁用顺延至deepseek（注册表序优先于agnes）', () async {
    await AiConfigService.saveApiKeyFor('deepseek', 'test-ds-key');
    await AiConfigService.saveApiKeyFor('zhipu', 'test-zhipu-key');
    await AiConfigService.saveApiKeyFor('agnes', 'test-agnes-key');
    await AiConfigService.saveActiveProviderId('zhipu');
    final provider = await buildLoadedProvider();

    await provider.setProviderEnabled('zhipu', false);

    expect(provider.activeProviderId, 'deepseek');
  });

  test('全不可用特态：主选标记保留，识别零请求返回serviceUnavailable', () async {
    await AiConfigService.saveApiKeyFor('deepseek', 'test-ds-key');
    await AiConfigService.saveApiKeyFor('zhipu', 'test-zhipu-key');
    final provider = await buildLoadedProvider();
    await provider.setProviderEnabled('deepseek', false);
    expect(provider.activeProviderId, 'zhipu');
    await provider.setProviderEnabled('zhipu', false);

    expect(provider.activeProviderId, 'zhipu');
    expect(provider.hasAnyAvailableProvider, isFalse);

    var requestCount = 0;
    AiRecognizeService.testClient = MockClient((request) async {
      requestCount++;
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, isEmpty);
    expect(requestCount, 0);
    expect(coordinator.lastErrorType, AiErrorType.serviceUnavailable);
  });

  test('设为主选合法性：未配Key返回false且主选不变', () async {
    await AiConfigService.saveApiKeyFor('deepseek', 'test-ds-key');
    final provider = await buildLoadedProvider();

    final ok = await provider.setPrimaryProvider('agnes');

    expect(ok, isFalse);
    expect(provider.activeProviderId, 'deepseek');
    expect(await AiConfigService.getActiveProviderId(), 'deepseek');
  });

  test('禁用后重新启用：原Key与模型直接生效', () async {
    await AiConfigService.saveApiKeyFor('zhipu', 'test-zhipu-key');
    await AiConfigService.saveModelFor('zhipu', 'glm-4.5-flash');
    final provider = await buildLoadedProvider();
    await provider.setProviderEnabled('zhipu', false);
    expect(provider.enabledFor('zhipu'), isFalse);

    await provider.setProviderEnabled('zhipu', true);

    expect(provider.enabledFor('zhipu'), isTrue);
    expect(provider.hasApiKeyFor('zhipu'), isTrue);
    expect(provider.maskedApiKeyFor('zhipu'), isNotEmpty);
    expect(provider.modelFor('zhipu'), 'glm-4.5-flash');
  });

  test('清除配置复位：开关全true、主选deepseek、上次识别记录清除', () async {
    await AiConfigService.saveApiKeyFor('deepseek', 'test-ds-key');
    await AiConfigService.saveApiKeyFor('zhipu', 'test-zhipu-key');
    await AiConfigService.saveProviderEnabledFor('zhipu', false);
    await AiConfigService.saveLastUsedProvider(
        providerId: 'zhipu', primaryProviderId: 'deepseek');
    await AiConfigService.saveActiveProviderId('zhipu');
    final provider = await buildLoadedProvider();

    await provider.clearConfig();

    expect(provider.enabledFor('deepseek'), isTrue);
    expect(provider.enabledFor('zhipu'), isTrue);
    expect(provider.enabledFor('agnes'), isTrue);
    expect(provider.activeProviderId, 'deepseek');
    expect(provider.hasApiKeyFor('deepseek'), isFalse);
    expect(provider.hasApiKeyFor('zhipu'), isFalse);
    expect(provider.isEnabled, isFalse);
    expect(await AiConfigService.getLastUsedProvider(), isNull);
    expect(await AiConfigService.getActiveProviderId(), 'deepseek');
  });

  test('仅一家可用回归：识别失败直接返回该家错误、无切换条目', () async {
    await AiConfigService.saveApiKeyFor('zhipu', 'test-zhipu-key');
    await AiConfigService.saveActiveProviderId('zhipu');
    final hosts = <String>[];
    AiRecognizeService.testClient = MockClient((request) async {
      hosts.add(request.url.host);
      return _rateLimited();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-zhipu-key',
      model: 'glm-4.7-flash',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.serviceUnavailable);
    expect(coordinator.lastErrorMsg, 'AI服务暂不可用，请稍后重试');
    expect(hosts, isNotEmpty);
    expect(hosts.every((h) => h == 'open.bigmodel.cn'), isTrue);
    expect(coordinator.lastRecognizeProviderId, 'zhipu');
    expect(coordinator.lastFallbackHappened, isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('两层开关语义：全局关与单家禁用独立', () async {
    await AiConfigService.saveApiKeyFor('deepseek', 'test-ds-key');
    await AiConfigService.saveApiKeyFor('zhipu', 'test-zhipu-key');
    await AiConfigService.saveEnabled(true);
    final provider = await buildLoadedProvider();

    expect(provider.isEnabled, isTrue);
    await provider.setProviderEnabled('zhipu', false);
    expect(provider.isEnabled, isTrue);
    expect(provider.enabledFor('zhipu'), isFalse);
    expect(provider.enabledFor('deepseek'), isTrue);

    await provider.saveEnabled(false);
    expect(provider.isEnabled, isFalse);
    expect(provider.enabledFor('deepseek'), isTrue);
    expect(provider.enabledFor('zhipu'), isFalse);
  });
}