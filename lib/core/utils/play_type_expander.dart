import 'package:flutter/material.dart';
import '../constants/play_types.dart';
import 'batch_parser.dart';

/// 玩法自动转直选展开器
/// 将所有玩法(除沾边zbl和直选single)展开为具体的直选排列，均分金额
class PlayTypeExpander {

  /// 不参与转换的玩法前缀
  static const Set<String> _excludedPrefixes = {'zbl_g6_', 'zbl_g3_'};
  static const Set<String> _excludedCodes = {'single', 'zbl_g6_all', 'zbl_g3_all'};

  /// 判断玩法是否需要转换
  static bool shouldConvert(String playType) {
    if (_excludedCodes.contains(playType)) return false;
    for (final prefix in _excludedPrefixes) {
      if (playType.startsWith(prefix)) return false;
    }
    return true;
  }

  /// 组选类玩法(组三/组六/双飞)：转换直选时用赔率换算(不除注数)
  /// 其余直选级玩法(复式/定位/跨度/和数等)用均分
  static bool _isGroupToSingle(String playType) {
    if (playType == 'group3' || playType == 'group6') return true;
    if (playType == 'shuangfei_g3' || playType == 'shuangfei_g6') return true;
    // g3_N / g6_N (不含担拖 g3_dt/g6_dt)
    if (RegExp(r'^(g3|g6)_\d+$').hasMatch(playType)) return true;
    return false;
  }

  /// 批量转换：对所有需要转直选的ParsedItem进行展开
  /// singleBaseAmount: 直选玩法的基础金额(从玩法金额设置获取)
  static List<ParsedItem> convertItems(List<ParsedItem> items, {double singleBaseAmount = 2.0}) {
    final result = <ParsedItem>[];
    for (final item in items) {
      if (!shouldConvert(item.playType)) {
        result.add(item);
        continue;
      }
      // 计算原始总金额
      final totalAmount = item.multiplier * item.baseAmount;
      if (totalAmount <= 0) {
        result.add(item);
        continue;
      }
      // 展开为直选排列
      final permutations = expandToPermutations(item);
      if (permutations.isEmpty || permutations.length == 1 && item.playType == 'single') {
        result.add(item);
        continue;
      }
      final count = permutations.length;
      // 组选类玩法(组三/组六/双飞)按赔率换算每注倍数(不除注数，赔率比×注数≈1天然守恒)
      // 其余直选级玩法(复式/定位/跨度/和数等)按均分
      final newMultiplier = _isGroupToSingle(item.playType)
          ? BatchParser.convertToSingleMult(item.playType, totalAmount)
          : totalAmount / (count * singleBaseAmount);
      final singleConfig = PlayTypes.getByCode('single')!;
      for (final num in permutations) {
        result.add(ParsedItem(
          number: num,
          playType: 'single',
          playTypeName: '直选',
          multiplier: newMultiplier,
          color: singleConfig.color,
          baseAmount: singleBaseAmount,
          isMultiplierCustomized: true,
          lotteryType: item.lotteryType,
        ));
      }
    }
    return result;
  }

  /// 根据玩法类型展开为所有直选排列号码
  static List<String> expandToPermutations(ParsedItem item) {
    final code = item.playType;

    // 转圈玩法已在BatchParser中展开为单条直选记录，只需改playType
    if (code.startsWith('zq6_') || code.startsWith('zq3_')) {
      return [item.number]; // number已是具体3位排列如"223"
    }

    // 基础组三: 112 → [112, 121, 211]
    if (code == 'group3') {
      return _permute3WithDup(item.number);
    }

    // 基础组六: 358 → [358, 385, 538, 583, 835, 853]
    if (code == 'group6') {
      return _permute(item.number.split(''));
    }

    // N码组三: g3_2, g3_3, ..., g3_all
    if (code.startsWith('g3_') && !code.contains('dt')) {
      final digits = code == 'g3_all'
          ? ['0','1','2','3','4','5','6','7','8','9']
          : item.number.split('').toSet().toList()..sort();
      return _expandG3N(digits);
    }

    // N码组六: g6_4, g6_5, ..., g6_all
    if (code.startsWith('g6_') && !code.contains('dt')) {
      final digits = code == 'g6_all'
          ? ['0','1','2','3','4','5','6','7','8','9']
          : item.number.split('').toSet().toList()..sort();
      return _expandG6N(digits);
    }

    // 胆拖组三: g3_dt2, ..., g3_dt9
    if (code.startsWith('g3_dt')) {
      final parts = item.number.split(':');
      if (parts.length != 2) return [item.number];
      final dan = parts[0];
      // 从拖码中排除胆码，避免生成豹子号码
      final tuo = parts[1].split('').toSet().where((d) => d != dan).toList();
      return _expandG3Dt(dan, tuo);
    }

    // 胆拖组六: g6_dt2, ..., g6_dt9
    if (code.startsWith('g6_dt')) {
      final parts = item.number.split(':');
      if (parts.length != 2) return [item.number];
      final dan = parts[0];
      // 从拖码中排除胆码，避免重复
      final tuo = parts[1].split('').toSet().where((d) => d != dan).toList();
      return _expandG6Dt(dan, tuo);
    }

    // 双飞对子: shuangfei_g3
    if (code == 'shuangfei_g3') {
      final digits = item.number.replaceAll(RegExp(r'[^0-9]'), '').split('').toSet().toList()..sort();
      if (digits.length == 1) {
        // 双飞对子(如 22)：展开 ddX、dXd、Xdd (X≠d)，共 27 注直选
        final d = digits[0];
        final result = <String>[];
        for (var x = 0; x <= 9; x++) {
          if (x == int.parse(d)) continue;
          result.add('$d$d$x');
          result.add('$d$x$d');
          result.add('$x$d$d');
        }
        return result;
      }
      return _expandG3N(digits);
    }

    // 双飞组六: shuangfei_g6
    if (code == 'shuangfei_g6') {
      final rawDigits = item.number.replaceAll(RegExp(r'[^0-9]'), '');
      final digitSet = rawDigits.split('').toSet().toList()..sort();
      if (digitSet.length <= 3) {
        // 2码或3码双飞组六
        if (digitSet.length == 2) {
          // 组六号码包含这2码 → 第3码遍历其他8个数字
          final allDigits = ['0','1','2','3','4','5','6','7','8','9'];
          final otherDigits = allDigits.where((d) => !digitSet.contains(d)).toList();
          final result = <String>[];
          for (final third in otherDigits) {
            final combo = [...digitSet, third];
            result.addAll(_permute(combo));
          }
          return result;
        }
        // 3码 → 恰好就是组六全排列
        return _permute(digitSet);
      }
      // 更多码 → 组六号码包含所有指定码 → 不可能(组六只有3位)
      // 按当前check逻辑: betDigits.every(drawDigits.contains) → 4+码不可能中奖
      return [];
    }

    // 豹子直选: baozi_single → 1注(已是直选)
    if (code == 'baozi_single') {
      return [item.number];
    }

    // 豹子全包: baozi_all → 10注
    if (code == 'baozi_all') {
      return ['000','111','222','333','444','555','666','777','888','999'];
    }

    // 复式: fs_3, ..., fs_all
    if (code.startsWith('fs_')) {
      final digits = code == 'fs_all'
          ? ['0','1','2','3','4','5','6','7','8','9']
          : item.number.split('').toSet().toList()..sort();
      return _expandFsN(digits);
    }

    // 独胆: dan → 单胆271注，多胆为"同时包含所有胆码"的号码
    if (code == 'dan') {
      final digits = item.number.replaceAll(RegExp(r'[^0-9]'), '').split('').toSet().toList();
      if (digits.isEmpty) return [item.number];
      return _expandDanMulti(digits);
    }

    // 一码定位: pos1 → 100注
    if (code == 'pos1') {
      final parts = item.number.split(',');
      if (parts.length != 2) return [item.number];
      return _expandPos1(parts[0], parts[1]);
    }

    // 二码定位: pos2 → 10注
    if (code == 'pos2') {
      final parts = item.number.split(',');
      if (parts.length != 2) return [item.number];
      return _expandPos2(parts[0], parts[1]);
    }

    // 跨度: span0~span9
    if (code.startsWith('span')) {
      final spanVal = int.tryParse(code.replaceAll('span', '')) ?? 0;
      return _expandSpan(spanVal);
    }

    // 和数: sum_0~sum_27
    if (code.startsWith('sum_')) {
      final sumVal = int.tryParse(code.replaceAll('sum_', '')) ?? 0;
      return _expandSum(sumVal);
    }

    // 大小: bigsmall
    if (code == 'bigsmall') {
      if (item.number != '大' && item.number != '小') return [item.number];
      return _expandBigSmall(item.number);
    }

    // 单双: oddeven
    if (code == 'oddeven') {
      if (item.number != '单' && item.number != '双') return [item.number];
      return _expandOddEven(item.number);
    }

    // 其他未识别玩法 → 不转换
    return [item.number];
  }

  // ========== 展开算法 ==========

  /// 3个数字的全排列(所有不同)
  static List<String> _permute(List<String> digits) {
    if (digits.length <= 1) return [digits.join()];
    final result = <String>[];
    for (var i = 0; i < digits.length; i++) {
      final rest = [...digits.sublist(0, i), ...digits.sublist(i + 1)];
      for (final perm in _permute(rest)) {
        result.add(digits[i] + perm);
      }
    }
    return result;
  }

  /// 组三排列(有重复数字，去重排列) — 3!/2! = 3种
  static List<String> _permute3WithDup(String number) {
    if (number.length != 3) return [number];
    final chars = number.split('');
    // 找出哪个数字重复了
    final seen = <String, int>{};
    for (final c in chars) {
      seen[c] = (seen[c] ?? 0) + 1;
    }
    // 生成排列并去重
    final result = <String>{};
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        for (var k = 0; k < 3; k++) {
          if (i != j && j != k && i != k) {
            result.add('${chars[i]}${chars[j]}${chars[k]}');
          }
        }
      }
    }
    return result.toList();
  }

  /// 从N个数字选K个的组合
  static List<List<String>> _combinations(List<String> digits, int k) {
    if (k == 0) return [[]];
    if (digits.length < k) return [];
    final result = <List<String>>[];
    for (var i = 0; i <= digits.length - k; i++) {
      final rest = digits.sublist(i + 1);
      for (final combo in _combinations(rest, k - 1)) {
        result.add([digits[i], ...combo]);
      }
    }
    return result;
  }

  /// 组三N码展开: C(N,2) × 6注
  static List<String> _expandG3N(List<String> digits) {
    final result = <String>[];
    for (final combo in _combinations(digits, 2)) {
      final a = combo[0];
      final b = combo[1];
      // 对子a+单b
      result.addAll(['$a$a$b', '$a$b$a', '$b$a$a']);
      // 对子b+单a
      result.addAll(['$b$b$a', '$b$a$b', '$a$b$b']);
    }
    return result;
  }

  /// 组六N码展开: C(N,3) × 6注
  static List<String> _expandG6N(List<String> digits) {
    final result = <String>[];
    for (final combo in _combinations(digits, 3)) {
      result.addAll(_permute(combo));
    }
    return result;
  }

  /// 胆拖组三展开: 6M注(M=拖码数)
  static List<String> _expandG3Dt(String dan, List<String> tuo) {
    final result = <String>[];
    for (final t in tuo) {
      // 胆×2 + 拖×1
      result.addAll(['$dan$dan$t', '$dan$t$dan', '$t$dan$dan']);
      // 胆×1 + 拖×2
      result.addAll(['$dan$t$t', '$t$dan$t', '$t$t$dan']);
    }
    return result;
  }

  /// 胆拖组六展开: C(M,2) × 6注
  static List<String> _expandG6Dt(String dan, List<String> tuo) {
    final result = <String>[];
    for (final combo in _combinations(tuo, 2)) {
      final triple = [dan, ...combo];
      result.addAll(_permute(triple));
    }
    return result;
  }

  /// 复式N码展开: N³注(每位从digitSet选1个)
  static List<String> _expandFsN(List<String> digits) {
    final result = <String>[];
    for (final a in digits) {
      for (final b in digits) {
        for (final c in digits) {
          result.add('$a$b$c');
        }
      }
    }
    return result;
  }

  /// 独胆展开: 所有同时包含指定数字集合的三位数
  /// 单胆: 271注；双胆: 54注；三胆: 6注
  static List<String> _expandDanMulti(List<String> digits) {
    final result = <String>[];
    for (var a = 0; a <= 9; a++) {
      for (var b = 0; b <= 9; b++) {
        for (var c = 0; c <= 9; c++) {
          final num = '$a$b$c';
          // 所有胆码都必须出现在号码中
          if (digits.every((d) => num.contains(d))) {
            result.add(num);
          }
        }
      }
    }
    return result;
  }

  /// 一码定位展开: 100注(固定1位)
  static List<String> _expandPos1(String pos, String digit) {
    final idx = pos == '百位' ? 0 : (pos == '十位' ? 1 : 2);
    // digit应为单字符，取第一位确保健壮性
    final d = digit.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return ['$pos,$digit'];
    final fixedDigit = d[0];
    final result = <String>[];
    for (var a = 0; a <= 9; a++) {
      for (var b = 0; b <= 9; b++) {
        final digits = <String>['0', '0', '0'];
        digits[idx] = fixedDigit;
        final otherIdxs = [0, 1, 2].where((i) => i != idx).toList();
        digits[otherIdxs[0]] = '$a';
        digits[otherIdxs[1]] = '$b';
        result.add(digits.join());
      }
    }
    return result;
  }

  /// 二码定位展开: 10注(固定2位)
  static List<String> _expandPos2(String pos, String twoDigits) {
    final result = <String>[];
    if (twoDigits.length != 2) return [pos + ',' + twoDigits];

    final d1 = twoDigits[0];
    final d2 = twoDigits[1];

    List<int> fixedIdxs;
    int freeIdx;
    if (pos == '前两位') {
      fixedIdxs = [0, 1];
      freeIdx = 2;
    } else if (pos == '后两位') {
      fixedIdxs = [1, 2];
      freeIdx = 0;
    } else { // 首尾
      fixedIdxs = [0, 2];
      freeIdx = 1;
    }

    for (var v = 0; v <= 9; v++) {
      final digits = <String>['0', '0', '0'];
      digits[fixedIdxs[0]] = d1;
      digits[fixedIdxs[1]] = d2;
      digits[freeIdx] = '$v';
      result.add(digits.join());
    }
    return result;
  }

  /// 跨度展开: 所有满足max-min=S的三位数
  static List<String> _expandSpan(int spanVal) {
    final result = <String>[];
    for (var a = 0; a <= 9; a++) {
      for (var b = 0; b <= 9; b++) {
        for (var c = 0; c <= 9; c++) {
          final maxVal = [a, b, c].reduce((x, y) => x > y ? x : y);
          final minVal = [a, b, c].reduce((x, y) => x < y ? x : y);
          if (maxVal - minVal == spanVal) {
            result.add('$a$b$c');
          }
        }
      }
    }
    return result;
  }

  /// 和数展开: 所有满足a+b+c=S的三位数
  static List<String> _expandSum(int sumVal) {
    final result = <String>[];
    for (var a = 0; a <= 9; a++) {
      for (var b = 0; b <= 9; b++) {
        final c = sumVal - a - b;
        if (c >= 0 && c <= 9) {
          result.add('$a$b$c');
        }
      }
    }
    return result;
  }

  /// 大小展开: sum>=14(大) 或 sum<=13(小)
  static List<String> _expandBigSmall(String choice) {
    final result = <String>[];
    final isBig = choice == '大';
    for (var a = 0; a <= 9; a++) {
      for (var b = 0; b <= 9; b++) {
        for (var c = 0; c <= 9; c++) {
          final sum = a + b + c;
          if (isBig && sum >= 14 || !isBig && sum <= 13) {
            result.add('$a$b$c');
          }
        }
      }
    }
    return result;
  }

  /// 单双展开: sum为奇(单) 或 sum为偶(双)
  static List<String> _expandOddEven(String choice) {
    final result = <String>[];
    final isOdd = choice == '单';
    for (var a = 0; a <= 9; a++) {
      for (var b = 0; b <= 9; b++) {
        for (var c = 0; c <= 9; c++) {
          final sum = a + b + c;
          if (isOdd && sum % 2 == 1 || !isOdd && sum % 2 == 0) {
            result.add('$a$b$c');
          }
        }
      }
    }
    return result;
  }
}
