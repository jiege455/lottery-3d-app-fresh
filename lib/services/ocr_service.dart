import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class OcrService {
  static const String _accessKeyId = 'YOUR_ACCESS_KEY_ID';
  static const String _accessKeySecret = 'YOUR_ACCESS_KEY_SECRET';
  static const String _endpoint = 'ocr-api.cn-hangzhou.aliyuncs.com';
  static const String _apiVersion = '2021-07-07';

  static bool get isConfigured =>
      _accessKeyId != 'YOUR_ACCESS_KEY_ID' &&
      _accessKeySecret != 'YOUR_ACCESS_KEY_SECRET';

  static String _generateNonce() {
    final random = Random();
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final randomPart = List.generate(8, (_) => random.nextInt(10)).join();
    return '$timestamp$randomPart';
  }

  static String _percentEncode(String value) {
    return Uri.encodeComponent(value)
        .replaceAll('+', '%20')
        .replaceAll('*', '%2A')
        .replaceAll('%7E', '~');
  }

  static String _computeSignature(Map<String, String> params, String httpMethod) {
    final sortedKeys = params.keys.toList()..sort();

    final canonicalizedQuery = sortedKeys
        .map((k) => '${_percentEncode(k)}=${_percentEncode(params[k]!)}')
        .join('&');

    final stringToSign = '${httpMethod.toUpperCase()}&${_percentEncode('/')}&${_percentEncode(canonicalizedQuery)}';

    final signingKey = utf8.encode('$_accessKeySecret&');
    final hmac = Hmac(sha1, signingKey);
    final digest = hmac.convert(utf8.encode(stringToSign));

    return base64Encode(digest.bytes);
  }

  static Future<String> recognizeText(File imageFile) async {
    if (!isConfigured) {
      throw Exception('请先配置阿里云 AccessKey，位置：lib/services/ocr_service.dart');
    }

    try {
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);

      final commonParams = {
        'AccessKeyId': _accessKeyId,
        'Action': 'RecognizeAllText',
        'Format': 'JSON',
        'SignatureMethod': 'HMAC-SHA1',
        'SignatureNonce': _generateNonce(),
        'SignatureVersion': '1.0',
        'Timestamp': DateTime.now().toUtc().toIso8601String().replaceAll(RegExp(r'\.\d+'), ''),
        'Version': _apiVersion,
      };

      final signature = _computeSignature(commonParams, 'POST');
      commonParams['Signature'] = signature;

      final queryString = commonParams.entries
          .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
          .join('&');

      final uri = Uri.parse('https://$_endpoint/?$queryString');

      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'Type': 'Advanced',
          'Url': 'data:image/jpeg;base64,$base64Image',
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['Data'] != null && data['Data']['content'] != null) {
          return data['Data']['content'] as String;
        }
        return '';
      } else {
        throw Exception('OCR 识别失败: ${response.statusCode} ${response.reasonPhrase}');
      }
    } catch (e) {
      throw Exception('OCR 识别异常: $e');
    }
  }
}