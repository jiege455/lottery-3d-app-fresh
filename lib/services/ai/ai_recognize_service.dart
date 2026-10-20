import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../core/utils/chinese_slang_preprocessor.dart';
import 'ai_recognize_models.dart';
import 'ai_system_prompt_builder.dart';
import 'ai_provider_registry.dart';

class AiRecognizeService {
  static const int _maxInputLength = 2000;
  static const int _maxRetries = 3;
  static const int _retryBaseDelayMs = 500;
  static const int _retryTotalWaitMs = 60000;

  @visibleForTesting
  static http.Client? testClient;

  static AiErrorType classifyHttpError(int statusCode) {
    if (statusCode == 401 || statusCode == 403) {
      return AiErrorType.authFailed;
    }
    return AiErrorType.serviceUnavailable;
  }

  static bool isJsonModeUnsupported(int statusCode, String body) {
    if (statusCode != 400) return false;
    final lower = body.toLowerCase();
    return lower.contains('response_format') || lower.contains('json_object');
  }

  static String _decodeBody(http.Response response) {
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  static String _buildSystemPrompt() {
    return AiSystemPromptBuilder.build();
  }

  static String _buildUserPrompt(String normalizedInput, String? forcePlayType) {
    final playTypeHint = forcePlayType != null && forcePlayType != 'auto'
        ? '\n\n注意：用户已指定玩法为"$forcePlayType"，请优先按该玩法识别。'
        : '';
    return '请识别以下投注文本并输出结构化JSON对象（格式为{"items":[...]}）：\n\n$normalizedInput$playTypeHint';
  }

  static String _protectInputLength(String input) {
    if (input.length <= _maxInputLength) return input;
    return input.substring(0, _maxInputLength);
  }

  static Future<AiRawResponse> recognize({
    required String input,
    required String apiKey,
    String model = 'deepseek-chat',
    String? forcePlayType,
    int timeoutSeconds = 30,
    String providerId = 'deepseek',
    http.Client? client,
    bool fastFail = false,
  }) async {
    final endpoint = AiProviderRegistry.endpointOf(providerId);
    final truncatedInput = _protectInputLength(input);
    final truncatedChars = input.length - truncatedInput.length;
    final normalizeResult = ChineseSlangPreprocessor.translateWithDiagnostics(truncatedInput);

    final systemPrompt = _buildSystemPrompt();
    final userPrompt = _buildUserPrompt(normalizeResult.normalizedText, forcePlayType);

    final requestBody = <String, dynamic>{
      'model': model,
      'messages': [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userPrompt},
      ],
      'temperature': 0.3,
      'max_tokens': 4096,
      'response_format': {'type': 'json_object'},
      if (providerId == 'zhipu') 'thinking': {'type': 'disabled'},
    };

    final httpClient = client ?? testClient ?? http.Client();
    final isOwnedClient = client == null && testClient == null;
    try {
      http.Response? response;
      final maxRetries = fastFail ? 1 : _maxRetries;
      int retryCount = 0;
      int totalWaited = 0;
      var effectiveBody = requestBody;
      var jsonModeDowngraded = false;

      while (retryCount <= maxRetries) {
        try {
          response = await httpClient.post(
            Uri.parse(endpoint),
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode(effectiveBody),
          ).timeout(Duration(seconds: timeoutSeconds));
        } catch (e) {
          if (retryCount < maxRetries) {
            final delay = _retryBaseDelayMs * (1 << retryCount);
            if (totalWaited + delay > _retryTotalWaitMs) break;
            await Future.delayed(Duration(milliseconds: delay));
            totalWaited += delay;
            retryCount++;
            continue;
          }
          if (e.toString().contains('Timeout') || e.toString().contains('timed out')) {
            throw AiRecognizeException(AiErrorType.networkTimeout, 'AI识别请求超时(已重试$retryCount次)');
          }
          throw AiRecognizeException(AiErrorType.serviceUnavailable, '网络请求失败(已重试$retryCount次): $e');
        }

        if (response.statusCode == 401 || response.statusCode == 403) {
          throw const AiRecognizeException(AiErrorType.authFailed, 'API Key无效或无权限');
        }

        if (response.statusCode == 429 || response.statusCode >= 500) {
          if (retryCount < maxRetries) {
            final delay = _retryBaseDelayMs * (1 << retryCount);
            if (totalWaited + delay > _retryTotalWaitMs) break;
            await Future.delayed(Duration(milliseconds: delay));
            totalWaited += delay;
            retryCount++;
            continue;
          }
          throw AiRecognizeException(AiErrorType.serviceUnavailable, 'AI服务暂不可用(已重试$retryCount次, ${response.statusCode})');
        }

        if (response.statusCode == 400 &&
            !jsonModeDowngraded &&
            isJsonModeUnsupported(response.statusCode, _decodeBody(response))) {
          effectiveBody = {...requestBody}..remove('response_format');
          jsonModeDowngraded = true;
          continue;
        }

        if (response.statusCode != 200) {
          throw AiRecognizeException(AiErrorType.serviceUnavailable, 'AI服务异常(${response.statusCode})');
        }

        break;
      }

      if (response == null) {
        throw AiRecognizeException(AiErrorType.serviceUnavailable, 'AI请求失败(重试耗尽)');
      }

      String rawContent;
      try {
        final jsonResponse = jsonDecode(_decodeBody(response)) as Map<String, dynamic>;
        final choices = jsonResponse['choices'] as List?;
        if (choices == null || choices.isEmpty) {
          throw const AiRecognizeException(AiErrorType.parseFailed, 'AI返回数据格式异常: 无choices');
        }
        final message = (choices[0] as Map<String, dynamic>)['message'] as Map<String, dynamic>?;
        rawContent = (message?['content'] ?? '').toString();
      } catch (e) {
        if (e is AiRecognizeException) rethrow;
        throw AiRecognizeException(AiErrorType.parseFailed, 'AI返回JSON解析失败: $e');
      }

      final items = _parseAiContent(rawContent);
      return AiRawResponse(
        rawText: rawContent,
        items: items,
        truncatedChars: truncatedChars,
        slangHits: normalizeResult.hits,
      );
    } finally {
      if (isOwnedClient) httpClient.close();
    }
  }

  static List<AiRecognizeItem> _parseAiContent(String content) {
    try {
      String jsonStr = content.trim();

      if (jsonStr.startsWith('```')) {
        jsonStr = jsonStr.replaceAll(RegExp(r'^```(?:json)?\s*'), '').replaceAll(RegExp(r'\s*```$'), '');
      }

      final decoded = jsonDecode(jsonStr);

      List<dynamic> itemsList;
      if (decoded is List) {
        itemsList = decoded;
      } else if (decoded is Map) {
        if (decoded.containsKey('items') && decoded['items'] is List) {
          itemsList = decoded['items'] as List;
        } else if (decoded.containsKey('data') && decoded['data'] is List) {
          itemsList = decoded['data'] as List;
        } else if (decoded.containsKey('results') && decoded['results'] is List) {
          itemsList = decoded['results'] as List;
        } else {
          itemsList = [decoded];
        }
      } else {
        return [];
      }

      return itemsList
          .whereType<Map<String, dynamic>>()
          .map((item) => AiRecognizeItem.fromJson(item))
          .where((item) => item.number.isNotEmpty && item.playTypeCode.isNotEmpty)
          .toList();
    } catch (e) {
      final msg = e.toString();
      final summary = msg.length > 120 ? msg.substring(0, 120) : msg;
      throw AiRecognizeException(AiErrorType.parseFailed, '内容解析失败: $summary');
    }
  }

  static Future<bool> testConnection({
    required String apiKey,
    String model = 'deepseek-chat',
    int timeoutSeconds = 10,
    String providerId = 'deepseek',
    http.Client? client,
  }) async {
    final endpoint = AiProviderRegistry.endpointOf(providerId);
    final httpClient = client ?? testClient ?? http.Client();
    final isOwnedClient = client == null && testClient == null;
    try {
      final requestBody = {
        'model': model,
        'messages': [
          {'role': 'user', 'content': '测试连接，请回复OK'},
        ],
        'max_tokens': 10,
        if (providerId == 'zhipu') 'thinking': {'type': 'disabled'},
      };

      final response = await httpClient.post(
        Uri.parse(endpoint),
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Authorization': 'Bearer $apiKey',
        },
        body: jsonEncode(requestBody),
      ).timeout(Duration(seconds: timeoutSeconds));

      final statusCode = response.statusCode;
      if (statusCode == 401 || statusCode == 403) return false;
      return statusCode == 200 || statusCode == 429;
    } catch (_) {
      return false;
    } finally {
      if (isOwnedClient) httpClient.close();
    }
  }
}