import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/constants/play_types.dart';
import 'ai_recognize_models.dart';

class AiRecognizeService {
  static const String _defaultEndpoint = 'https://api.deepseek.com/chat/completions';
  static const int _maxInputLength = 2000;
  static const int _maxRetries = 3;
  static const int _retryBaseDelayMs = 500;
  static const int _retryTotalWaitMs = 60000;

  static String _buildSystemPrompt() {
    final playTypeList = PlayTypes.all.map((p) => {
      'code': p.code,
      'name': p.name,
      'category': p.category,
      'example': p.example,
    }).toList();

    return '''你是一个福彩3D/排列三投注文本识别专家。用户会输入各种非标准格式的投注文本，你需要理解其语义并提取出结构化的投注信息。

## 可用玩法列表
${const JsonEncoder.withIndent('  ').convert(playTypeList)}

## 输出要求
请以JSON对象格式输出识别结果，格式为 {"items": [...]}，每个元素包含以下字段：
- number: 投注号码（字符串，如"358"、"112"）
- playTypeCode: 玩法代码（必须从上方玩法列表的code中选择）
- playTypeName: 玩法名称
- multiplier: 倍数（数字，默认1.0）
- lotteryType: 彩种类型（1=福彩3D, 2=排列三，默认1）
- confidence: 置信度（0-1）

## 识别规则
1. 直选：3位数字，顺序敏感，如"358"→single
2. 组三：3位数字含对子，如"112"→group3
3. 组六：3位数字各不同，如"358"→group6
4. 独胆：单个数字，如"5"→dan
5. 组三N码/组六N码：多个不同数字全包，如"1234组六"→g6_4
6. 胆拖：胆码+拖码，如"1拖23456组六"→g6_dt5
7. 复式：多码复式，如"158复式"→fs_3
8. 转圈：转圈组三/组六，如"123转圈组六"→zq6_3
9. 沾边：沾边组六，如"1沾边组六"→zbl_g6_1
10. 跨度：如"5跨"→span_5
11. 和数：如"和数12"→sum_12
12. 大小单双：如"大"→big, "小"→small, "单"→odd, "双"→even
13. 定位：百位/十位/个位，如"百位5"→pos1

## 注意事项
- 只输出JSON对象，不要包含其他文字
- 无法识别的内容忽略，不要输出
- 号码必须是纯数字（定位玩法除外）
- 倍数必须大于0
- 如果输入含"福"前缀用lotteryType=1，含"体"前缀用lotteryType=2
- 中文口语"米"="元"、"打"="投"、"注"="倍"
- "X直"表示直选X倍，"X组"表示组选X倍
- 输出格式必须为JSON对象：{"items": [{"number":"...", "playTypeCode":"...", "playTypeName":"...", "multiplier":1.0, "lotteryType":1, "confidence":1.0}]}''';
  }

  static String _buildUserPrompt(String input, String? forcePlayType) {
    final playTypeHint = forcePlayType != null && forcePlayType != 'auto'
        ? '\n\n注意：用户已指定玩法为"$forcePlayType"，请优先按该玩法识别。'
        : '';
    return '请识别以下投注文本并输出结构化JSON对象（格式为{"items":[...]}）：\n\n$input$playTypeHint';
  }

  static Future<AiRawResponse> recognize({
    required String input,
    required String apiKey,
    String model = 'deepseek-chat',
    String? forcePlayType,
    int timeoutSeconds = 30,
    String endpoint = _defaultEndpoint,
  }) async {
    final systemPrompt = _buildSystemPrompt();
    final userPrompt = _buildUserPrompt(input, forcePlayType);

    final requestBody = {
      'model': model,
      'messages': [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userPrompt},
      ],
      'temperature': 0.3,
      'max_tokens': 4096,
      'response_format': {'type': 'json_object'},
    };

    http.Response? response;
    int retryCount = 0;
    int totalWaited = 0;

    while (retryCount <= _maxRetries) {
      try {
        response = await http.post(
          Uri.parse(endpoint),
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'Authorization': 'Bearer $apiKey',
          },
          body: jsonEncode(requestBody),
        ).timeout(Duration(seconds: timeoutSeconds));
      } catch (e) {
        if (retryCount < _maxRetries) {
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

      if (response.statusCode >= 500) {
        if (retryCount < _maxRetries) {
          final delay = _retryBaseDelayMs * (1 << retryCount);
          if (totalWaited + delay > _retryTotalWaitMs) break;
          await Future.delayed(Duration(milliseconds: delay));
          totalWaited += delay;
          retryCount++;
          continue;
        }
        throw AiRecognizeException(AiErrorType.serviceUnavailable, 'AI服务暂不可用(已重试$retryCount次, ${response.statusCode})');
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
      final jsonResponse = jsonDecode(response.body) as Map<String, dynamic>;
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
    return AiRawResponse(rawText: rawContent, items: items);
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
    String endpoint = _defaultEndpoint,
  }) async {
    try {
      final requestBody = {
        'model': model,
        'messages': [
          {'role': 'user', 'content': '测试连接，请回复OK'},
        ],
        'max_tokens': 10,
      };

      final response = await http.post(
        Uri.parse(endpoint),
        headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Authorization': 'Bearer $apiKey',
        },
        body: jsonEncode(requestBody),
      ).timeout(Duration(seconds: timeoutSeconds));

      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}