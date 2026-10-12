
import '../constants/play_types.dart';
import 'batch_parser.dart';
import 'keyword_scan_result.dart';

class KeywordRuleScanner {
  static final RegExp _geRegex = RegExp(r'各\s*(\d+(?:\.\d+)?)');
  static final RegExp _gongRegex = RegExp(r'共\s*(\d+(?:\.\d+)?)');
  static final RegExp _numberRegex = RegExp(r'\d{2,}');
  static final RegExp _separatorRegex = RegExp(r'[\s,，、;；|]+');
  static final RegExp _feiContextRegex = RegExp(r'[\d\s,，、;；|]');

  static const Set<String> _nonTermChars = {
    '机', '天', '镖', '行', '速', '船', '翔', '跃', '奔',
    '鸟', '虫', '鱼', '龙', '虎', '狼', '狐', '猫', '狗',
    '鼠', '蛇', '蛾', '碟', '盘', '弹', '逝', '舞', '檐',
    '鹰', '鸿', '雁', '毛', '沙', '灾', '腿', '吻', '针',
    '雪', '雨', '云', '霞', '虹', '光', '箭', '刀',
  };

  static KeywordScanResult scan({required String input, int lotteryType = 1}) {
    try {
      final trimmed = input.trim();
      if (trimmed.isEmpty) return KeywordScanResult.empty;

      final hasShuangfei = trimmed.contains('双飞');
      final feiInTerm = !hasShuangfei && isFeiInTermContext(trimmed);
      final hasFeiKeyword = hasShuangfei || feiInTerm;
      final hasAmountExpr = _geRegex.hasMatch(trimmed) || _gongRegex.hasMatch(trimmed);

      if (!hasFeiKeyword && !hasAmountExpr) {
        return KeywordScanResult.empty;
      }

      String numbersPart = trimmed;
      String? matchedKeyword;

      if (hasShuangfei) {
        numbersPart = numbersPart.replaceAll('双飞', ' ');
        matchedKeyword = '双飞';
      } else if (feiInTerm) {
        numbersPart = _removeFeiKeyword(numbersPart);
        matchedKeyword = '飞';
      }

      numbersPart = numbersPart.replaceAll(_geRegex, ' ');
      numbersPart = numbersPart.replaceAll(_gongRegex, ' ');

      final tokens = numbersPart.split(_separatorRegex).where((t) => t.isNotEmpty).toList();
      final numbers = <String>[];
      for (final token in tokens) {
        final matches = _numberRegex.allMatches(token);
        for (final match in matches) {
          numbers.add(match.group(0)!);
        }
      }

      if (numbers.isEmpty) {
        return KeywordScanResult(
          hit: false,
          missReason: '未提取到有效号码',
          matchedKeyword: matchedKeyword,
        );
      }

      final betCount = numbers.length;
      final amountExpr = parseAmountExpression(trimmed, betCount);

      final items = <ParsedItem>[];
      for (final number in numbers) {
        String playTypeCode;

        if (hasFeiKeyword) {
          final subPlay = determineShuangfeiSubPlay(number);
          playTypeCode = subPlay ?? 'shuangfei_g6';
        } else {
          if (number.length == 3 && _hasDuplicateDigit(number)) {
            playTypeCode = 'group3';
          } else {
            playTypeCode = 'single';
          }
        }

        final config = _getPlayTypeConfig(playTypeCode);
        if (config == null) continue;

        double multiplier = 1.0;
        if (amountExpr != null) {
          multiplier = convertToMultiplier(amountExpr.perBetAmount, config.baseAmount);
        }

        items.add(ParsedItem(
          number: number,
          playType: playTypeCode,
          playTypeName: config.name,
          multiplier: multiplier,
          color: config.color,
          baseAmount: config.baseAmount,
          lotteryType: lotteryType,
        ));
      }

      if (items.isEmpty) {
        return KeywordScanResult(
          hit: false,
          missReason: '号码无法匹配有效玩法',
          matchedKeyword: matchedKeyword,
        );
      }

      return KeywordScanResult(
        hit: true,
        items: items,
        matchedKeyword: matchedKeyword,
      );
    } catch (e) {
      return KeywordScanResult(
        hit: false,
        missReason: '扫描异常: $e',
      );
    }
  }

  static String? determineShuangfeiSubPlay(String number) {
    if (number.length != 3) return null;
    if (_hasDuplicateDigit(number)) return 'shuangfei_g3';
    return 'shuangfei_g6';
  }

  static AmountExpression? parseAmountExpression(String input, int betCount) {
    final geMatch = _geRegex.firstMatch(input);
    if (geMatch != null) {
      final amount = double.tryParse(geMatch.group(1)!) ?? 0.0;
      if (amount > 0) {
        return AmountExpression(perBetAmount: amount, expression: '各${geMatch.group(1)}');
      }
    }
    final gongMatch = _gongRegex.firstMatch(input);
    if (gongMatch != null) {
      final totalAmount = double.tryParse(gongMatch.group(1)!) ?? 0.0;
      if (totalAmount > 0 && betCount > 0) {
        return AmountExpression(
          perBetAmount: totalAmount / betCount,
          expression: '共${gongMatch.group(1)}',
        );
      }
    }
    return null;
  }

  static double convertToMultiplier(double perBetAmount, double baseAmount) {
    if (baseAmount <= 0) return 1.0;
    return perBetAmount / baseAmount;
  }

  static bool isFeiInTermContext(String input) {
    for (int i = 0; i < input.length; i++) {
      if (input[i] == '飞') {
        if (i > 0 && input[i - 1] == '双') continue;
        if (i + 1 < input.length) {
          final nextChar = input[i + 1];
          if (_feiContextRegex.hasMatch(nextChar)) {
            return true;
          }
          if (!_nonTermChars.contains(nextChar)) {
            return true;
          }
        } else {
          return true;
        }
      }
    }
    return false;
  }

  static String _removeFeiKeyword(String input) {
    final buffer = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      if (input[i] == '飞') {
        if (i > 0 && input[i - 1] == '双') {
          buffer.write(input[i]);
          continue;
        }
        if (i + 1 < input.length) {
          final nextChar = input[i + 1];
          if (_feiContextRegex.hasMatch(nextChar) || !_nonTermChars.contains(nextChar)) {
            buffer.write(' ');
            continue;
          }
        } else {
          buffer.write(' ');
          continue;
        }
      }
      buffer.write(input[i]);
    }
    return buffer.toString();
  }

  static bool _hasDuplicateDigit(String number) {
    if (number.length < 2) return false;
    final chars = number.split('');
    return chars.toSet().length < chars.length;
  }

  static PlayTypeConfig? _getPlayTypeConfig(String code) {
    for (final pt in PlayTypes.all) {
      if (pt.code == code) return pt;
    }
    return null;
  }
}