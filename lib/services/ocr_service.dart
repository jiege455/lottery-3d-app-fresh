import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class OcrService {
  static const String _accessKeyId = 'LTAI5tACeDRmgitMFn2dExsP';
  static const String _accessKeySecret = 'bY0SH0GkLym9nKWqC6sjxUI08Y6HLt';
  static const String _endpoint = 'ocr-api.cn-hangzhou.aliyuncs.com';
  static const String _apiVersion = '2021-07-07';

  static bool get isConfigured =>
      _accessKeyId != 'YOUR_ACCESS_KEY_ID' &&
      _accessKeySecret != 'YOUR_ACCESS_KEY_SECRET';

  static void _log(String message) {
    developer.log('[OCR] $message', name: 'OcrService');
  }

  static String _generateNonce() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join('');
  }

  static String _buildTimestamp() {
    return DateTime.now().toUtc().toIso8601String().replaceAll(RegExp(r'\.\d+'), '');
  }

  static String _hexEncode(List<int> bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join('');
  }

  static String _percentEncode(String value) {
    return Uri.encodeComponent(value)
        .replaceAll('+', '%20')
        .replaceAll('*', '%2A')
        .replaceAll('%7E', '~');
  }

  static String _hashSha256(String data) {
    final bytes = utf8.encode(data);
    final digest = sha256.convert(bytes);
    return _hexEncode(digest.bytes);
  }

  static String _hashSha256Bytes(List<int> data) {
    final digest = sha256.convert(data);
    return _hexEncode(digest.bytes);
  }

  static String _hmacSha256(String key, String data) {
    final hmac = Hmac(sha256, utf8.encode(key));
    final digest = hmac.convert(utf8.encode(data));
    return _hexEncode(digest.bytes);
  }

  static Map<String, String> _computeV3Signature({
    required String httpMethod,
    required String canonicalUri,
    required String canonicalQueryString,
    required Map<String, String> headers,
    required String hashedPayload,
  }) {
    final sortedKeys = headers.keys.toList()..sort();

    final canonicalHeaders = sortedKeys
        .map((k) => '${k.toLowerCase()}:${headers[k]!.trim()}\n')
        .join('');

    final signedHeaders = sortedKeys
        .map((k) => k.toLowerCase())
        .join(';');

    final canonicalRequest = [
      httpMethod.toUpperCase(),
      canonicalUri,
      canonicalQueryString,
      canonicalHeaders,
      signedHeaders,
      hashedPayload,
    ].join('\n');

    final hashedCanonicalRequest = _hashSha256(canonicalRequest);
    final stringToSign = 'ACS3-HMAC-SHA256\n$hashedCanonicalRequest';
    final signature = _hmacSha256(_accessKeySecret, stringToSign);

    final authorization =
        'ACS3-HMAC-SHA256 Credential=$_accessKeyId,SignedHeaders=$signedHeaders,Signature=$signature';

    return {
      'Authorization': authorization,
      'x-acs-content-sha256': hashedPayload,
    };
  }

  static Future<String> recognizeText(File imageFile) async {
    _log('开始识别，isConfigured=$isConfigured');

    if (!isConfigured) {
      throw Exception('请先配置阿里云 AccessKey，位置：lib/services/ocr_service.dart');
    }

    try {
      _log('读取文件: ${imageFile.path}');
      final imageBytes = await imageFile.readAsBytes();
      _log('文件大小: ${imageBytes.length} bytes');

      final hashedPayload = _hashSha256Bytes(imageBytes);
      _log('SHA256: ${hashedPayload.substring(0, 16)}...');

      final timestamp = _buildTimestamp();
      final nonce = _generateNonce();
      _log('Timestamp: $timestamp, Nonce: ${nonce.substring(0, 8)}...');

      final queryParams = {'Type': 'Advanced'};
      final canonicalQueryString = queryParams.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final queryString = canonicalQueryString
          .map((e) => '${_percentEncode(e.key)}=${_percentEncode(e.value)}')
          .join('&');
      _log('Query: $queryString');

      final headers = {
        'host': _endpoint,
        'x-acs-action': 'RecognizeAllText',
        'x-acs-content-sha256': hashedPayload,
        'x-acs-date': timestamp,
        'x-acs-signature-nonce': nonce,
        'x-acs-version': _apiVersion,
        'content-type': 'application/octet-stream',
      };

      _log('计算 V3 签名');
      final sigResult = _computeV3Signature(
        httpMethod: 'POST',
        canonicalUri: '/',
        canonicalQueryString: queryString,
        headers: headers,
        hashedPayload: hashedPayload,
      );
      _log('签名完成: ${sigResult['Authorization']!.substring(0, 50)}...');

      final requestHeaders = {
        'Authorization': sigResult['Authorization']!,
        'x-acs-action': 'RecognizeAllText',
        'x-acs-content-sha256': sigResult['x-acs-content-sha256']!,
        'x-acs-date': timestamp,
        'x-acs-signature-nonce': nonce,
        'x-acs-version': _apiVersion,
        'host': _endpoint,
        'content-type': 'application/octet-stream',
        'Accept': 'application/json',
      };

      final url = 'https://$_endpoint/?$queryString';
      _log('POST $url');

      final response = await http.post(
        Uri.parse(url),
        headers: requestHeaders,
        body: imageBytes,
      );

      _log('HTTP ${response.statusCode}, body length: ${response.body.length}');
      _log('Response: ${response.body.substring(0, response.body.length > 200 ? 200 : response.body.length)}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['Data'] != null && data['Data']['content'] != null) {
          final content = data['Data']['content'] as String;
          _log('识别成功，内容长度: ${content.length}');
          return content;
        }
        _log('Data.content 为空');
        return '';
      } else {
        throw Exception('OCR 识别失败: ${response.statusCode} ${response.reasonPhrase}\n${response.body}');
      }
    } catch (e, stackTrace) {
      _log('异常: $e');
      _log('堆栈: $stackTrace');
      throw Exception('OCR 识别异常: $e');
    }
  }
}