import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/services/ai/ai_config_service.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_coordinator.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_logger.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_models.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_service.dart';

const _dsHost = 'api.deepseek.com';
const _zhipuHost = 'open.bigmodel.cn';
const _agnesHost = 'api.agnes-ai.cn';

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
http.Response _unauthorized() => http.Response('unauthorized', 401);

class _Recorder {
  final List<String> hosts = [];
  final List<String> auths = [];
  final List<Map<String, dynamic>> bodies = [];

  int countOf(String host) => hosts.where((h) => h == host).length;

  void _record(http.Request request) {
    hosts.add(request.url.host);
    auths.add(request.headers['Authorization'] ?? '');
    try {
      bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
    } catch (_) {
      bodies.add({});
    }
  }
}

Future<void> _setupProviders({
  Map<String, String> keys = const {},
  String active = 'deepseek',
  Map<String, bool> enabled = const {},
}) async {
  for (final e in keys.entries) {
    await AiConfigService.saveApiKeyFor(e.key, e.value);
  }
  await AiConfigService.saveActiveProviderId(active);
  for (final e in enabled.entries) {
    await AiConfigService.saveProviderEnabledFor(e.key, e.value);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AiRecognizeService.testClient = null;
    AiRecognizeLogger.clear();
  });

  tearDown(() {
    AiRecognizeService.testClient = null;
  });

  Future<List<dynamic>> runRecognize(String apiKey) async {
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: apiKey,
      trigger: AiTriggerType.manual,
      model: 'deepseek-chat',
      forcePlayType: 'single',
    );
    return items;
  }

  test('兜底触发·networkTimeout：主选超时重试耗尽后切候选成功', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
      'agnes': 'test-agnes-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _dsHost) {
        throw TimeoutException('timed out');
      }
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    expect(items.first.number, '358');
    expect(recorder.hosts.first, _dsHost);
    expect(recorder.countOf(_dsHost), 4);
    expect(recorder.countOf(_zhipuHost), 1);
    expect(coordinator.lastFallbackHappened, isTrue);
    expect(coordinator.lastFilterInfo, contains('已切换至'));
    expect(coordinator.lastRecognizeProviderId, 'zhipu');
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'zhipu');
    expect(lastUsed.primaryProviderId, 'deepseek');
    expect(lastUsed.fallbackHappened, isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('兜底触发·serviceUnavailable：主选429重试耗尽后切候选', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _dsHost) return _rateLimited();
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    expect(recorder.countOf(_dsHost), 4);
    expect(recorder.countOf(_zhipuHost), 1);
    expect(coordinator.lastFallbackHappened, isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('兜底触发·authFailed：主选401不重试即切候选', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _dsHost) return _unauthorized();
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    expect(recorder.countOf(_dsHost), 1);
    expect(recorder.countOf(_zhipuHost), 1);
    expect(coordinator.lastErrorType, isNull);
    expect(coordinator.lastFallbackHappened, isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('不触发·parseFailed：仅主选1家请求，返回parseFailed语义', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'choices': [
            {'message': {'content': 'not-json-at-all'}}
          ]
        })),
        200,
      );
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.parseFailed);
    expect(recorder.hosts, hasLength(1));
    expect(recorder.hosts.first, _dsHost);
  });

  test('不触发·emptyResult：仅主选1家请求，返回emptyResult语义', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'choices': [
            {'message': {'content': '{"items":[]}'}}
          ]
        })),
        200,
      );
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.emptyResult);
    expect(recorder.hosts, hasLength(1));
    expect(recorder.hosts.first, _dsHost);
  });

  test('候选资格过滤：禁用/未配Key家零请求，链耗尽按主选报错', () async {
    await _setupProviders(
      keys: {'deepseek': 'test-ds-key'},
      enabled: {'zhipu': false},
    );
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      return _rateLimited();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.serviceUnavailable);
    expect(recorder.countOf(_dsHost), 4);
    expect(recorder.countOf(_zhipuHost), 0);
    expect(recorder.countOf(_agnesHost), 0);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('候选用自家Key/模型：zhipu兜底请求带智谱存储Key与thinking disabled', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _dsHost) return _unauthorized();
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    final zhipuIndex = recorder.hosts.indexOf(_zhipuHost);
    expect(zhipuIndex, greaterThanOrEqualTo(0));
    expect(recorder.auths[zhipuIndex], 'Bearer test-zhipu-key');
    expect(recorder.bodies[zhipuIndex]['model'], 'glm-4.7-flash');
    expect(recorder.bodies[zhipuIndex]['thinking'], {'type': 'disabled'});
    expect(recorder.bodies.first.containsKey('thinking'), isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('兜底顺序：主选agnes失败后按注册表序 deepseek→zhipu', () async {
    await _setupProviders(
      keys: {
        'deepseek': 'test-ds-key',
        'zhipu': 'test-zhipu-key',
        'agnes': 'test-agnes-key',
      },
      active: 'agnes',
    );
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _agnesHost) return _rateLimited();
      if (request.url.host == _dsHost) return _rateLimited();
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-agnes-key',
      model: 'agnes-3.0-flash',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    expect(recorder.hosts.first, _agnesHost);
    final seenOrder = <String>[];
    for (final h in recorder.hosts) {
      if (seenOrder.isEmpty || seenOrder.last != h) seenOrder.add(h);
    }
    expect(seenOrder, [_agnesHost, _dsHost, _zhipuHost]);
    expect(coordinator.lastRecognizeProviderId, 'zhipu');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('fastFail预算：主选4次完整重试、候选2次快速失败后切换', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
      'agnes': 'test-agnes-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _agnesHost) return _okResponse();
      return _rateLimited();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    expect(recorder.countOf(_dsHost), 4);
    expect(recorder.countOf(_zhipuHost), 2);
    expect(recorder.countOf(_agnesHost), 1);
    expect(coordinator.lastRecognizeProviderId, 'agnes');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('单次请求不循环：三家恒失败总请求数=4+2+2', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
      'agnes': 'test-agnes-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      return _rateLimited();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, isEmpty);
    expect(recorder.hosts, hasLength(8));
    expect(recorder.countOf(_dsHost), 4);
    expect(recorder.countOf(_zhipuHost), 2);
    expect(recorder.countOf(_agnesHost), 2);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Q5全耗尽按主选报错：主选超时则报超时，细节仅入日志', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
      'agnes': 'test-agnes-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _dsHost) {
        throw TimeoutException('timed out');
      }
      if (request.url.host == _zhipuHost) return _unauthorized();
      return _rateLimited();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.networkTimeout);
    expect(coordinator.lastErrorMsg, 'AI识别超时，请检查网络后重试');
    final logs = AiRecognizeLogger.getRecentLogs(count: 10);
    final finalEntry = logs.first;
    expect(finalEntry['fallback'], contains('deepseek[networkTimeout]'));
    expect(finalEntry['fallback'], contains('zhipu[authFailed]'));
    expect(finalEntry['fallback'], contains('agnes[serviceUnavailable]'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('链路日志：兜底场景≥2个provider标识，主选成功场景无fallback值', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    AiRecognizeService.testClient = MockClient((request) async {
      if (request.url.host == _dsHost) return _unauthorized();
      return _okResponse();
    });
    await runRecognize('test-ds-key');
    final logs = AiRecognizeLogger.getRecentLogs(count: 10);
    final providerIds = logs
        .map((e) => e['provider'])
        .whereType<String>()
        .toSet();
    expect(providerIds, containsAll(['deepseek', 'zhipu']));
    final successEntry = logs.firstWhere((e) => e['success'] == true);
    expect(successEntry['fallback'], contains('deepseek[authFailed]'));
    expect(successEntry['fallback'], contains('zhipu'));

    AiRecognizeLogger.clear();
    AiRecognizeService.testClient = MockClient((request) async {
      if (request.url.host == _dsHost) return _okResponse();
      return _okResponse();
    });
    await runRecognize('test-ds-key');
    final logs2 = AiRecognizeLogger.getRecentLogs(count: 10);
    final primarySuccess = logs2.firstWhere((e) => e['success'] == true);
    expect(primarySuccess['provider'], 'deepseek');
    expect(primarySuccess['fallback'], isNull);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('主选成功零差异：结果/状态与现状一致且候选零请求', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
      'agnes': 'test-agnes-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    expect(items.first.number, '358');
    expect(items.first.playType, 'single');
    expect(coordinator.state, AiRecognizeState.success);
    expect(coordinator.lastFilterInfo, isNull);
    expect(coordinator.lastFallbackHappened, isFalse);
    expect(coordinator.lastRecognizeProviderId, 'deepseek');
    expect(recorder.hosts, hasLength(1));
    expect(recorder.hosts.first, _dsHost);
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'deepseek');
    expect(lastUsed.fallbackHappened, isFalse);
  });

  test('Q4兜底不持久改变主选：兜底成功后主选仍为原值', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    AiRecognizeService.testClient = MockClient((request) async {
      if (request.url.host == _dsHost) return _unauthorized();
      return _okResponse();
    });
    await runRecognize('test-ds-key');
    expect(await AiConfigService.getActiveProviderId(), 'deepseek');

    AiRecognizeService.testClient = MockClient((request) async {
      if (request.url.host == _dsHost) return _unauthorized();
      return _okResponse();
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      if (request.url.host == _dsHost) return _unauthorized();
      return _okResponse();
    });
    await runRecognize('test-ds-key');
    expect(recorder.hosts.first, _dsHost);
    expect(await AiConfigService.getActiveProviderId(), 'deepseek');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('主选被禁用防御路径：链首为注册表序第一个可用家', () async {
    await _setupProviders(
      keys: {
        'zhipu': 'test-zhipu-key',
        'agnes': 'test-agnes-key',
      },
      active: 'deepseek',
      enabled: {'deepseek': false},
    );
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'single',
    );
    expect(items, hasLength(1));
    expect(recorder.hosts, hasLength(1));
    expect(recorder.hosts.first, _zhipuHost);
    expect(recorder.auths.first, 'Bearer test-zhipu-key');
    expect(coordinator.lastRecognizeProviderId, 'zhipu');
    expect(coordinator.lastFallbackHappened, isTrue);
    final lastUsed = await AiConfigService.getLastUsedProvider();
    expect(lastUsed!.providerId, 'zhipu');
    expect(lastUsed.primaryProviderId, 'deepseek');
  });

  test('全不可用特态：零网络请求并返回serviceUnavailable', () async {
    await _setupProviders(
      keys: {
        'deepseek': 'test-ds-key',
        'zhipu': 'test-zhipu-key',
      },
      enabled: {'deepseek': false, 'zhipu': false},
    );
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder._record(request);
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
    expect(recorder.hosts, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.serviceUnavailable);
  });
}