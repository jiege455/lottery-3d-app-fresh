import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'ai_recognize_models.dart';
import '../app_log_service.dart';

class AiRecognizeLogger {
  static final List<Map<String, dynamic>> _buffer = [];
  static const int _maxBuffer = 100;

  static void log({
    required AiTriggerType trigger,
    required String input,
    String? rawResponse,
    int? resultCount,
    required Duration duration,
    required bool success,
    AiErrorType? errorType,
    String? errorMsg,
    String? preprocessInfo,
    String? providerId,
    String? fallbackInfo,
  }) {
    try {
      final entry = <String, dynamic>{
        'timestamp': DateTime.now().toIso8601String(),
        'trigger': trigger.name,
        'input': input.length > 200 ? '${input.substring(0, 200)}...' : input,
        'rawResponse': rawResponse != null && rawResponse.length > 500
            ? '${rawResponse.substring(0, 500)}...'
            : rawResponse,
        'resultCount': resultCount,
        'durationMs': duration.inMilliseconds,
        'success': success,
        'errorType': errorType?.name,
        'errorMsg': errorMsg,
        'preprocessInfo': preprocessInfo,
        'provider': providerId,
        'fallback': fallbackInfo,
      };

      _buffer.add(entry);
      if (_buffer.length > _maxBuffer) {
        _buffer.removeRange(0, _buffer.length - _maxBuffer);
      }

      final successMark = success ? '✓' : '✗';
      final durationStr = '${duration.inMilliseconds}ms';
      final countStr = resultCount != null ? '${resultCount}条' : '-';
      final providerStr =
          providerId != null && providerId.isNotEmpty ? ' provider=$providerId' : '';
      final errStr = errorType != null ? ' [${errorType.name}] $errorMsg' : '';
      final preStr = preprocessInfo != null && preprocessInfo.isNotEmpty ? ' pre=$preprocessInfo' : '';
      final fallbackStr = fallbackInfo != null && fallbackInfo.isNotEmpty
          ? ' fallback=$fallbackInfo'
          : '';
      debugPrint('[AI识别] $successMark trigger=${trigger.name} duration=$durationStr count=$countStr$providerStr$preStr$fallbackStr$errStr');
      if (success) {
        AppLogService.instance.info(
          'AI识别',
          '$successMark trigger=${trigger.name} count=$countStr$providerStr$fallbackStr',
          detail: 'input: ${entry['input']}\npre: ${preprocessInfo ?? '-'}',
        );
      } else {
        AppLogService.instance.warning(
          'AI识别',
          '$successMark trigger=${trigger.name} count=$countStr$providerStr$fallbackStr$errStr',
          detail: 'input: ${entry['input']}\nduration: $durationStr',
        );
      }
    } catch (_) {}
  }

  static List<Map<String, dynamic>> getRecentLogs({int count = 50}) {
    if (_buffer.length <= count) return List.from(_buffer.reversed);
    return List.from(_buffer.sublist(_buffer.length - count).reversed);
  }

  static String exportLogsAsString() {
    try {
      return const JsonEncoder.withIndent('  ').convert(_buffer.reversed.toList());
    } catch (_) {
      return '[]';
    }
  }

  static void clear() {
    _buffer.clear();
  }
}