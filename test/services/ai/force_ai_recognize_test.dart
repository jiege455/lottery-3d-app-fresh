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


const _validContent =
    '{"items":[{"number":"258","playTypeCode":"shuangfei_g3","playTypeName":"双飞对子","multiplier":1,"lotteryType":1,"confidence":0.95}]}';

http.Response _okResponse() => http.Response.bytes(
      utf8.encode(jsonEncode({
        'choices': [
          {'message': {'content': _validContent}}
        ]
      })),
      200,
    );

http.Response _unauthorized() => http.Response('unauthorized', 401);

class _Recorder {
  final List<String> hosts = [];
  final List<Map<String, dynamic>> bodies = [];

  int get requestCount => hosts.length;

  void record(http.Request request) {
    hosts.add(request.url.host);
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
}) async {
  for (final e in keys.entries) {
    await AiConfigService.saveApiKeyFor(e.key, e.value);
  }
  await AiConfigService.saveActiveProviderId(active);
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

  test('FB-01 L1跳层·强制通道对L1必命中词发起网络请求', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder.record(request);
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognizeForceAi(
      input: '双飞258',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    expect(items, hasLength(1), reason: '长按跳过L1，结果来自AI响应');
    expect(items.first.number, '258');
    expect(recorder.requestCount, greaterThanOrEqualTo(1),
        reason: '「双飞258」是L1必命中词，强制通道仍发起网络请求=L1被跳过');
    expect(coordinator.state, AiRecognizeState.success);
    expect(coordinator.lastFilterInfo, isNull);
  });

  test('FB-02 点按对照·L1命中零网络请求（红线②直接断言）', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder.record(request);
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognize(
      input: '双飞258',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'auto',
    );
    expect(items, isNotEmpty);
    expect(recorder.requestCount, 0, reason: '点按路径L1命中不发起网络请求（现状零变化）');
    expect(coordinator.lastFilterInfo, '本地规则识别');
  });

  test('FB-03 L3兜底链在强制通道完整工作', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder.record(request);
      if (request.url.host == _dsHost) {
        throw TimeoutException('timed out');
      }
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognizeForceAi(
      input: '双飞258',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    expect(items, hasLength(1));
    expect(coordinator.lastFallbackHappened, isTrue);
    expect(coordinator.lastRecognizeProviderId, 'zhipu');
    expect(coordinator.lastFilterInfo, contains('已切换至'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('FB-04 失败不学习·错误语义与点按L3失败一致', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder.record(request);
      return _unauthorized();
    });
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognizeForceAi(
      input: '双飞258',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    expect(items, isEmpty);
    expect(coordinator.state, AiRecognizeState.failed);
    expect(coordinator.lastErrorType, AiErrorType.authFailed);
    expect(coordinator.lastErrorMsg, 'API Key无效，请在设置中检查配置',
        reason: '错误语义与点按L3失败形态一致');
  });

  test('FB-05 busy双向互斥：点按进行中长按被拦，反向亦然', () async {
    await _setupProviders(keys: {
      'deepseek': 'test-ds-key',
      'zhipu': 'test-zhipu-key',
    });
    final completer = Completer<http.Response>();
    AiRecognizeService.testClient = MockClient((request) async {
      return completer.future;
    });
    final coordinator = AiRecognizeCoordinator();

    final tapFirst = coordinator.recognize(
      input: '组三112 5倍',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'auto',
    );
    final forceDuringTap = await coordinator.recognizeForceAi(
      input: '组三112 5倍',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    expect(forceDuringTap, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.busy);
    completer.complete(_okResponse());
    await tapFirst;

    AiRecognizeLogger.clear();
    final forceFirst = coordinator.recognizeForceAi(
      input: '组三112 5倍',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    final tapDuringForce = await coordinator.recognize(
      input: '组三112 5倍',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'auto',
    );
    expect(tapDuringForce, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.busy);
    await forceFirst;
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('FB-06 空输入镜像拦截', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final coordinator = AiRecognizeCoordinator();
    final items = await coordinator.recognizeForceAi(
      input: '   ',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    expect(items, isEmpty);
    expect(coordinator.lastErrorType, AiErrorType.emptyResult);
  });

  test('FB-07 forcePlayType并存：强制通道照传玩法约束', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    final recorder = _Recorder();
    AiRecognizeService.testClient = MockClient((request) async {
      recorder.record(request);
      return _okResponse();
    });
    final coordinator = AiRecognizeCoordinator();
    await coordinator.recognizeForceAi(
      input: '组三112 5倍',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'single',
    );
    expect(recorder.requestCount, 1);
    expect(recorder.bodies.first['messages'], isNotNull);
    final systemPrompt =
        (recorder.bodies.first['messages'] as List).first['content'] as String;
    expect(systemPrompt.contains('single'), isTrue,
        reason: 'forcePlayType=single时请求体应含玩法约束（与点按非auto路径同构）');
  });

  test('FB-08 日志通道辨识：trigger=manualForce', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final coordinator = AiRecognizeCoordinator();
    await coordinator.recognizeForceAi(
      input: '双飞258',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    final logs = AiRecognizeLogger.getRecentLogs(count: 5);
    expect(logs, isNotEmpty);
    expect(logs.first['trigger'], 'manualForce');
    expect(logs.first['success'], isTrue);
  });

  // FB-09 拆分说明：force 通道成功后的 fire-and-forget 学习写入与 tap 通道的
  // L2 count 在测试环境（sqflite databaseFactory 未初始化）下存在 DatabaseHelper
  // _initCompleter 竞态（等待者永挂）；真实 App DB 正常初始化无此时序。故双通
  // 道各用独立 test + 文件级共享容器完成行为一致性对照。
  final tapResults = <String, List<Map<String, dynamic>>>{};

  test('FB-09a 点按通道L3行为基线采集', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final cTap = AiRecognizeCoordinator();
    final tapItems = await cTap.recognize(
      input: '来个特别的号码组合',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      forcePlayType: 'auto',
    );
    expect(tapItems, isNotEmpty);
    expect(cTap.state, AiRecognizeState.success);
    tapResults['tap'] = [
      for (final i in tapItems)
        {'number': i.number, 'playType': i.playType, 'count': cTap.lastResultCount},
    ];
  });

  test('FB-09b 强制通道行为与点按完全一致', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final cForce = AiRecognizeCoordinator();
    final forceItems = await cForce.recognizeForceAi(
      input: '来个特别的号码组合',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
      forcePlayType: 'auto',
    );
    expect(forceItems, isNotEmpty);
    final tap = tapResults['tap'];
    expect(tap, isNotNull, reason: 'FB-09a 先行采集基线');
    expect(forceItems.length, tap!.length, reason: '两通道条目数一致');
    expect(cForce.lastResultCount, tap.first['count']);
    expect(cForce.state, AiRecognizeState.success);
    expect(forceItems.first.number, tap.first['number']);
    expect(forceItems.first.playType, tap.first['playType']);
  });

  test('FB-10a 签名兼容冒烟：recognize仅必参调用', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final coordinator = AiRecognizeCoordinator();
    final only = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
    );
    expect(only, isNotEmpty, reason: '仅必参调用（默认model/timeout/lotteryType生效）');
  });

  test('FB-10b 签名兼容冒烟：recognize全参调用', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final coordinator = AiRecognizeCoordinator();
    final full = await coordinator.recognize(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manual,
      model: 'deepseek-chat',
      forcePlayType: null,
      timeoutSeconds: 30,
      lotteryType: 1,
    );
    expect(full, isNotEmpty, reason: '全参调用默认值未破坏');
  });

  test('FB-10c 签名兼容冒烟：recognizeForceAi仅必参调用', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final coordinator = AiRecognizeCoordinator();
    final force = await coordinator.recognizeForceAi(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
    );
    expect(force, isNotEmpty, reason: '镜像入口仅必参调用可用');
  });

  test('FB-10b 签名兼容冒烟：recognizeForceAi仅必参调用', () async {
    await _setupProviders(keys: {'deepseek': 'test-ds-key'});
    AiRecognizeService.testClient = MockClient((request) async => _okResponse());
    final coordinator = AiRecognizeCoordinator();
    final force = await coordinator.recognizeForceAi(
      input: '直选358',
      apiKey: 'test-ds-key',
      trigger: AiTriggerType.manualForce,
    );
    expect(force, isNotEmpty, reason: '镜像入口仅必参调用可用');
  });
}