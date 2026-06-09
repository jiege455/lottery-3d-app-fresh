import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

class OcrService {
  static const String _jobUrl = 'https://paddleocr.aistudio-app.com/api/v2/ocr/jobs';
  static const String _accessToken = 'b97b54311013efd767826470a4687da3db3e8f86';
  static const String _model = 'PaddleOCR-VL-1.6';
  static const Duration _pollInterval = Duration(seconds: 3);
  static const Duration _pollTimeout = Duration(minutes: 5);

  static bool get isConfigured => _accessToken.isNotEmpty;

  static void _log(String message) {
    developer.log('[OCR] $message', name: 'OcrService');
  }

  static Map<String, String> get _authHeaders => {
    'Authorization': 'bearer $_accessToken',
  };

  static Future<Uint8List> _preprocessImage(Uint8List imageBytes) async {
    try {
      var image = img.decodeImage(imageBytes);
      if (image == null) {
        _log('图片解码失败，使用原图');
        return imageBytes;
      }

      _log('原图尺寸: ${image.width}x${image.height}');

      const maxDimension = 1920;
      if (image.width > maxDimension || image.height > maxDimension) {
        if (image.width > image.height) {
          image = img.copyResize(image, width: maxDimension);
        } else {
          image = img.copyResize(image, height: maxDimension);
        }
        _log('缩放后尺寸: ${image.width}x${image.height}');
      }

      image = img.adjustColor(image, contrast: 1.2);


      final processed = img.encodeJpg(image, quality: 90);
      _log('预处理完成');
      return Uint8List.fromList(processed);
    } catch (e) {
      _log('图片预处理失败: $e，使用原图');
      return imageBytes;
    }
  }

  static Future<String> _submitJob(File imageFile) async {
    final data = {
      'model': _model,
      'optionalPayload': jsonEncode({
        'useDocOrientationClassify': false,
        'useDocUnwarping': false,
        'useChartRecognition': false,
      }),
    };

    final request = http.MultipartRequest('POST', Uri.parse(_jobUrl));
    request.headers.addAll(_authHeaders);
    data.forEach((key, value) {
      request.fields[key] = value;
    });
    request.files.add(await http.MultipartFile.fromPath('file', imageFile.path));

    _log('提交 OCR 任务: POST $_jobUrl');
    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    _log('提交响应: HTTP ${response.statusCode}');
    _log('响应体: ${response.body.substring(0, response.body.length > 500 ? 500 : response.body.length)}');

    if (response.statusCode != 200) {
      throw Exception('提交 OCR 任务失败: ${response.statusCode} ${response.reasonPhrase}\n${response.body}');
    }

    final body = jsonDecode(response.body);
    final jobId = body['data']?['jobId'];
    if (jobId == null) {
      throw Exception('提交任务成功但未返回 jobId: ${response.body}');
    }

    _log('任务已提交, jobId: $jobId');
    return jobId;
  }

  static Future<String> _pollJobResult(String jobId) async {
    final pollUrl = '$_jobUrl/$jobId';
    final startTime = DateTime.now();

    while (true) {
      final elapsed = DateTime.now().difference(startTime);
      if (elapsed > _pollTimeout) {
        throw Exception('OCR 任务超时 (${_pollTimeout.inSeconds}秒)，jobId: $jobId');
      }

      _log('轮询任务状态: GET $pollUrl');
      final response = await http.get(Uri.parse(pollUrl), headers: _authHeaders);

      if (response.statusCode != 200) {
        throw Exception('查询任务状态失败: ${response.statusCode}');
      }

      final body = jsonDecode(response.body);
      final state = body['data']?['state'] as String?;

      _log('任务状态: $state');

      if (state == 'done') {
        final jsonUrl = body['data']?['resultUrl']?['jsonUrl'] as String?;
        if (jsonUrl == null || jsonUrl.isEmpty) {
          throw Exception('任务完成但未返回结果 URL');
        }
        _log('任务完成, jsonUrl: $jsonUrl');
        return jsonUrl;
      }

      if (state == 'failed') {
        final errorMsg = body['data']?['errorMsg'] ?? '未知错误';
        throw Exception('OCR 任务失败: $errorMsg');
      }

      await Future.delayed(_pollInterval);
    }
  }

  static Future<String> _fetchResultText(String jsonUrl) async {
    _log('下载结果: GET $jsonUrl');
    final response = await http.get(Uri.parse(jsonUrl));

    if (response.statusCode != 200) {
      throw Exception('下载 OCR 结果失败: ${response.statusCode}');
    }

    // Explicit UTF-8 decode to prevent mojibake
    final body = utf8.decode(response.bodyBytes);
    final lines = body.trim().split('\n');
    final textParts = <String>[];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      try {
        final jsonLine = jsonDecode(trimmed);
        final result = jsonLine['result'];
        if (result == null) continue;

        final layoutResults = result['layoutParsingResults'] as List?;
        if (layoutResults == null) continue;

        for (final layout in layoutResults) {
          final pruned = layout['prunedResult'] as Map<String, dynamic>?;
          if (pruned != null) {
            final parsingList = pruned['parsing_res_list'] as List?;
            if (parsingList != null && parsingList.isNotEmpty) {
              for (final block in parsingList) {
                final bc = block['block_content'] as String?;
                if (bc != null && bc.isNotEmpty) {
                  textParts.add(cleanOcrText(bc));
                }
              }
              continue;
            }
          }

          final markdown = layout['markdown'];
          if (markdown == null) continue;
          final text = markdown['text'] as String?;
          if (text != null && text.isNotEmpty) {
            final cleaned = cleanOcrText(text);
            if (cleaned.isNotEmpty) {
              textParts.add(cleaned);
            }
          }
        }
      } catch (e2) {
        _log('解析结果行失败: $e2');
      }
    }

    return textParts.join('\n');
  }

  static String cleanOcrText(String text) {
    return text
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'&#\d+;'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
  static Future<String> recognizeText(File imageFile) async {
    _log('开始识别，isConfigured=$isConfigured');

    if (!isConfigured) {
      throw Exception('请先配置 PaddleOCR Access Token，位置：lib/services/ocr_service.dart');
    }

    try {
      _log('读取文件: ${imageFile.path}');
      var imageBytes = await imageFile.readAsBytes();
      _log('原始文件大小: ${imageBytes.length} bytes');

      imageBytes = await _preprocessImage(imageBytes);
      _log('预处理后大小: ${imageBytes.length} bytes');

      final tempDir = Directory.systemTemp;
      final tempFile = File('${tempDir.path}/paddleocr_temp_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await tempFile.writeAsBytes(imageBytes);
      _log('临时文件: ${tempFile.path}');

      try {
        final jobId = await _submitJob(tempFile);
        final jsonUrl = await _pollJobResult(jobId);
        final text = await _fetchResultText(jsonUrl);

        _log('识别成功，内容长度: ${text.length}');
        // Final safety clean (defense in depth)
        var cleaned = cleanOcrText(text);
        if (cleaned.isNotEmpty) {
          _log('清理后内容长度: ${cleaned.length}');
          return cleaned;
        }
        return text;
      } finally {
        if (await tempFile.exists()) {
          await tempFile.delete();
          _log('临时文件已删除');
        }
      }
    } catch (e, stackTrace) {
      _log('异常: $e');
      _log('堆栈: $stackTrace');
      if (e is Exception && e.toString().contains('OCR')) {
        rethrow;
      }
      throw Exception('OCR 识别异常: $e');
    }
  }
}
