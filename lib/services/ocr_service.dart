import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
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
    if (!isConfigured) {
      throw Exception('请先配置阿里云 AccessKey，位置：lib/services/ocr_service.dart');
    }

    try {
      final imageBytes = await imageFile.readAsBytes();
      final hashedPayload = _hashSha256Bytes(imageBytes);

      final timestamp = _buildTimestamp();
      final nonce = _generateNonce();

      // Query 参数
      final queryParams = {'Type': 'Advanced'};
      final canonicalQueryString = queryParams.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final queryString = canonicalQueryString
          .map((e) => '${_percentEncode(e.key)}=${_percentEncode(e.value)}')
          .join('&');

      final headers = {
        'host': _endpoint,
        'x-acs-action': 'RecognizeAllText',
        'x-acs-content-sha256': hashedPayload,
        'x-acs-date': timestamp,
        'x-acs-signature-nonce': nonce,
        'x-acs-version': _apiVersion,
      };

      final sigResult = _computeV3Signature(
        httpMethod: 'POST',
        canonicalUri: '/',
        canonicalQueryString: queryString,
        headers: headers,
        hashedPayload: hashedPayload,
      );

      final requestHeaders = {
        'Authorization': sigResult['Authorization']!,
        'x-acs-action': 'RecognizeAllText',
        'x-acs-content-sha256': sigResult['x-acs-content-sha256']!,
        'x-acs-date': timestamp,
        'x-acs-signature-nonce': nonce,
        'x-acs-version': _apiVersion,
        'host': _endpoint,
        'Content-Type': 'application/octet-stream',
        'Accept': 'application/json',
      };

      final response = await http.post(
        Uri.parse('https://$_endpoint/?$queryString'),
        headers: requestHeaders,
        body: imageBytes,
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