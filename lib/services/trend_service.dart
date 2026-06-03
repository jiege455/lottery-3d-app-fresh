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

  static Map<String, dynamic> calculateMissingTrend(List<DrawRecord> draws) {
    final result = <String, List<List<int>>>{
      '百位': [],
      '十位': [],
      '个位': [],
    };

    final reversedDraws = draws.reversed.toList();
    for (var pos = 0; pos < 3; pos++) {
      final posKey = ['百位', '十位', '个位'][pos];
      final currentMiss = List<int>.filled(10, 0);

      for (final draw in reversedDraws) {
        if (draw.numbers.length != 3) continue;
        final currentDigit = int.parse(draw.numbers[pos]);

        for (var digit = 0; digit <= 9; digit++) {
          if (digit == currentDigit) {
            currentMiss[digit] = 0;
          } else {
            currentMiss[digit]++;
          }
        }
        result[posKey]!.add(List<int>.from(currentMiss));
      }
    }

    return result;
  }

  static Map<String, dynamic> calculateHotColdAnalysis(List<DrawRecord> draws, {int periods = 30}) {
    final recentDraws = draws.take(periods).toList();
    final frequency = <String, Map<String, int>>{
      '百位': {},
      '十位': {},
      '个位': {},
    };

    for (var i = 0; i < 10; i++) {
      frequency['百位']![i.toString()] = 0;
      frequency['十位']![i.toString()] = 0;
      frequency['个位']![i.toString()] = 0;
    }

    for (final draw in recentDraws) {
      if (draw.numbers.length == 3) {
        frequency['百位']![draw.numbers[0]] = frequency['百位']![draw.numbers[0]]! + 1;
        frequency['十位']![draw.numbers[1]] = frequency['十位']![draw.numbers[1]]! + 1;
        frequency['个位']![draw.numbers[2]] = frequency['个位']![draw.numbers[2]]! + 1;
      }
    }

    final hotCold = <String, dynamic>{};
    for (final pos in ['百位', '十位', '个位']) {
      final sorted = frequency[pos]!.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      hotCold[pos] = {
        'frequency': frequency[pos],
        'hot': sorted.take(3).map((e) => e.key).toList(),
        'warm': sorted.skip(3).take(4).map((e) => e.key).toList(),
        'cold': sorted.skip(7).take(3).map((e) => e.key).toList(),
      };
    }

    return hotCold;
  }

  static Map<String, dynamic> calculateSizeOddEvenTrend(List<DrawRecord> draws) {
    final sizeTrend = <String, List<String>>{
      '百位': [],
      '十位': [],
      '个位': [],
    };
    final oddEvenTrend = <String, List<String>>{
      '百位': [],
      '十位': [],
      '个位': [],
    };

    for (final draw in draws.reversed) {
      if (draw.numbers.length == 3) {
        for (var pos = 0; pos < 3; pos++) {
          final digit = int.parse(draw.numbers[pos]);
          final posName = ['百位', '十位', '个位'][pos];
          sizeTrend[posName]!.add(digit >= 5 ? '大' : '小');
          oddEvenTrend[posName]!.add(digit % 2 == 0 ? '偶' : '奇');
        }
      }
    }

    return {
      'size': sizeTrend,
      'oddEven': oddEvenTrend,
    };
  }

  static Map<String, dynamic> calculate012RouteTrend(List<DrawRecord> draws) {
    final routeTrend = <String, List<int>>{
      '百位': [],
      '十位': [],
      '个位': [],
    };
    final combinedRoute = <String>[];

    for (final draw in draws.reversed) {
      if (draw.numbers.length == 3) {
        final routeStr = StringBuffer();
        for (var pos = 0; pos < 3; pos++) {
          final digit = int.parse(draw.numbers[pos]);
          final route = digit % 3;
          final posName = ['百位', '十位', '个位'][pos];
          routeTrend[posName]!.add(route);
          routeStr.write(route);
        }
        combinedRoute.add(routeStr.toString());
      }
    }

    return {
      'positionRoute': routeTrend,
      'combinedRoute': combinedRoute,
    };
  }

  static Map<String, dynamic> calculateConsecutiveAnalysis(List<DrawRecord> draws) {
    final consecutiveTypes = <String>[];
    final pairTypes = <String>[];

    for (final draw in draws.reversed) {
      if (draw.numbers.length == 3) {
        final digits = draw.numbers.split('').map((c) => int.parse(c)).toList();
        digits.sort();

        if (digits[0] == digits[1] && digits[1] == digits[2]) {
          consecutiveTypes.add('豹子');
        } else if (digits[0] == digits[1] || digits[1] == digits[2] || digits[0] == digits[2]) {
          consecutiveTypes.add('组三');
        } else {
          consecutiveTypes.add('组六');
        }

        if (digits[1] - digits[0] == 1 && digits[2] - digits[1] == 1) {
          pairTypes.add('三连号');
        } else if (digits[1] - digits[0] == 1 || digits[2] - digits[1] == 1) {
          pairTypes.add('二连号');
        } else {
          pairTypes.add('非连号');
        }
      }
    }

    return {
      'consecutiveTypes': consecutiveTypes,
      'pairTypes': pairTypes,
    };
  }

  static Map<String, dynamic> calculateSumTailTrend(List<DrawRecord> draws) {
    final sumTails = <int>[];
    final tailDistribution = <int, int>{};

    for (var i = 0; i < 10; i++) {
      tailDistribution[i] = 0;
    }

    for (final draw in draws.reversed) {
      final tail = draw.sumValue % 10;
      sumTails.add(tail);
      tailDistribution[tail] = tailDistribution[tail]! + 1;
    }

    return {
      'sumTails': sumTails,
      'tailDistribution': tailDistribution,
    };
  }

  static Map<String, dynamic> calculateNumberDistribution(List<DrawRecord> draws) {
    final distribution = List<List<int>>.generate(
      draws.length,
      (_) => List<int>.filled(10, 0),
    );

    final reversedDraws = draws.reversed.toList();
    for (var i = 0; i < reversedDraws.length; i++) {
      final draw = reversedDraws[i];
      if (draw.numbers.length == 3) {
        for (final c in draw.numbers.split('')) {
          final digit = int.parse(c);
          distribution[i][digit]++;
        }
      }
    }

    return {
      'distribution': distribution,
      'issues': reversedDraws.map((d) => d.issue).toList(),
    };
  }

  static Map<String, dynamic> calculatePositionStats(List<DrawRecord> draws) {
    final positions = ['百位', '十位', '个位'];
    final stats = <String, Map<int, Map<String, int>>>{};

    for (var pos = 0; pos < 3; pos++) {
      final posStats = <int, Map<String, int>>{};
      for (var digit = 0; digit <= 9; digit++) {
        posStats[digit] = {
          'count': 0,
          'maxMiss': 0,
          'currentMiss': 0,
          'maxConsecutive': 0,
          'currentConsecutive': 0,
        };
      }

      for (final draw in draws.reversed) {
        if (draw.numbers.length == 3) {
          final currentDigit = int.parse(draw.numbers[pos]);
          for (var digit = 0; digit <= 9; digit++) {
            if (digit == currentDigit) {
              posStats[digit]!['count'] = posStats[digit]!['count']! + 1;
              posStats[digit]!['currentMiss'] = 0;
              posStats[digit]!['currentConsecutive'] = posStats[digit]!['currentConsecutive']! + 1;
              if (posStats[digit]!['currentConsecutive']! > posStats[digit]!['maxConsecutive']!) {
                posStats[digit]!['maxConsecutive'] = posStats[digit]!['currentConsecutive']!;
              }
            } else {
              posStats[digit]!['currentMiss'] = posStats[digit]!['currentMiss']! + 1;
              posStats[digit]!['currentConsecutive'] = 0;
              if (posStats[digit]!['currentMiss']! > posStats[digit]!['maxMiss']!) {
                posStats[digit]!['maxMiss'] = posStats[digit]!['currentMiss']!;
              }
            }
          }
        }
      }
      stats[positions[pos]] = posStats;
    }

    // 和尾统计 (0-9)
    final sumTailStats = <int, Map<String, int>>{};
    for (var digit = 0; digit <= 9; digit++) {
      sumTailStats[digit] = {
        'count': 0,
        'maxMiss': 0,
        'currentMiss': 0,
        'maxConsecutive': 0,
        'currentConsecutive': 0,
      };
    }

    for (final draw in draws.reversed) {
      final sumTail = draw.sumValue % 10;
      for (var digit = 0; digit <= 9; digit++) {
        if (digit == sumTail) {
          sumTailStats[digit]!['count'] = sumTailStats[digit]!['count']! + 1;
          sumTailStats[digit]!['currentMiss'] = 0;
          sumTailStats[digit]!['currentConsecutive'] = sumTailStats[digit]!['currentConsecutive']! + 1;
          if (sumTailStats[digit]!['currentConsecutive']! > sumTailStats[digit]!['maxConsecutive']!) {
            sumTailStats[digit]!['maxConsecutive'] = sumTailStats[digit]!['currentConsecutive']!;
          }
        } else {
          sumTailStats[digit]!['currentMiss'] = sumTailStats[digit]!['currentMiss']! + 1;
          sumTailStats[digit]!['currentConsecutive'] = 0;
          if (sumTailStats[digit]!['currentMiss']! > sumTailStats[digit]!['maxMiss']!) {
            sumTailStats[digit]!['maxMiss'] = sumTailStats[digit]!['currentMiss']!;
          }
        }
      }
    }
    stats['和尾'] = sumTailStats;

    // 跨度统计 (0-9)
    final spanStats = <int, Map<String, int>>{};
    for (var digit = 0; digit <= 9; digit++) {
      spanStats[digit] = {
        'count': 0,
        'maxMiss': 0,
        'currentMiss': 0,
        'maxConsecutive': 0,
        'currentConsecutive': 0,
      };
    }

    for (final draw in draws.reversed) {
      final span = draw.span;
      for (var digit = 0; digit <= 9; digit++) {
        if (digit == span) {
          spanStats[digit]!['count'] = spanStats[digit]!['count']! + 1;
          spanStats[digit]!['currentMiss'] = 0;
          spanStats[digit]!['currentConsecutive'] = spanStats[digit]!['currentConsecutive']! + 1;
          if (spanStats[digit]!['currentConsecutive']! > spanStats[digit]!['maxConsecutive']!) {
            spanStats[digit]!['maxConsecutive'] = spanStats[digit]!['currentConsecutive']!;
          }
        } else {
          spanStats[digit]!['currentMiss'] = spanStats[digit]!['currentMiss']! + 1;
          spanStats[digit]!['currentConsecutive'] = 0;
          if (spanStats[digit]!['currentMiss']! > spanStats[digit]!['maxMiss']!) {
            spanStats[digit]!['maxMiss'] = spanStats[digit]!['currentMiss']!;
          }
        }
      }
    }
    stats['跨度'] = spanStats;

    return stats;
  }

  static Map<String, dynamic> calculateAllPositionTableData(List<DrawRecord> draws) {
    final reversedDraws = draws.reversed.toList();
    final tableData = <Map<String, dynamic>>[];

    for (var i = 0; i < reversedDraws.length; i++) {
      final draw = reversedDraws[i];
      if (draw.numbers.length == 3) {
        final digits = [
          int.parse(draw.numbers[0]),
          int.parse(draw.numbers[1]),
          int.parse(draw.numbers[2]),
        ];

        tableData.add({
          'issue': draw.issue,
          'numbers': draw.numbers,
          'digits': digits,
          'sumValue': draw.sumValue,
          'span': draw.span,
          'formType': draw.formType,
          'sumTail': draw.sumValue % 10,
          'sizeOddEven': digits.map((d) => {'size': d >= 5 ? '大' : '小', 'oddEven': d % 2 == 0 ? '偶' : '奇'}).toList(),
          'route': digits.map((d) => d % 3).toList(),
        });
      }
    }

    return {
      'tableData': tableData,
      'totalCount': tableData.length,
    };
  }

  static Map<String, dynamic> calculatePositionTableData(List<DrawRecord> draws) {
    final positions = ['百位', '十位', '个位'];
    final posColors = ['red', 'blue', 'pink'];

    // 先过滤有效数据
    final validDraws = draws.where((d) => d.numbers.length == 3).toList();

    // 计算遗漏值：从最新期往最旧期计算，然后反转与显示顺序对应
    // 显示顺序是 旧→新（从上到下），所以遗漏值需要预处理
    final missHistory = List.generate(3, (_) => <List<int>>[]);
    final missCounters = List.generate(3, (_) => List<int>.filled(10, 0));

    // 和尾、跨度遗漏历史
    final sumTailMissHistory = <List<int>>[];
    final spanMissHistory = <List<int>>[];
    final sumTailMissCounter = List<int>.filled(10, 0);
    final spanMissCounter = List<int>.filled(10, 0);

    // 从最新期到最旧期遍历（draws 是从新到旧）
    for (final draw in validDraws) {
      final digits = [
        int.parse(draw.numbers[0]),
        int.parse(draw.numbers[1]),
        int.parse(draw.numbers[2]),
      ];
      final sumTail = draw.sumValue % 10;
      final span = draw.span;

      for (var pos = 0; pos < 3; pos++) {
        // 记录当前遗漏状态
        missHistory[pos].add(List<int>.from(missCounters[pos]));

        // 更新遗漏计数器
        for (var d = 0; d <= 9; d++) {
          if (d == digits[pos]) {
            missCounters[pos][d] = 0;
          } else {
            missCounters[pos][d]++;
          }
        }
      }

      // 和尾遗漏
      sumTailMissHistory.add(List<int>.from(sumTailMissCounter));
      for (var d = 0; d <= 9; d++) {
        if (d == sumTail) {
          sumTailMissCounter[d] = 0;
        } else {
          sumTailMissCounter[d]++;
        }
      }

      // 跨度遗漏
      spanMissHistory.add(List<int>.from(spanMissCounter));
      for (var d = 0; d <= 9; d++) {
        if (d == span) {
          spanMissCounter[d] = 0;
        } else {
          spanMissCounter[d]++;
        }
      }
    }

    // 现在历史数据是从新到旧的顺序，需要反转为从旧到新，与表格显示一致
    for (var pos = 0; pos < 3; pos++) {
      missHistory[pos] = missHistory[pos].reversed.toList();
    }
    final reversedSumTailMiss = sumTailMissHistory.reversed.toList();
    final reversedSpanMiss = spanMissHistory.reversed.toList();

    // 构建表格数据（从旧到新）
    final reversedDraws = validDraws.reversed.toList();
    final tableData = <Map<String, dynamic>>[];

    for (var i = 0; i < reversedDraws.length; i++) {
      final draw = reversedDraws[i];
      final digits = [
        int.parse(draw.numbers[0]),
        int.parse(draw.numbers[1]),
        int.parse(draw.numbers[2]),
      ];

      final posData = <String, dynamic>{};
      final posMissData = <String, List<int>>{};

      for (var pos = 0; pos < 3; pos++) {
        posData[positions[pos]] = {
          'digit': digits[pos],
          'color': posColors[pos],
        };
        posMissData[positions[pos]] = missHistory[pos][i];
      }

      tableData.add({
        'issue': draw.issue,
        'numbers': draw.numbers,
        'posData': posData,
        'posMissData': posMissData,
        'sumValue': draw.sumValue,
        'span': draw.span,
        'formType': draw.formType,
        'sumTail': draw.sumValue % 10,
        'sumTailMiss': reversedSumTailMiss[i],
        'spanMiss': reversedSpanMiss[i],
      });
    }

    return {
      'tableData': tableData,
      'totalCount': tableData.length,
    };
  }
}
