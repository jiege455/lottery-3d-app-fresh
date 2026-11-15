// AiRecognizeLogger 单元测试：识别日志内部缓冲、截断、导出，
// 以及本次新增的 AppLogService 埋点（成功 INFO / 失败 WARN）。
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_logger.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_models.dart';
import 'package:lottery_3d_app/services/app_log_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late void Function(String? message, {int? wrapWidth}) originalDebugPrint;

  setUp(() async {
    originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    AiRecognizeLogger.clear();
    await AppLogService.instance.clear();
  });

  tearDown(() {
    debugPrint = originalDebugPrint;
  });

  test('识别成功写入 INFO 应用日志，包含触发方式/条数/提供商', () {
    AiRecognizeLogger.log(
      trigger: AiTriggerType.manual,
      input: '853 1.58倍',
      resultCount: 2,
      duration: const Duration(milliseconds: 120),
      success: true,
      providerId: 'deepseek',
      preprocessInfo: 'normalized',
      fallbackInfo: 'none',
    );

    final entry = AppLogService.instance.entries.last;
    expect(entry.level, AppLogLevel.info);
    expect(entry.tag, 'AI识别');
    expect(entry.message, contains('trigger=manual'));
    expect(entry.message, contains('count=2条'));
    expect(entry.message, contains('provider=deepseek'));
    expect(entry.message, contains('fallback=none'));
    expect(entry.detail, contains('input: 853 1.58倍'));
    expect(entry.detail, contains('pre: normalized'));
  });

  test('识别失败写入 WARN 应用日志，包含错误类型/原因/耗时', () {
    AiRecognizeLogger.log(
      trigger: AiTriggerType.autoFallback,
      input: '534',
      duration: const Duration(milliseconds: 87),
      success: false,
      errorType: AiErrorType.parseFailed,
      errorMsg: 'bad json',
      providerId: 'deepseek',
    );

    final entry = AppLogService.instance.entries.last;
    expect(entry.level, AppLogLevel.warning);
    expect(entry.tag, 'AI识别');
    expect(entry.message, contains('trigger=autoFallback'));
    expect(entry.message, contains('[parseFailed] bad json'));
    expect(entry.detail, contains('input: 534'));
    expect(entry.detail, contains('duration: 87ms'));
  });

  test('缺省可选参数时不产生空占位文本', () {
    AiRecognizeLogger.log(
      trigger: AiTriggerType.manualForce,
      input: 'x',
      duration: Duration.zero,
      success: true,
    );

    final entry = AppLogService.instance.entries.last;
    expect(entry.message, isNot(contains('provider=')));
    expect(entry.message, isNot(contains('fallback=')));
    expect(entry.detail, contains('pre: -'), reason: '无预处理信息时用占位符');
  });

  test('最近日志按时间倒序返回，并支持限制条数', () {
    for (var i = 0; i < 3; i++) {
      AiRecognizeLogger.log(
        trigger: AiTriggerType.manual,
        input: '第$i次',
        duration: const Duration(milliseconds: 10),
        success: true,
      );
    }

    final all = AiRecognizeLogger.getRecentLogs();
    expect(all.length, 3);
    expect(all.first['input'], '第2次');
    expect(all.last['input'], '第0次');

    final limited = AiRecognizeLogger.getRecentLogs(count: 2);
    expect(limited.length, 2);
    expect(limited.first['input'], '第2次');
  });

  test('超长输入与响应截断为 200 / 500 字符并追加省略号', () {
    final longInput = 'a' * 300;
    final longResponse = 'b' * 600;
    AiRecognizeLogger.log(
      trigger: AiTriggerType.manual,
      input: longInput,
      rawResponse: longResponse,
      duration: const Duration(milliseconds: 5),
      success: true,
    );

    final entry = AiRecognizeLogger.getRecentLogs().first;
    final storedInput = entry['input'] as String;
    final storedResponse = entry['rawResponse'] as String;
    expect(storedInput.length, 203);
    expect(storedInput.endsWith('...'), isTrue);
    expect(storedInput.startsWith('a' * 200), isTrue);
    expect(storedResponse.length, 503);
    expect(storedResponse.endsWith('...'), isTrue);
  });

  test('内部缓冲上限 100 条，超出后丢弃最旧记录', () {
    for (var i = 0; i < 105; i++) {
      AiRecognizeLogger.log(
        trigger: AiTriggerType.manual,
        input: '第$i条',
        duration: const Duration(milliseconds: 1),
        success: true,
      );
    }

    final logs = AiRecognizeLogger.getRecentLogs(count: 200);
    expect(logs.length, 100);
    expect(logs.first['input'], '第104条');
    expect(logs.last['input'], '第5条');
  });

  test('exportLogsAsString 输出完整 JSON，clear 清空缓冲', () {
    AiRecognizeLogger.log(
      trigger: AiTriggerType.manual,
      input: '导出用',
      duration: const Duration(milliseconds: 1),
      success: true,
    );

    final json = AiRecognizeLogger.exportLogsAsString();
    expect(json, contains('"trigger": "manual"'));
    expect(json, contains('"input": "导出用"'));

    AiRecognizeLogger.clear();
    expect(AiRecognizeLogger.getRecentLogs(), isEmpty);
    expect(AiRecognizeLogger.exportLogsAsString().trim(), '[]');
  });
}