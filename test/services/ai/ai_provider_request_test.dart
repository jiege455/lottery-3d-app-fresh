import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_service.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_models.dart';

void main() {
  group('classifyHttpError', () {
    test('401/403 → authFailed', () {
      expect(AiRecognizeService.classifyHttpError(401), AiErrorType.authFailed);
      expect(AiRecognizeService.classifyHttpError(403), AiErrorType.authFailed);
    });

    test('429/500/502/400/302 → serviceUnavailable', () {
      expect(AiRecognizeService.classifyHttpError(429), AiErrorType.serviceUnavailable);
      expect(AiRecognizeService.classifyHttpError(500), AiErrorType.serviceUnavailable);
      expect(AiRecognizeService.classifyHttpError(502), AiErrorType.serviceUnavailable);
      expect(AiRecognizeService.classifyHttpError(400), AiErrorType.serviceUnavailable);
      expect(AiRecognizeService.classifyHttpError(302), AiErrorType.serviceUnavailable);
    });
  });

  group('isJsonModeUnsupported', () {
    test('400 且 body 含 response_format 特征 → true', () {
      expect(
        AiRecognizeService.isJsonModeUnsupported(
            400, '{"error":{"message":"response_format not supported"}}'),
        true,
      );
    });

    test('400 且 body 含 json_object 特征 → true', () {
      expect(
        AiRecognizeService.isJsonModeUnsupported(400, 'invalid json_object mode'),
        true,
      );
    });

    test('400 其他错误 → false', () {
      expect(
        AiRecognizeService.isJsonModeUnsupported(
            400, '{"error":{"message":"bad request"}}'),
        false,
      );
    });

    test('非 400 → false', () {
      expect(AiRecognizeService.isJsonModeUnsupported(500, 'response_format'), false);
      expect(AiRecognizeService.isJsonModeUnsupported(200, 'response_format'), false);
    });
  });

  group('AiConfig providerId 字段', () {
    test('默认构造 providerId 为 deepseek 且既有字段不变', () {
      const config = AiConfig();
      expect(config.providerId, 'deepseek');
      expect(config.model, 'deepseek-chat');
      expect(config.enabled, false);
      expect(config.timeoutSeconds, 30);
      expect(config.apiKey, isNull);
    });

    test('copyWith 兼容且可切换 providerId', () {
      final config = const AiConfig().copyWith(model: 'glm-4.7-flash');
      expect(config.providerId, 'deepseek');
      expect(config.model, 'glm-4.7-flash');
      final switched = config.copyWith(providerId: 'zhipu');
      expect(switched.providerId, 'zhipu');
      expect(switched.model, 'glm-4.7-flash');
    });
  });

  group('recognize 提供商请求适配', () {
    http.Response okResponse() => http.Response.bytes(
          utf8.encode(jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"items":[{"number":"123","playTypeCode":"zhixuan","playTypeName":"直选","multiplier":1,"lotteryType":1,"confidence":0.9}]}'
                }
              }
            ],
          })),
          200,
        );

    test('providerId=zhipu 请求发往智谱端点且带 thinking disabled', () async {
      late Uri capturedUri;
      late String capturedBody;
      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedBody = request.body;
        return okResponse();
      });
      final result = await AiRecognizeService.recognize(
        input: '直选123',
        apiKey: 'test-key',
        model: 'glm-4.7-flash',
        providerId: 'zhipu',
        client: client,
      );
      expect(
        capturedUri.toString(),
        'https://open.bigmodel.cn/api/paas/v4/chat/completions',
      );
      final body = jsonDecode(capturedBody) as Map<String, dynamic>;
      expect(body['thinking'], {'type': 'disabled'});
      expect(body['response_format'], {'type': 'json_object'});
      expect(result.items.length, 1);
    });

    test('默认 providerId 请求发往 deepseek 端点且无 thinking', () async {
      late Uri capturedUri;
      late String capturedBody;
      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedBody = request.body;
        return okResponse();
      });
      await AiRecognizeService.recognize(
        input: '直选123',
        apiKey: 'test-key',
        client: client,
      );
      expect(
        capturedUri.toString(),
        'https://api.deepseek.com/chat/completions',
      );
      final body = jsonDecode(capturedBody) as Map<String, dynamic>;
      expect(body.containsKey('thinking'), false);
      expect(body['model'], 'deepseek-chat');
    });

    test('providerId=agnes 请求发往 agnes 端点', () async {
      late Uri capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return okResponse();
      });
      await AiRecognizeService.recognize(
        input: '直选123',
        apiKey: 'test-key',
        model: 'agnes-3.0-flash',
        providerId: 'agnes',
        client: client,
      );
      expect(
        capturedUri.toString(),
        'https://api.agnes-ai.cn/v1/chat/completions',
      );
    });

    test('400 JSON 模式不支持自动降级重发且不占重试计数', () async {
      final bodies = <String>[];
      var call = 0;
      final client = MockClient((request) async {
        bodies.add(request.body);
        call++;
        if (call == 1) {
          return http.Response(
            jsonEncode({
              'error': {'message': 'response_format json_object is not supported'}
            }),
            400,
          );
        }
        return okResponse();
      });
      final result = await AiRecognizeService.recognize(
        input: '直选123',
        apiKey: 'test-key',
        client: client,
      );
      expect(call, 2);
      final first = jsonDecode(bodies[0]) as Map<String, dynamic>;
      final second = jsonDecode(bodies[1]) as Map<String, dynamic>;
      expect(first.containsKey('response_format'), true);
      expect(second.containsKey('response_format'), false);
      expect(result.items.length, 1);
    });

    test('400 其他错误不降级直接 serviceUnavailable', () async {
      var call = 0;
      final client = MockClient((request) async {
        call++;
        return http.Response('{"error":{"message":"bad request"}}', 400);
      });
      await expectLater(
        AiRecognizeService.recognize(
            input: '直选123', apiKey: 'test-key', client: client),
        throwsA(isA<AiRecognizeException>().having(
            (e) => e.errorType, 'type', AiErrorType.serviceUnavailable)),
      );
      expect(call, 1);
    });

    test('429 重试后成功', () async {
      var call = 0;
      final client = MockClient((request) async {
        call++;
        if (call <= 2) return http.Response('rate limited', 429);
        return okResponse();
      });
      final result = await AiRecognizeService.recognize(
        input: '直选123',
        apiKey: 'test-key',
        client: client,
      );
      expect(call, 3);
      expect(result.items.length, 1);
    });

    test('429 重试耗尽抛 serviceUnavailable 且 message 含 429', () async {
      final client = MockClient((request) async {
        return http.Response('rate limited', 429);
      });
      try {
        await AiRecognizeService.recognize(
          input: '直选123',
          apiKey: 'test-key',
          client: client,
        );
        fail('should throw');
      } on AiRecognizeException catch (e) {
        expect(e.errorType, AiErrorType.serviceUnavailable);
        expect(e.message.contains('429'), true);
      }
    });

    test('401 不重试直接 authFailed', () async {
      var call = 0;
      final client = MockClient((request) async {
        call++;
        return http.Response('unauthorized', 401);
      });
      await expectLater(
        AiRecognizeService.recognize(
            input: '直选123', apiKey: 'bad-key', client: client),
        throwsA(isA<AiRecognizeException>()
            .having((e) => e.errorType, 'type', AiErrorType.authFailed)),
      );
      expect(call, 1);
    });
  });

  group('响应体UTF-8解码（无charset头）', () {
    http.Response noCharsetResponse() => http.Response.bytes(
          utf8.encode(jsonEncode({
            'choices': [
              {
                'message': {
                  'content':
                      '{"items":[{"number":"358","playTypeCode":"single","playTypeName":"直选","multiplier":2,"lotteryType":1,"confidence":0.9},{"number":"112","playTypeCode":"group3","playTypeName":"组三","multiplier":5,"lotteryType":1,"confidence":0.9}]}'
                }
              }
            ],
          })),
          200,
        );

    test('无charset响应中文不乱码（Agnes场景回归）', () async {
      final client = MockClient((request) async => noCharsetResponse());
      final result = await AiRecognizeService.recognize(
        input: '直选358 2倍，组三112 5倍',
        apiKey: 'test-key',
        providerId: 'agnes',
        client: client,
      );
      expect(result.items, hasLength(2));
      expect(result.items[0].playTypeName, '直选');
      expect(result.items[1].playTypeName, '组三');
    });
  });

  group('testConnection 状态码语义', () {
    test('200 → true', () async {
      final client = MockClient((request) async => http.Response('ok', 200));
      expect(
        await AiRecognizeService.testConnection(
            apiKey: 'k', client: client),
        isTrue,
      );
    });

    test('429 → true（服务繁忙但Key有效）', () async {
      final client = MockClient(
          (request) async => http.Response('rate limited', 429));
      expect(
        await AiRecognizeService.testConnection(
            apiKey: 'k', client: client),
        isTrue,
      );
    });

    test('401 → false（Key无效）', () async {
      final client = MockClient(
          (request) async => http.Response('unauthorized', 401));
      expect(
        await AiRecognizeService.testConnection(
            apiKey: 'k', client: client),
        isFalse,
      );
    });

    test('500 → false', () async {
      final client = MockClient(
          (request) async => http.Response('server error', 500));
      expect(
        await AiRecognizeService.testConnection(
            apiKey: 'k', client: client),
        isFalse,
      );
    });

    test('zhipu 测试连接请求体带 thinking disabled', () async {
      late String capturedBody;
      final client = MockClient((request) async {
        capturedBody = request.body;
        return http.Response('ok', 200);
      });
      await AiRecognizeService.testConnection(
          apiKey: 'k', providerId: 'zhipu', client: client);
      final body = jsonDecode(capturedBody) as Map<String, dynamic>;
      expect(body['thinking'], {'type': 'disabled'});
    });
  });
}