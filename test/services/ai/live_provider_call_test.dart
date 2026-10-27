import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_service.dart';
import 'package:lottery_3d_app/services/ai/ai_provider_registry.dart';

void main() {
  final zhipuKey = Platform.environment['LIVE_ZHIPU_KEY'];
  final agnesKey = Platform.environment['LIVE_AGNES_KEY'];
  const testInput = '直选358 50注，组三112 5倍';

  test('智谱 glm-4.7-flash 真实识别（thinking disabled + response_format）', () async {
    if (zhipuKey == null) {
      markTestSkipped('未设置 LIVE_ZHIPU_KEY');
      return;
    }
    final sw = Stopwatch()..start();
    final resp = await AiRecognizeService.recognize(
      input: testInput,
      apiKey: zhipuKey,
      model: 'glm-4.7-flash',
      providerId: 'zhipu',
      timeoutSeconds: 45,
    );
    sw.stop();
    print('ZHIPU rawText (${sw.elapsedMilliseconds}ms): ${resp.rawText}');
    for (final i in resp.items) {
      print('ZHIPU item: number=${i.number} code=${i.playTypeCode} name=${i.playTypeName} mult=${i.multiplier} type=${i.lotteryType}');
    }
    expect(resp.rawText, isNotEmpty, reason: 'content为空说明thinking未禁用或max_tokens被reasoning耗尽');
    expect(resp.items, hasLength(2));
    expect(resp.items[0].number, '358');
    expect(resp.items[0].playTypeCode, 'single');
    expect(resp.items[0].playTypeName, '直选');
    expect(resp.items[0].multiplier, 50.0);
    expect(resp.items[1].number, '112');
    expect(resp.items[1].playTypeCode, 'group3');
    expect(resp.items[1].playTypeName, '组三');
    expect(resp.items[1].multiplier, 5.0);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('智谱 testConnection（429限流时也应视为连接成功）', () async {
    if (zhipuKey == null) {
      markTestSkipped('未设置 LIVE_ZHIPU_KEY');
      return;
    }
    final ok = await AiRecognizeService.testConnection(
      apiKey: zhipuKey,
      model: 'glm-4.7-flash',
      providerId: 'zhipu',
      timeoutSeconds: 15,
    );
    print('ZHIPU testConnection: $ok');
    expect(ok, isTrue, reason: '401/403才应失败；429为服务繁忙Key有效');
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('Agnes agnes-3.0-flash 真实识别（UTF-8解码修复）', () async {
    if (agnesKey == null) {
      markTestSkipped('未设置 LIVE_AGNES_KEY');
      return;
    }
    final sw = Stopwatch()..start();
    final resp = await AiRecognizeService.recognize(
      input: testInput,
      apiKey: agnesKey,
      model: 'agnes-3.0-flash',
      providerId: 'agnes',
      timeoutSeconds: 45,
    );
    sw.stop();
    print('AGNES rawText (${sw.elapsedMilliseconds}ms): ${resp.rawText}');
    for (final i in resp.items) {
      print('AGNES item: number=${i.number} code=${i.playTypeCode} name=${i.playTypeName} mult=${i.multiplier} type=${i.lotteryType}');
    }
    expect(resp.rawText, isNotEmpty);
    expect(resp.items, hasLength(2));
    expect(resp.items[0].number, '358');
    expect(resp.items[0].playTypeCode, 'single');
    expect(resp.items[0].playTypeName, '直选', reason: '乱码说明latin1解码bug未修复');
    expect(resp.items[0].multiplier, 50.0);
    expect(resp.items[1].number, '112');
    expect(resp.items[1].playTypeCode, 'group3');
    expect(resp.items[1].playTypeName, '组三');
    expect(resp.items[1].multiplier, 5.0);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Agnes testConnection', () async {
    if (agnesKey == null) {
      markTestSkipped('未设置 LIVE_AGNES_KEY');
      return;
    }
    final ok = await AiRecognizeService.testConnection(
      apiKey: agnesKey,
      model: 'agnes-3.0-flash',
      providerId: 'agnes',
      timeoutSeconds: 15,
    );
    print('AGNES testConnection: $ok');
    expect(ok, isTrue);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('注册表端点与模型一致性', () {
    for (final p in AiProviderRegistry.all) {
      print('registry: ${p.providerId} -> ${p.endpoint} default=${p.defaultModel} presets=${p.presetModels.map((m) => m.modelId).join(",")}');
      expect(AiProviderRegistry.endpointOf(p.providerId), p.endpoint);
    }
    expect(AiProviderRegistry.byId('unknown').providerId, 'deepseek');
  });
}