import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class OcrService {
  // 请在这里配置你的阿里云 OCR AccessKey
  // 获取地址：https://ram.console.aliyun.com/manage/ak
  static const String _accessKeyId = 'YOUR_ACCESS_KEY_ID';
  static const String _accessKeySecret = 'YOUR_ACCESS_KEY_SECRET';

  static Future<String> recognizeText(File imageFile) async {
    if (_accessKeyId == 'YOUR_ACCESS_KEY_ID' || _accessKeySecret == 'YOUR_ACCESS_KEY_SECRET') {
      throw Exception('请先配置阿里云 AccessKey，位置：lib/services/ocr_service.dart');
    }

    try {
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);

      final response = await http.post(
        Uri.parse('https://ocr-api.cn-hangzhou.aliyuncs.com/?Action=RecognizeGeneral'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'ImageURL': 'data:image/jpeg;base64,$base64Image',
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['Data'] != null && data['Data']['Content'] != null) {
          return data['Data']['Content'] as String;
        }
        return '';
      } else {
        throw Exception('OCR 识别失败: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('OCR 识别异常: $e');
    }
  }
}
