import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/draw_record.dart';

class TrendService {
  static const Map<int, String> _lotteryCodes = {
    1: 'fcsd',
    2: 'pls',
  };

  static Future<List<DrawRecord>> fetchTrendData({
    required int lotteryType,
    int count = 100,
  }) async {
    final code = _lotteryCodes[lotteryType] ?? 'fcsd';
    final url = 'https://api.huiniao.top/interface/home/lotteryHistory?type=$code&page=1&limit=$count';

    print('[TrendService] 请求: $url');

    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final data = json.decode(response.body);

      if (data['code'] != 1) {
        throw Exception('API 返回错误: ${data['info']}');
      }

      final results = <DrawRecord>[];
      final list = data['data']?['data']?['list'] as List? ?? [];

      for (var item in list) {
        if (item is Map) {
          final issue = (item['code'] ?? '').toString();
          final one = (item['one'] ?? '0').toString();
          final two = (item['two'] ?? '0').toString();
          final three = (item['three'] ?? '0').toString();
          final openTime = (item['open_time'] ?? '').toString();

          final numbers = '$one$two$three';

          if (RegExp(r'^[0-9]{3}$').hasMatch(numbers) && issue.isNotEmpty) {
            DateTime drawDate = DateTime.now();
            try {
              if (openTime.isNotEmpty) {
                drawDate = DateTime.parse(openTime);
              }
            } catch (_) {}

            results.add(DrawRecord(
              issue: issue,
              numbers: numbers,
              sumValue: DrawRecord.getSumValue(numbers),
              span: DrawRecord.getSpan(numbers),
              formType: DrawRecord.getFormType(numbers),
              drawDate: drawDate,
              lotteryType: lotteryType,
            ));
          }
        }
      }

      print('[TrendService] 成功获取 ${results.length} 条数据');
      return results;
    } on TimeoutException {
      print('[TrendService] 请求超时');
      throw Exception('请求超时，请检查网络连接');
    } catch (e) {
      print('[TrendService] 错误: $e');
      throw Exception('获取走势数据失败: $e');
    }
  }

  static Map<String, List<int>> calculateDigitTrend(List<DrawRecord> draws) {
    final trend = <String, List<int>>{
      '百位': [],
      '十位': [],
      '个位': [],
    };

    for (final draw in draws.reversed) {
      if (draw.numbers.length == 3) {
        trend['百位']!.add(int.parse(draw.numbers[0]));
        trend['十位']!.add(int.parse(draw.numbers[1]));
        trend['个位']!.add(int.parse(draw.numbers[2]));
      }
    }

    return trend;
  }

  static List<int> calculateSumTrend(List<DrawRecord> draws) {
    return draws.reversed.map((d) => d.sumValue).toList();
  }

  static List<int> calculateSpanTrend(List<DrawRecord> draws) {
    return draws.reversed.map((d) => d.span).toList();
  }

  static Map<String, int> calculateFormTypeDistribution(List<DrawRecord> draws) {
    final distribution = <String, int>{
      '豹子': 0,
      '组三': 0,
      '组六': 0,
    };

    for (final draw in draws) {
      if (distribution.containsKey(draw.formType)) {
        distribution[draw.formType] = distribution[draw.formType]! + 1;
      }
    }

    return distribution;
  }

  static List<Map<String, dynamic>> calculateMissingValues(List<DrawRecord> draws) {
    final result = <Map<String, dynamic>>[];

    for (var pos = 0; pos < 3; pos++) {
      final posName = ['百位', '十位', '个位'][pos];
      final missingData = <Map<String, dynamic>>[];

      for (var digit = 0; digit <= 9; digit++) {
        int missCount = 0;
        for (final draw in draws) {
          if (draw.numbers.length == 3) {
            if (int.parse(draw.numbers[pos]) == digit) {
              break;
            }
            missCount++;
          }
        }
        missingData.add({
          'digit': digit,
          'miss': missCount,
        });
      }

      result.add({
        'position': posName,
        'data': missingData,
      });
    }

    return result;
  }
}
