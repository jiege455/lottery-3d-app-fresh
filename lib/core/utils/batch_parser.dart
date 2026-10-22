import '../constants/play_types.dart';
import 'package:flutter/material.dart';
import 'chinese_slang_preprocessor.dart';
import '../../services/ocr_service.dart';
import '../../models/custom_parse_rule.dart';

class ParsedItem {
  final String number;
  String playType;
  String playTypeName;
  double multiplier;
  Color color;
  double baseAmount;
  bool isMultiplierCustomized;
  int lotteryType;

  ParsedItem({
    required this.number,
    required this.playType,
    required this.playTypeName,
    this.multiplier = 1.0,
    required this.color,
    this.baseAmount = 2.0,
    this.isMultiplierCustomized = false,
    this.lotteryType = 1,
  });
}

class BatchParser {
  static const int previewMax = 50;
  static const Set<String> separators = {',', ';', '\t', '，', '；', '、', '|'};

  // 全局赔率表：playTypeCode → 1元赔率（用于赔率换算）
  // 调用方在使用parse()前应先调用setOddsMap()设置当前玩法的赔率
  static Map<String, double> _oddsMap = {};
  // 全局本金表：playTypeCode → 本金（2或10）
  static Map<String, double> _baseAmountMap = {};
  // 直选1元赔率（默认925）
  static double _singleOddsPerYuan = 925.0;

  /// 设置当前玩法的赔率和本金数据
  /// [oddsMap] playTypeCode → 1元赔率（如组三=305, 组六=152.5, 双飞=16.5）
  /// [baseAmountMap] playTypeCode → 本金（2或10）
  /// [singleOddsPerYuan] 直选1元赔率（默认925）
  static void setOddsMap({
    required Map<String, double> oddsMap,
    required Map<String, double> baseAmountMap,
    double singleOddsPerYuan = 925.0,
  }) {
    _oddsMap = oddsMap;
    _baseAmountMap = baseAmountMap;
    _singleOddsPerYuan = singleOddsPerYuan;
  }

  /// 获取玩法的1元赔率（无配置时返回0）
  static double _getPlayOddsPerYuan(String playTypeCode) {
    return _oddsMap[playTypeCode] ?? 0.0;
  }

  /// 获取玩法的本金（无配置时返回2）
  static double _getBaseAmount(String playTypeCode) {
    return _baseAmountMap[playTypeCode] ?? 2.0;
  }

  /// 赔率换算：把"投入金额"换算为"等效直选每注倍数"
  /// 公式：等效直选每注金额 = 投入金额 × 玩法1元赔率 / 直选1元赔率
  ///      等效直选每注倍数 = 等效直选每注金额 / 直选本金(2元)
  /// 转圈/沾边类不换算，直接返回原倍数
  static double convertToSingleMult(String playTypeCode, double totalAmount) {
    // 转圈/沾边类不换算
    if (playTypeCode.startsWith('zq') || playTypeCode.startsWith('zbl')) {
      return totalAmount / 2.0;  // 直接转倍数
    }
    final playOdds = _getPlayOddsPerYuan(playTypeCode);
    if (playOdds == 0) {
      return totalAmount / 2.0;  // 无赔率数据时按金额/2转倍数
    }
    // 等效直选每注金额
    final perBetAmount = totalAmount * playOdds / _singleOddsPerYuan;
    // 等效直选每注倍数（直选每注2元）
    return perBetAmount / 2.0;
  }

  static String _normalizeSeparators(String text) {
    var result = text;
    for (final sep in separators) {
      result = result.replaceAll(sep, ',');
    }
    result = result.replaceAll(RegExp(r'(?<=\d)[-—–](?=\d)'), ',');
    result = result.replaceAll(RegExp(r'(?<=\d)/'), ',');
    result = result.replaceAll(RegExp(r'(?<=\d{3})\.(?=\d)'), ',');
    result = result.replaceAll(RegExp(r"(?<=\d)'(?=\d)"), ',');
    result = result.replaceAll(RegExp(r'[\s\u3000]+'), ',');
    // 兜底：保留数字/中文/字母/乘号，其余所有符号全转为逗号
    result = result.replaceAll(RegExp(r'[^0-9a-zA-Z\u4e00-\u9fff\u3400-\u4dbf*\u00d7xX,]'), ',');
    // 合并连续逗号
    result = result.replaceAll(RegExp(r',,+'), ',');
    return result;
  }
  static final RegExp _multiplierRegex = RegExp(r'[*×xX](\d+\.?\d*)$');

  static final Map<String, String> _prefixLookup = () {
    final map = <String, String>{};
    for (final pt in PlayTypes.all) {
      map['${pt.name}:'] = pt.code;
      map['${pt.name}：'] = pt.code;
    }
    for (var i = 0; i <= 9; i++) {
      map['${i}跨'] = 'span$i';
      map['${i}跨：'] = 'span$i';
    }
    map['组选'] = 'group_auto';
    map['组选：'] = 'group_auto';
    map['豹子'] = 'baozi_single';
    map['豹子：'] = 'baozi_single';
    map['豹子:'] = 'baozi_single';
    return map;
  }();

  static final RegExp _posCompositeRegex = RegExp(r'百位?[\s：:，,、]*([\d，,、]+).*?十位?[\s：:，,、]*([\d，,、]+).*?个位?[\s：:，,、]*([\d，,、]+)', dotAll: true);

  static final RegExp _numGroupSuffixRegex = RegExp(r'^(\d{2,9})\s*组([六三63])?\s*([*×xX]?\d*\.?\d*)\s*(米|元)?$');

  static final RegExp _singleGroupSuffixRegex = RegExp(r'([一二两三四五六七八九十\d]*)[单直]([一二两三四五六七八九十\d]*)组\s*$');

  static final RegExp _singleGroupGeSuffixRegex = RegExp(r'直组各([一二两三四五六七八九十\d]*)(倍|元)?\s*$');

  static final RegExp _groupGeSuffixRegex = RegExp(r'各([一二两三四五六七八九十\d]*)(倍|元)?\s*$');

  static final RegExp _groupEntryRegex = RegExp(r'(\d{2,9})\s*组([六三63])');

  static final RegExp _danTuoRegex = RegExp(r'^(\d)\s*拖\s*([\d\s,，]+?)\s*组([六三63])\s*([*×xX]?\d*\.?\d*)\s*(米|元)?[。，,.\s]*$');

  static final RegExp _shuangFeiRegex = RegExp(r'^双飞\s*(\d{2})\s*([*×xX]?\d*\.?\d*)\s*(米|元)?$');

  // 双飞多组：匹配"双飞12 23 34"或"双飞12*5 23"（多组2位数）
  static final RegExp _shuangFeiMultiRegex = RegExp(r'^双飞\s*(\d.*)$');

  static final RegExp _zhuanQuanRegex = RegExp(r'^(\d{2,10})\s*转圈组([六三63])\s*([*×xX]?\d*\.?\d*)\s*(倍|米|元)?$');

  static final RegExp _zhanBianRegex = RegExp(r'^(\d{1,7})\s*沾边组([六三63])\s*([*×xX]?\d*\.?\d*)\s*(倍|米|元)?$');

  // 多码粘连后缀格式: 450382-049862各组六40 组三 10元
  static final RegExp _nCodeStickyRegex = RegExp(r'^(\d{4,9}|全包|0123456789)(?:\s*-\s*(\d{4,9}|全包|0123456789))?\s*各?组([六三63])\s*(\d+(?:\.\d+)?)\s*(?:元|块|米)?\s*(?:组([六三63])\s*(\d+(?:\.\d+)?)\s*(?:元|块|米)?)?$');

  // 多码金额对格式: 450382 40x10
  static final RegExp _nCodeAmountPairRegex = RegExp(r'^(全包|\d{4,9}|0123456789)\s+(\d+(?:\.\d+)?)\s*[xX×]\s*(\d+(?:\.\d+)?)$');

  static int? _parseChineseNum(String s) {
    if (s.isEmpty) return 1;
    const cnMap = {'一': 1, '二': 2, '两': 2, '三': 3, '四': 4, '五': 5, '六': 6, '七': 7, '八': 8, '九': 9, '十': 10};
    if (cnMap.containsKey(s)) return cnMap[s];
    return int.tryParse(s);
  }

  static const List<String> _validChineseKeywords = [
    '转圈组六全包', '转圈组三全包',
    '沾边组六', '沾边组三',
    '转圈直选组六', '转圈直选组三',  // 转圈直选组六/组三：号码展开为全排列直选
    '转圈组六', '转圈组三', '转圈直选', '直组各',
    '双飞对子', '双飞组六',
    '豹子直选', '豹子全包',
    '一码定位', '二码定位', '两码定位',
    '复式全包', '组三全包', '组六全包',
    '前两位', '后两位', '前两码', '后两码', // 兼容"位"和"码"两种说法
    '直选', '组三', '组六', '组3', '组6', '独胆',  // 组3/组6: 数字形式的组三/组六，避免过滤时丢失"组"字
    '复式', '复试',  // 复试=复式别名
    '和数', '和值',  // 和值：支持多值输入（和值5 6 7）
    '组选',
    '豹子',
    '大小', '单双',
    '百位', '十位', '个位',
    '首尾',
    '大', '小', '单', '双',
    '跨',
    '百', '十', '个',
    '各', '元', '福', '体',
    '全包',
    // 以下为"X码"位数词，用于口语化前缀识别（如"两码组三"、"四码组六"）
    '两码', '二码', '三码', '四码', '五码', '六码', '七码', '八码', '九码',
    '胆', '拖',
  ];

  static final Set<String> _wholeLineNoNumberCodes = {
    'bigsmall', 'oddeven',
    'span0', 'span1', 'span2', 'span3', 'span4',
    'span5', 'span6', 'span7', 'span8', 'span9',
  };

  static final List<String> _prefixKeywordsSorted = () {
    final set = <String>{};
    for (final pt in PlayTypes.all) {
      if (_wholeLineNoNumberCodes.contains(pt.code)) continue;
      set.add(pt.name);
    }
    set.add('组选');
    set.add('豹子');
    return set.toList()..sort((a, b) => b.length.compareTo(a.length));
  }();

  static bool _isChineseChar(String char) {
    final code = char.codeUnitAt(0);
    return (code >= 0x4e00 && code <= 0x9fff) ||
        (code >= 0x3400 && code <= 0x4dbf) ||
        (code >= 0x20000 && code <= 0x2a6df);
  }

  static String _filterUnrecognizedChinese(String line) {
    final result = StringBuffer();
    var i = 0;
    while (i < line.length) {
      if (!_isChineseChar(line[i])) {
        result.write(line[i]);
        i++;
      } else {
        var matched = false;
        for (final keyword in _validChineseKeywords) {
          if (i + keyword.length <= line.length &&
              line.substring(i, i + keyword.length) == keyword) {
            result.write(keyword);
            i += keyword.length;
            matched = true;
            break;
          }
        }
        if (!matched) {
          final prevChar = result.isNotEmpty ? result.toString()[result.length - 1] : '';
          if (RegExp(r'^\d$').hasMatch(prevChar)) {
            result.write(' ');
          }
          i++;
        }
      }
    }
    return result.toString();
  }

  static String _ensurePrefixColon(String line) {
    for (final prefix in _prefixKeywordsSorted) {
      if (line.startsWith(prefix)) {
        final afterPrefix = line.substring(prefix.length);
        if (afterPrefix.isNotEmpty &&
            !afterPrefix.startsWith(':') &&
            !afterPrefix.startsWith('：')) {
          return '$prefix：$afterPrefix';
        }
        break;
      }
    }
    return line;
  }

  // 全局清洗：去除 OCR/markdown/HTML 噪声、slang 换算（米→元 等）。
  // 不做逐字中文字过滤，供"口语前缀识别"在 _filterUnrecognizedChinese 之前吃到完整文本
  // （使"123 112五组"、"123 112五直"等"数字+中文倍数+组选/直选"格式不被误删）。
  static String _cleanGlobal(String input) {
    var text = ChineseSlangPreprocessor.translate(input);
    text = OcrService.cleanOcrText(text);
    text = text.replaceAll('`', '');
    text = text.replaceAll(RegExp(r'#{1,6}\s*'), ' ');
    text = text.replaceAll(RegExp(r'\*\*(.+?)\*\*'), r'$1');
    text = text.replaceAll(RegExp(r'(?<!\d)\*(?!\d)'), ' ');
    text = text.replaceAll(RegExp(r'<[^>]*>'), ' ');
    text = text.replaceAll('&nbsp;', ' ');
    text = text.replaceAll('&amp;', '&');
    text = text.replaceAll('&lt;', '<');
    text = text.replaceAll('&gt;', '>');
    text = text.replaceAll('&quot;', '"');
    text = text.replaceAll('&#\d+;', ' ');
    return text;
  }

  // 单行"福/体/排列三"前缀处理（清洗与过滤两路共用）
  static String _cleanLinePrefix(String line) {
    var stripped = line.trim();
    // 保留"福"/"体"字符作为彩票类型标记，去掉"彩"和冒号
    stripped = stripped.replaceFirst(RegExp(r'^(福)(彩)?[:：]\s*'), r'$1 ');  // 福:或福彩: → 福
    stripped = stripped.replaceFirst(RegExp(r'^(体)(彩)?[:：]\s*'), r'$1 ');  // 体:或体彩: → 体
    // 排列三前缀仍然去掉（排列三不做彩票类型标记）
    stripped = stripped.replaceFirst(RegExp(r'^排列三[:：]\s*'), '');
    return stripped;
  }

  // 完整预处理：先清洗再做逐字中文字过滤，用于普通 _parseLine 兜底路径
  static String _preprocessInput(String input) {
    final cleaned = _cleanGlobal(input);
    final lines = cleaned.split('\n');
    final processedLines = <String>[];
    for (final line in lines) {
      final stripped = _cleanLinePrefix(line);
      var processed = _filterUnrecognizedChinese(stripped);
      processed = _ensurePrefixColon(processed);
      processedLines.add(processed);
    }
    return processedLines.join('\n');
  }

  // 仅清洗（不做逐字过滤）：供口语前缀识别在过滤前使用，
  // 保留"五组/五直"等中文倍数后缀，使口语正则能看到完整文本。
  static String _cleanOnlyInput(String input) {
    final cleaned = _cleanGlobal(input);
    final lines = cleaned.split('\n');
    return lines.map(_cleanLinePrefix).join('\n');
  }

  static bool _isPosCompositeFormat(String line) {
    final clean = line.replaceAll(_multiplierRegex, '').trim();
    return _posCompositeRegex.hasMatch(clean);
  }

  static List<ParsedItem>? _tryParseMultiLinePosition(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    if (lines.length < 2) return null;

    String? baiLine, shiLine, geLine;
    final otherLines = <String>[];

    for (final line in lines) {
      final trimmed = line.trim();
      if (baiLine == null && RegExp(r'^百位?[\s：:，,、]*\d').hasMatch(trimmed)) {
        baiLine = trimmed;
      } else if (shiLine == null && RegExp(r'^十位?[\s：:，,、]*\d').hasMatch(trimmed)) {
        shiLine = trimmed;
      } else if (geLine == null && RegExp(r'^个位?[\s：:，,、]*\d').hasMatch(trimmed)) {
        geLine = trimmed;
      } else {
        otherLines.add(trimmed);
      }
    }

    if (baiLine == null || shiLine == null || geLine == null) return null;

    final baiDigits = _extractDigitsFromPosLine(baiLine);
    final shiDigits = _extractDigitsFromPosLine(shiLine);
    final geDigits = _extractDigitsFromPosLine(geLine);

    if (baiDigits.isEmpty || shiDigits.isEmpty || geDigits.isEmpty) return null;

    double? mult;
    final posLines = [baiLine, shiLine, geLine].whereType<String>();
    for (final posLine in posLines) {
      final m = _extractMultiplier(posLine);
      if (m != null) mult = m;
    }
    final effectiveDefault = mult ?? defaultMultiplier;

    final compositeStr = '百位${baiDigits.join(',')} 十位${shiDigits.join(',')} 个位${geDigits.join(',')}';
    final items = _parsePosComposite(compositeStr, forcePlayType: forcePlayType, defaultMultiplier: effectiveDefault);

    if (otherLines.isNotEmpty) {
      final otherResult = _tryParseSingleGroupLines(otherLines.join('\n'), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
      if (otherResult != null) {
        items.addAll(otherResult);
      } else {
        final preprocessed = _preprocessInput(otherLines.join('\n'));
        final otherLinesList = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
        for (final line in otherLinesList) {
          final lineItems = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
          items.addAll(lineItems);
        }
      }
    }

    return items;
  }

  static List<String> _extractDigitsFromPosLine(String line) {
    final withoutMult = line.replaceAll(_multiplierRegex, '').trim();
    final digitsOnly = withoutMult.replaceAll(RegExp(r'[^\d]'), '');
    return digitsOnly.split('').toSet().toList()..sort();
  }

  static List<String> _extractThreeDigitNumbers(String text) {
    final parts = <String>[];
    final cleaned = _normalizeSeparators(text);
    for (final part in cleaned.split(',')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      if (RegExp(r'^\d{3}$').hasMatch(trimmed)) {
        parts.add(trimmed);
      } else if (RegExp(r'^\d+$').hasMatch(trimmed) && trimmed.length % 3 == 0 && trimmed.length <= 18) {
        for (var i = 0; i < trimmed.length; i += 3) {
          parts.add(trimmed.substring(i, i + 3));
        }
      }
    }
    return parts;
  }

  static List<ParsedItem>? _tryParseSingleGroupLines(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    final results = <ParsedItem>[];
    final normalLines = <String>[];
    var hasSingleGroup = false;

    for (final line in lines) {
      final trimmed = ChineseSlangPreprocessor.translate(line.trim());

      final geMatch = _singleGroupGeSuffixRegex.firstMatch(trimmed);
      if (geMatch != null) {
        final beforeSuffix = trimmed.substring(0, geMatch.start).trim();
        final rawMult = _parseChineseNum(geMatch.group(1) ?? '') ?? 1;
        final suffixType = geMatch.group(2);
        double mult;
        if (suffixType == '元') {
          final singleConfig = PlayTypes.getByCode('single')!;
          mult = rawMult.toDouble() / singleConfig.baseAmount;
        } else {
          mult = rawMult.toDouble();
        }
        final numbers = _extractThreeDigitNumbers(beforeSuffix);
        if (numbers.isNotEmpty) {
          hasSingleGroup = true;
          for (final num in numbers) {
            final singleConfig = PlayTypes.getByCode('single')!;
            results.add(ParsedItem(
              number: num,
              playType: 'single',
              playTypeName: '直选',
              multiplier: mult,
              color: singleConfig.color,
              baseAmount: singleConfig.baseAmount,
            ));

            final hasDup = hasDuplicateDigit(num);
            final groupCode = hasDup ? 'group3' : 'group6';
            final groupConfig = PlayTypes.getByCode(groupCode)!;
            results.add(ParsedItem(
              number: num,
              playType: groupCode,
              playTypeName: hasDup ? '组三' : '组六',
              multiplier: mult,
              color: groupConfig.color,
              baseAmount: groupConfig.baseAmount,
            ));
          }
          continue;
        }
      }

      final match = _singleGroupSuffixRegex.firstMatch(trimmed);
      if (match != null) {
        final beforeSuffix = trimmed.substring(0, match.start).trim();
        final singleMult = (_parseChineseNum(match.group(1) ?? '') ?? 1).toDouble();
        final groupMult = (_parseChineseNum(match.group(2) ?? '') ?? 1).toDouble();

        final numbers = _extractThreeDigitNumbers(beforeSuffix);
        if (numbers.isNotEmpty) {
          hasSingleGroup = true;
          for (final num in numbers) {
            final singleConfig = PlayTypes.getByCode('single')!;
            results.add(ParsedItem(
              number: num,
              playType: 'single',
              playTypeName: '直选',
              multiplier: singleMult,
              color: singleConfig.color,
              baseAmount: singleConfig.baseAmount,
            ));

            final hasDup = hasDuplicateDigit(num);
            final groupCode = hasDup ? 'group3' : 'group6';
            final groupConfig = PlayTypes.getByCode(groupCode)!;
            results.add(ParsedItem(
              number: num,
              playType: groupCode,
              playTypeName: hasDup ? '组三' : '组六',
              multiplier: groupMult,
              color: groupConfig.color,
              baseAmount: groupConfig.baseAmount,
            ));
          }
          continue;
        }
      }

      normalLines.add(trimmed);
    }

    if (!hasSingleGroup) return null;

    if (normalLines.isNotEmpty) {
      final preprocessed = _preprocessInput(normalLines.join('\n'));
      final normalLinesList = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
      for (final line in normalLinesList) {
        final lineItems = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        results.addAll(lineItems);
      }
    }

    return results;
  }

  static List<ParsedItem>? _tryParseGroupGeLines(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    final results = <ParsedItem>[];
    final normalLines = <String>[];
    var hasGroupGe = false;

    for (final line in lines) {
      final trimmed = ChineseSlangPreprocessor.translate(line.trim());
      final geMatch = _groupGeSuffixRegex.firstMatch(trimmed);
      if (geMatch == null) {
        normalLines.add(trimmed);
        continue;
      }

      final rawMult = _parseChineseNum(geMatch.group(1) ?? '') ?? 1;
      final suffixType = geMatch.group(2);
      final geMult = suffixType == '元' ? rawMult.toDouble() / 2.0 : rawMult.toDouble();
      final beforeGe = trimmed.substring(0, geMatch.start).trim();

      final entries = <MapEntry<String, String>>[];
      for (final m in _groupEntryRegex.allMatches(beforeGe)) {
        entries.add(MapEntry(m.group(1)!, m.group(2)!));
      }

      if (entries.isEmpty) {
        normalLines.add(trimmed);
        continue;
      }

      hasGroupGe = true;
      for (final entry in entries) {
        final digits = entry.key;
        final typeHint = entry.value;

        final uniqueDigits = digits.split('').toSet().toList()..sort();
        final count = uniqueDigits.length;
        if (count < 2 || count > 9) continue;

        String playTypeCode;
        if (typeHint == '六' || typeHint == '6') {
          if (count < 4) continue;
          playTypeCode = 'g6_$count';
        } else if (typeHint == '三' || typeHint == '3') {
          playTypeCode = 'g3_$count';
        } else {
          if (count <= 3) {
            playTypeCode = 'g3_$count';
          } else {
            playTypeCode = 'g6_$count';
          }
        }

        final config = PlayTypes.getByCode(playTypeCode);
        if (config == null) continue;

        results.add(ParsedItem(
          number: uniqueDigits.join(),
          playType: config.code,
          playTypeName: config.name,
          multiplier: geMult,
          color: config.color,
          baseAmount: config.baseAmount,
        ));
      }
    }

    if (!hasGroupGe) return null;

    if (normalLines.isNotEmpty) {
      final singleGroupResult = _tryParseSingleGroupLines(normalLines.join('\n'), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
      if (singleGroupResult != null) {
        results.addAll(singleGroupResult);
      } else {
        final preprocessed = _preprocessInput(normalLines.join('\n'));
        final normalLinesList = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
        for (final line in normalLinesList) {
          final lineItems = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
          results.addAll(lineItems);
        }
      }
    }

    return results;
  }

  static List<ParsedItem>? _tryParseDanTuo(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    final results = <ParsedItem>[];
    final normalLines = <String>[];
    var hasDanTuo = false;

    for (final line in lines) {
      final trimmed = line.trim();
      final match = _danTuoRegex.firstMatch(trimmed);
      if (match == null) {
        normalLines.add(trimmed);
        continue;
      }

      final danDigit = match.group(1)!;
      final tuoDigits = match.group(2)!.replaceAll(RegExp(r'[^\d]'), '').split('').toSet().toList()..sort();
      final typeHint = match.group(3)!;
      final multStr = match.group(4) ?? '';
      final moneySuffix = match.group(5);

      final tuoCount = tuoDigits.length;
      if (tuoCount < 2 || tuoCount > 9) {
        normalLines.add(trimmed);
        continue;
      }

      String playTypeCode;
      if (typeHint == '六' || typeHint == '6') {
        if (tuoCount < 2) continue;
        playTypeCode = 'g6_dt$tuoCount';
      } else {
        playTypeCode = 'g3_dt$tuoCount';
      }

      final config = PlayTypes.getByCode(playTypeCode);
      if (config == null) {
        normalLines.add(trimmed);
        continue;
      }

      final effectiveMult = _calcMoneyMultiplier(multStr, moneySuffix, config.baseAmount);

      hasDanTuo = true;
      final numberStr = '$danDigit:${tuoDigits.join()}';
      results.add(ParsedItem(
        number: numberStr,
        playType: config.code,
        playTypeName: config.name,
        multiplier: effectiveMult,
        color: config.color,
        baseAmount: config.baseAmount,
      ));
    }

    if (!hasDanTuo) return null;

    if (normalLines.isNotEmpty) {
      final singleGroupResult = _tryParseSingleGroupLines(normalLines.join('\n'), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
      if (singleGroupResult != null) {
        results.addAll(singleGroupResult);
      } else {
        final groupGeResult = _tryParseGroupGeLines(normalLines.join('\n'), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        if (groupGeResult != null) {
          results.addAll(groupGeResult);
        } else {
          final preprocessed = _preprocessInput(normalLines.join('\n'));
          final normalLinesList = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
          for (final line in normalLinesList) {
            final lineItems = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
            results.addAll(lineItems);
          }
        }
      }
    }

    return results;
  }

  static List<ParsedItem>? _tryParseShuangFei(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    final results = <ParsedItem>[];
    final normalLines = <String>[];
    var hasShuangFei = false;

    for (final line in lines) {
      final trimmed = line.trim();

      // 优先尝试匹配双飞多组格式（"双飞12 23 34" 或 "双飞12 22 23各50米"）
      final multiMatch = _shuangFeiMultiRegex.firstMatch(trimmed);
      if (multiMatch != null) {
        final content = multiMatch.group(1)!.trim();  // 提取双飞后面的全部内容

        // 先尝试匹配"各[金额]米/元/块"金额后缀（多组共享同一个金额）
        // 如 "12 22 23各50米" → amount=50
        final amountSuffixMatch = RegExp(r'(?:各)?\s*(\d+(?:\.\d+)?)\s*(米|元|块)\s*$').firstMatch(content);
        double? sharedAmount;
        String cleanContent = content;
        if (amountSuffixMatch != null) {
          sharedAmount = double.tryParse(amountSuffixMatch.group(1)!);
          // 去掉金额后缀得到纯数字内容
          cleanContent = content.substring(0, amountSuffixMatch.start).trim();
        }

        // 如果没有"各金额"后缀，尝试提取倍数后缀
        if (sharedAmount == null) {
          final mult = _extractMultiplier(cleanContent);
          // 去掉倍数后缀得到纯数字内容
          cleanContent = cleanContent.replaceAll(_multiplierRegex, '').trim();
          final effectiveMult = mult ?? defaultMultiplier;
          sharedAmount = effectiveMult * 10.0;  // 双飞默认10元1倍
        }

        // 拆分多组2位数，仅保留有效的2位组
        final groups = _splitNumbersMulti(cleanContent).where((g) => g.length == 2).toList();
        // 只有≥2组2位数才按"多组双飞"展开；单组(如"双飞12 10米")落入下方单组逻辑
        if (groups.length >= 2) {
          for (final group in groups) {
            final d1 = group[0];  // 第一个数字
            final d2 = group[1];  // 第二个数字
            // 只产出双飞组选项(组六/对子组三)，由 PlayTypeExpander 在开关开启时统一转直选
            final isSameDigit = d1 == d2;
            final config = PlayTypes.getByCode(isSameDigit ? 'shuangfei_g3' : 'shuangfei_g6');
            if (config == null) continue;
            final mult = sharedAmount != null
                ? sharedAmount / config.baseAmount
                : defaultMultiplier;
            results.add(ParsedItem(
              number: group,
              playType: config.code,
              playTypeName: config.name,
              multiplier: mult > 0 ? mult : 1.0,
              color: config.color,
              baseAmount: config.baseAmount,
            ));
          }
          hasShuangFei = true;
          continue;
        }
        // 不足2组（单组带金额如"双飞12 10米"）→ 落入下方单组逻辑
      }

      // 保留原有单组双飞匹配逻辑
      final match = _shuangFeiRegex.firstMatch(trimmed);
      if (match == null) {
        normalLines.add(trimmed);
        continue;
      }

      final digits = match.group(1)!;
      final multStr = match.group(2) ?? '';
      final moneySuffix = match.group(3);

      final isSameDigit = digits[0] == digits[1];
      final config = PlayTypes.getByCode(isSameDigit ? 'shuangfei_g3' : 'shuangfei_g6');
      if (config == null) {
        normalLines.add(trimmed);
        continue;
      }

      final effectiveMult = _calcMoneyMultiplier(multStr, moneySuffix, config.baseAmount);

      hasShuangFei = true;
      results.add(ParsedItem(
        number: digits,
        playType: config.code,
        playTypeName: config.name,
        multiplier: effectiveMult,
        color: config.color,
        baseAmount: config.baseAmount,
      ));
    }

    if (!hasShuangFei) return null;

    if (normalLines.isNotEmpty) {
      final danTuoResult = _tryParseDanTuo(normalLines.join('\n'), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
      if (danTuoResult != null) {
        results.addAll(danTuoResult);
      } else {
        final singleGroupResult = _tryParseSingleGroupLines(normalLines.join('\n'), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        if (singleGroupResult != null) {
          results.addAll(singleGroupResult);
        } else {
          final preprocessed = _preprocessInput(normalLines.join('\n'));
          final normalLinesList = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
          for (final line in normalLinesList) {
            final lineItems = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
            results.addAll(lineItems);
          }
        }
      }
    }

    return results;
  }

  static double _calcMoneyMultiplier(String multStr, String? moneySuffix, double baseAmount) {
    if (multStr.isEmpty) return 1.0;
    final cleaned = multStr.replaceFirst(RegExp(r'^[*×xX]'), '');
    if (cleaned.isEmpty) return 1.0;
    final parsed = double.tryParse(cleaned);
    if (parsed == null) return 1.0;
    final hasExplicitMult = multStr.startsWith(RegExp(r'[*×xX]'));
    if (hasExplicitMult) return parsed;
    // "倍"后缀表示直接倍数，不除以baseAmount
    if (moneySuffix == '倍') return parsed;
    if (moneySuffix != null) return parsed / baseAmount;
    if (parsed >= baseAmount) return parsed / baseAmount;
    return parsed;
  }

  static List<ParsedItem>? _tryParseZhuanQuan(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    final results = <ParsedItem>[];
    final normalLines = <String>[];
    var hasZq = false;

    for (final line in lines) {
      final trimmed = line.trim();
      final match = _zhuanQuanRegex.firstMatch(trimmed);
      if (match == null) {
        normalLines.add(trimmed);
        continue;
      }

      final digits = match.group(1)!.split('').toSet().toList()..sort();
      final typeHint = match.group(2)!;
      final multStr = match.group(3) ?? '';
      final moneySuffix = match.group(4);

      final count = digits.length;
      if (count < 2 || count > 10) {
        normalLines.add(trimmed);
        continue;
      }
      // 10位唯一数字（0123456789）= 全包语义
      if (count == 10) {
        final allCode = (typeHint == '六' || typeHint == '6') ? 'zq6_all' : 'zq3_all';
        final allConfig = PlayTypes.getByCode(allCode);
        if (allConfig != null) {
          final allMult = _calcMoneyMultiplier(multStr, moneySuffix, allConfig.baseAmount);
          hasZq = true;
          results.addAll(expandZqItem(ParsedItem(
            number: digits.join(),
            playType: allConfig.code,
            playTypeName: allConfig.name,
            multiplier: allMult,
            color: allConfig.color,
            baseAmount: allConfig.baseAmount,
          )));
          continue;
        }
      }

      // 组六遇3位含重复数字（如448）自动降级基础组三（448/484/844三注排列）
      final rawDigits = match.group(1)!;
      if ((typeHint == '六' || typeHint == '6') &&
          rawDigits.length == 3 && count < 3) {
        final g3Config = PlayTypes.getByCode('group3');
        if (g3Config != null) {
          final g3Mult = _calcMoneyMultiplier(multStr, moneySuffix, g3Config.baseAmount);
          hasZq = true;
          results.add(ParsedItem(
            number: rawDigits,
            playType: g3Config.code,
            playTypeName: g3Config.name,
            multiplier: g3Mult,
            color: g3Config.color,
            baseAmount: g3Config.baseAmount,
          ));
          continue;
        }
      }

      String playTypeCode;
      if (typeHint == '六' || typeHint == '6') {
        playTypeCode = 'zq6_$count';
      } else {
        playTypeCode = 'zq3_$count';
      }

      final config = PlayTypes.getByCode(playTypeCode);
      if (config == null) {
        normalLines.add(trimmed);
        continue;
      }

      final mult = _calcMoneyMultiplier(multStr, moneySuffix, config.baseAmount);

      hasZq = true;
      // 展开转圈号码为多条直选记录
      final baseItem = ParsedItem(
        number: digits.join(),
        playType: config.code,
        playTypeName: config.name,
        multiplier: mult,
        color: config.color,
        baseAmount: config.baseAmount,
      );
      results.addAll(expandZqItem(baseItem));
    }

    if (!hasZq) return null;

    if (normalLines.isNotEmpty) {
      final preprocessed = _preprocessInput(normalLines.join('\n'));
      final normalLinesList = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
      for (final line in normalLinesList) {
        final lineItems = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        results.addAll(lineItems);
      }
    }

    return results;
  }

  static List<ParsedItem>? _tryParseZhanBian(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    final results = <ParsedItem>[];
    final normalLines = <String>[];
    var hasZb = false;

    for (final line in lines) {
      final trimmed = line.trim();
      final match = _zhanBianRegex.firstMatch(trimmed);
      if (match == null) {
        normalLines.add(trimmed);
        continue;
      }

      final digits = match.group(1)!.split('').toSet().toList()..sort();
      final typeHint = match.group(2)!;
      final multStr = match.group(3) ?? '';
      final moneySuffix = match.group(4);

      final count = digits.length;
      if (count < 1 || count > 7) {
        normalLines.add(trimmed);
        continue;
      }

      String playTypeCode;
      if (typeHint == '六' || typeHint == '6') {
        playTypeCode = 'zbl_g6_$count';
      } else {
        playTypeCode = 'zbl_g3_$count';
      }

      final config = PlayTypes.getByCode(playTypeCode);
      if (config == null) {
        normalLines.add(trimmed);
        continue;
      }

      final mult = _calcMoneyMultiplier(multStr, moneySuffix, config.baseAmount);

      hasZb = true;
      results.add(ParsedItem(
        number: digits.join(),
        playType: config.code,
        playTypeName: config.name,
        multiplier: mult,
        color: config.color,
        baseAmount: config.baseAmount,
      ));
    }

    if (!hasZb) return null;

    if (normalLines.isNotEmpty) {
      final preprocessed = _preprocessInput(normalLines.join('\n'));
      final normalLinesList = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
      for (final line in normalLinesList) {
        final lineItems = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        results.addAll(lineItems);
      }
    }

    return results;
  }

  static bool _isMultiLinePosComposite(String input) {
    final joined = input.replaceAll('\n', ' ').replaceAll('\r', ' ').trim();
    if (!_isPosCompositeFormat(joined)) return false;
    final match = _posCompositeRegex.firstMatch(joined.replaceAll(_multiplierRegex, '').trim());
    if (match == null) return false;
    final afterMatch = joined.substring(match.end).replaceAll(_multiplierRegex, '').trim();
    return afterMatch.isEmpty;
  }

  static List<ParsedItem> _parsePosComposite(String line, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    final mult = _extractMultiplier(line);
    final cleanLine = line.replaceAll(_multiplierRegex, '').trim();

    final match = _posCompositeRegex.firstMatch(cleanLine);
    if (match == null) return [];

    final baiDigits = match.group(1)!.replaceAll(RegExp(r'[，,、]'), '').split('').toSet().toList()..sort();
    final shiDigits = match.group(2)!.replaceAll(RegExp(r'[，,、]'), '').split('').toSet().toList()..sort();
    final geDigits = match.group(3)!.replaceAll(RegExp(r'[，,、]'), '').split('').toSet().toList()..sort();

    final items = <ParsedItem>[];
    final effectiveMultiplier = mult ?? defaultMultiplier;

    final isGroup = forcePlayType == 'group3' || forcePlayType == 'group6' || forcePlayType == 'group_auto';

    if (!isGroup) {
      final config = PlayTypes.getByCode('single')!;
      for (final b in baiDigits) {
        for (final s in shiDigits) {
          for (final g in geDigits) {
            items.add(ParsedItem(
              number: '$b$s$g',
              playType: 'single',
              playTypeName: '直选',
              multiplier: effectiveMultiplier,
              color: config.color,
              baseAmount: config.baseAmount,
            ));
          }
        }
      }
    } else {
      final seen = <String>{};
      for (final b in baiDigits) {
        for (final s in shiDigits) {
          for (final g in geDigits) {
            final sorted = [b, s, g]..sort();
            final key = sorted.join();
            if (seen.contains(key)) continue;
            seen.add(key);

            final hasDup = sorted[0] == sorted[1] || sorted[1] == sorted[2];
            final actualType = hasDup ? 'group3' : 'group6';
            final config = PlayTypes.getByCode(actualType)!;

            items.add(ParsedItem(
              number: key,
              playType: actualType,
              playTypeName: hasDup ? '组三' : '组六',
              multiplier: effectiveMultiplier,
              color: config.color,
              baseAmount: config.baseAmount,
            ));
          }
        }
      }
    }

    return items;
  }

  static List<ParsedItem> _parseNumGroupSuffix(String line, double defaultMultiplier) {
    final match = _numGroupSuffixRegex.firstMatch(line.trim());
    if (match == null) return [];

    final digits = match.group(1)!;
    final typeHint = match.group(2);
    final multStr = match.group(3) ?? '';
    final moneySuffix = match.group(4);

    final uniqueDigits = digits.split('').toSet().toList()..sort();
    final count = uniqueDigits.length;
    if (count < 2 || count > 9) return [];

    String playTypeCode;
    if (typeHint == '六' || typeHint == '6') {
      if (count < 3) return [];
      if (count == 3) {
        playTypeCode = 'group6';
      } else {
        playTypeCode = 'g6_$count';
      }
    } else if (typeHint == '三' || typeHint == '3') {
      if (digits.length == 3 && hasDuplicateDigit(digits)) {
        playTypeCode = 'group3';
      } else {
        playTypeCode = 'g3_$count';
      }
    } else {
      if (count <= 3) {
        if (count == 2) {
          playTypeCode = 'g3_2';
        } else if (count == 3) {
          final hasDup = hasDuplicateDigit(digits);
          playTypeCode = hasDup ? 'group3' : 'group6';
        } else {
          playTypeCode = 'g3_$count';
        }
      } else {
        playTypeCode = 'g6_$count';
      }
    }

    final config = PlayTypes.getByCode(playTypeCode);
    if (config == null) return [];

    final effectiveMultiplier = _calcMoneyMultiplier(multStr, moneySuffix, config.baseAmount);

    return [ParsedItem(
      number: uniqueDigits.join(),
      playType: config.code,
      playTypeName: config.name,
      multiplier: effectiveMultiplier,
      color: config.color,
      baseAmount: config.baseAmount,
    )];
  }

  /// 解析多码粘连后缀格式: 450382-049862各组六40 组三 10元
  static List<ParsedItem> _parseNCodeStickySuffix(String line, double defaultMultiplier) {
    final match = _nCodeStickyRegex.firstMatch(line.trim());
    if (match == null) return [];

    final code1 = match.group(1)!;
    final code2 = match.group(2);
    final playType1 = match.group(3)!;
    final amount1 = double.tryParse(match.group(4)!) ?? 0.0;
    final playType2 = match.group(5);
    final amount2Str = match.group(6);
    final amount2 = amount2Str != null ? double.tryParse(amount2Str) ?? 0.0 : 0.0;

    final codes = <String>[];
    if (code1 == '全包' || code1 == '0123456789') {
      codes.add('0123456789');
    } else {
      codes.add(code1);
    }
    if (code2 != null) {
      if (code2 == '全包' || code2 == '0123456789') {
        codes.add('0123456789');
      } else {
        codes.add(code2);
      }
    }

    final results = <ParsedItem>[];

    // 第一个玩法
    for (final code in codes) {
      final item = _createNCodeItem(code, playType1, amount1);
      if (item != null) results.add(item);
    }

    // 第二个玩法（如果有）
    if (playType2 != null && amount2 > 0) {
      for (final code in codes) {
        final item = _createNCodeItem(code, playType2, amount2);
        if (item != null) results.add(item);
      }
    }

    return results;
  }

  /// 解析多码金额对格式: 450382 40x10
  static List<ParsedItem> _parseNCodeAmountPair(String line, double defaultMultiplier) {
    final match = _nCodeAmountPairRegex.firstMatch(line.trim());
    if (match == null) return [];

    final code = match.group(1)!;
    final amount1 = double.tryParse(match.group(2)!) ?? 0.0;
    final amount2 = double.tryParse(match.group(3)!) ?? 0.0;

    final digits = (code == '全包' || code == '0123456789') ? '0123456789' : code;
    final results = <ParsedItem>[];

    // 第一个金额对应组六
    if (amount1 > 0) {
      final item = _createNCodeItem(digits, '六', amount1);
      if (item != null) results.add(item);
    }

    // 第二个金额对应组三
    if (amount2 > 0) {
      final item = _createNCodeItem(digits, '三', amount2);
      if (item != null) results.add(item);
    }

    return results;
  }

  /// 创建多码ParsedItem的辅助方法
  static ParsedItem? _createNCodeItem(String digits, String playTypeHint, double amount) {
    final uniqueDigits = digits.split('').toSet().toList()..sort();
    final count = uniqueDigits.length;
    if (count < 4 && digits != '0123456789') return null;

    String playTypeCode;
    if (playTypeHint == '六' || playTypeHint == '6') {
      playTypeCode = count == 10 ? 'g6_all' : 'g6_$count';
    } else if (playTypeHint == '三' || playTypeHint == '3') {
      playTypeCode = count == 10 ? 'g3_all' : 'g3_$count';
    } else {
      return null;
    }

    final config = PlayTypes.getByCode(playTypeCode);
    if (config == null) return null;

    final multiplier = amount / config.baseAmount;

    return ParsedItem(
      number: uniqueDigits.join(),
      playType: config.code,
      playTypeName: config.name,
      multiplier: multiplier > 0 ? multiplier : 1.0,
      color: config.color,
      baseAmount: config.baseAmount,
    );
  }

  static List<ParsedItem> _parseZqComposite(String line, String playTypeCode, double defaultMultiplier) {
    final mult = _extractMultiplier(line);
    final cleanLine = line.replaceAll(_multiplierRegex, '').trim();
    final digitsOnly = cleanLine.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.length < 2) return [];

    final config = PlayTypes.getByCode(playTypeCode);
    if (config == null) return [];

    final baseItem = ParsedItem(
      number: digitsOnly,
      playType: config.code,
      playTypeName: config.name,
      multiplier: mult ?? defaultMultiplier,
      color: config.color,
      baseAmount: config.baseAmount,
    );
    // 展开转圈号码为多条直选记录
    return expandZqItem(baseItem);
  }

  static bool _isZqPlayType(String? code) {
    if (code == null) return false;
    return code.startsWith('zq6_') || code.startsWith('zq3_');
  }

  /// 生成列表的全排列（用于组六展开）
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

  /// 从N个数字中选K个的组合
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

  /// 展开转圈组六：输入数字集合，生成所有3位全排列直选号码
  /// zq6_3(3码→6注) zq6_4(4码→24注) ... zq6_all(全包→720注)
  static List<String> expandZq6(List<String> digits) {
    final result = <String>[];
    // 全包：0-9所有3位组合的全排列
    if (digits.length >= 10) {
      for (final combo in _combinations(['0','1','2','3','4','5','6','7','8','9'], 3)) {
        result.addAll(_permute(combo));
      }
    } else {
      // 非全包：从输入数字中选3个的全排列
      for (final combo in _combinations(digits, 3)) {
        result.addAll(_permute(combo));
      }
    }
    return result;
  }

  /// 展开转圈组三：输入数字集合，生成所有组三直选号码
  /// 选2个数字(a,b)，对子a单b(3排列) + 对子b单a(3排列) = 6注/组
  /// zq3_2(2码→6注) zq3_3(3码→18注) ... zq3_all(全包→270注)
  static List<String> expandZq3(List<String> digits) {
    final result = <String>[];
    // 全包：0-9所有2位组合
    final pool = digits.length >= 10
        ? ['0','1','2','3','4','5','6','7','8','9']
        : digits;
    for (final combo in _combinations(pool, 2)) {
      final a = combo[0];
      final b = combo[1];
      // 对子a，单b: aab, aba, baa
      result.addAll(['$a$a$b', '$a$b$a', '$b$a$a']);
      // 对子b，单a: bba, bab, abb
      result.addAll(['$b$b$a', '$b$a$b', '$a$b$b']);
    }
    return result;
  }

  /// 将转圈ParsedItem展开为多条直选ParsedItem
  /// 每注baseAmount=2元（基础三码直选标准金额）
  static List<ParsedItem> expandZqItem(ParsedItem item) {
    final code = item.playType;
    final isZq6 = code.startsWith('zq6_');
    final isAll = code.endsWith('_all');

    List<String> digits;
    if (isAll) {
      digits = ['0','1','2','3','4','5','6','7','8','9'];
    } else {
      digits = item.number.split('').toSet().toList()..sort();
    }

    final expandedNumbers = isZq6 ? expandZq6(digits) : expandZq3(digits);

    return expandedNumbers.map((num) => ParsedItem(
      number: num,
      playType: item.playType,
      playTypeName: item.playTypeName,
      multiplier: item.multiplier,
      color: item.color,
      baseAmount: 2.0, // 展开后每注2元
      isMultiplierCustomized: item.isMultiplierCustomized,
      lotteryType: item.lotteryType,
    )).toList();
  }

  static List<ParsedItem> parse(String input, {String? forcePlayType, double defaultMultiplier = 1.0, List<CustomParseRule> customRules = const []}) {
    if (input.trim().isEmpty) return [];

    // 优先尝试自定义规则匹配
    if (customRules.isNotEmpty && forcePlayType == null) {
      final customResult = _tryParseCustomRules(input, customRules, defaultMultiplier: defaultMultiplier);
      if (customResult != null && customResult.isNotEmpty) return customResult;
    }

    // 双飞识别（单组/多组各金额）——需用原始行匹配"双飞"前缀，
    // 必须放在 _preprocessInput 切碎文本的逻辑（口语化前缀）之前
    final shuangFeiResult = _tryParseShuangFei(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (shuangFeiResult != null) return shuangFeiResult;

    // 多行多码组三/组六金额输入识别（每行格式：号码组六[金额]组三[金额]）
    final multiLineG3G6Result = _tryParseMultiLineNCodeG3G6(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (multiLineG3G6Result != null) return multiLineG3G6Result;

    // 新增：口语化前缀识别（两码组三12 23、转圈直选123 342、百位3 十位5 等）
    // 优先于其他识别逻辑，支持"玩法名称+多组数字"的统一输入
    final spokenResult = _tryParseSpokenPrefix(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (spokenResult != null) return spokenResult;

    final multiLinePosResult = _tryParseMultiLinePosition(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (multiLinePosResult != null) return multiLinePosResult;

    final zhuanQuanResult = _tryParseZhuanQuan(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (zhuanQuanResult != null) return zhuanQuanResult;

    final zhanBianResult = _tryParseZhanBian(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (zhanBianResult != null) return zhanBianResult;

    final danTuoResult = _tryParseDanTuo(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (danTuoResult != null) return danTuoResult;

    final singleGroupResult = _tryParseSingleGroupLines(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (singleGroupResult != null) return singleGroupResult;

    final groupGeResult = _tryParseGroupGeLines(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (groupGeResult != null) return groupGeResult;

    final preprocessed = _preprocessInput(input);
    if (preprocessed.trim().isEmpty) return [];

    if (_isMultiLinePosComposite(preprocessed)) {
      final joined = preprocessed.replaceAll('\n', ' ').replaceAll('\r', ' ').trim();
      return _parsePosComposite(joined, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    }

    final results = <ParsedItem>[];
    final lines = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
    for (final line in lines) {
      final items = _parseLine(line.trim(), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
      results.addAll(items);
    }
    return results;
  }

  static List<ParsedItem>? _tryParseCustomRules(String input, List<CustomParseRule> rules, {double defaultMultiplier = 1.0}) {
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    final results = <ParsedItem>[];
    var hasMatched = false;

    // 按优先级排序，高的先匹配
    final sortedRules = List<CustomParseRule>.from(rules)
      ..sort((a, b) => b.priority.compareTo(a.priority));

    for (final line in lines) {
      final trimmed = line.trim();
      var matched = false;

      for (final rule in sortedRules) {
        try {
          final regExp = RegExp(rule.regexPattern);
          final match = regExp.firstMatch(trimmed);

          if (match != null) {
            final numbers = match.group(rule.numberGroup);
            if (numbers == null || numbers.isEmpty) continue;

            final multiplier = rule.multiplierGroup != null
                ? (double.tryParse(match.group(rule.multiplierGroup!) ?? '') ?? defaultMultiplier)
                : defaultMultiplier;

            final config = PlayTypes.getByCode(rule.playType);
            if (config != null) {
              final baseItem = ParsedItem(
                number: numbers,
                playType: rule.playType,
                playTypeName: rule.playTypeName,
                multiplier: multiplier,
                color: config.color,
                baseAmount: config.baseAmount,
              );
              // 转圈玩法需要展开
              if (_isZqPlayType(rule.playType)) {
                results.addAll(expandZqItem(baseItem));
              } else {
                results.add(baseItem);
              }
              matched = true;
              hasMatched = true;
              break;
            }
          }
        } catch (e) {
          print('Custom rule "${rule.name}" error: $e');
          continue;
        }
      }

      if (!matched) {
        // 如果自定义规则不匹配，尝试默认解析
        final items = _parseLine(trimmed, defaultMultiplier: defaultMultiplier);
        if (items.isNotEmpty) {
          results.addAll(items);
          hasMatched = true;
        }
      }
    }

    return hasMatched ? results : null;
  }

  static List<ParsedItem> _parseLine(String line, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    if (_isPosCompositeFormat(line)) {
      return _parsePosComposite(line, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    }

    final config = forcePlayType != null ? PlayTypes.getByCode(forcePlayType) : null;
    if (config != null && config.isWholeLine) return [_createItem(line, config, defaultMultiplier)];

    final prefixMatch = _detectPrefix(line);
    if (prefixMatch != null) return _parseWithPrefix(line, prefixMatch, defaultMultiplier);

    if (_isZqPlayType(forcePlayType)) {
      return _parseZqComposite(line, forcePlayType!, defaultMultiplier);
    }
    if (forcePlayType != null) {
      if (forcePlayType == 'dan') {
        return _splitDanDigits(line, defaultMultiplier);
      }
      if (forcePlayType == 'pos2') {
        return _parsePos2Forced(line, defaultMultiplier);
      }
      return _splitAndCreate(line, PlayTypes.getByCode(forcePlayType)!, defaultMultiplier);
    }
    final numGroupResult = _parseNumGroupSuffix(line, defaultMultiplier);
    if (numGroupResult.isNotEmpty) return numGroupResult;

    // 尝试多码粘连后缀格式: 450382-049862各组六40 组三 10元
    final nCodeStickyResult = _parseNCodeStickySuffix(line, defaultMultiplier);
    if (nCodeStickyResult.isNotEmpty) return nCodeStickyResult;

    // 尝试多码金额对格式: 450382 40x10
    final nCodePairResult = _parseNCodeAmountPair(line, defaultMultiplier);
    if (nCodePairResult.isNotEmpty) return nCodePairResult;

    final detected = _autoDetectPlayType(line);
    if (detected != null) {
      final pc = PlayTypes.getByCode(detected);
      if (pc == null) return _splitAndCreate(line, PlayTypes.getByCode('single')!, defaultMultiplier);
      if (pc.isWholeLine) return [_createItem(line, pc, defaultMultiplier)];
      if (detected == 'pos1') {
        final posName = _extractPosNameFromLine(line);
        final numStr = line.replaceAll(RegExp(r'[^\d]'), '').trim();
        if (numStr.length == 1) {
          return [ParsedItem(number: '$posName,$numStr', playType: pc.code, playTypeName: pc.name, multiplier: defaultMultiplier, color: pc.color, baseAmount: pc.baseAmount)];
        }
      }
      if (detected == 'pos2') {
        return _parsePos2Auto(line, pc, defaultMultiplier);
      }
      return _splitAndCreate(line, pc, defaultMultiplier);
    }
    return _splitAndCreate(line, PlayTypes.getByCode('single')!, defaultMultiplier);
  }

  static String? _detectPrefix(String line) {
    for (final entry in _prefixLookup.entries) {
      if (line.startsWith(entry.key)) return entry.value;
    }
    return null;
  }

  static List<ParsedItem> _parseWithPrefix(String line, String playTypeCode, double defaultMultiplier) {
    final colonIndex = line.indexOf(RegExp(r'[:：]'));
    final prefix = line.substring(0, colonIndex).trim();
    final content = line.substring(colonIndex + 1).trim();

    if (playTypeCode == 'group_auto') {
      if (_isPosCompositeFormat(content)) {
        return _parsePosComposite(content, forcePlayType: 'group_auto', defaultMultiplier: defaultMultiplier);
      }
      final parts = _splitContent(content);
      final items = <ParsedItem>[];
      for (final part in parts) {
        final trimmed = part.trim();
        if (trimmed.isEmpty) continue;
        final mult = _extractMultiplier(trimmed);
        final numStr = trimmed.replaceAll(_multiplierRegex, '').trim();
        if (numStr.isEmpty) continue;
        final effectiveMult = mult ?? defaultMultiplier;
        if (RegExp(r'^\d{3}$').hasMatch(numStr)) {
          final hasDup = hasDuplicateDigit(numStr);
          final actualCode = hasDup ? 'group3' : 'group6';
          final config = PlayTypes.getByCode(actualCode)!;
          items.add(ParsedItem(number: numStr, playType: actualCode, playTypeName: hasDup ? '组三' : '组六', multiplier: effectiveMult, color: config.color, baseAmount: config.baseAmount));
        } else {
          final config = PlayTypes.getByCode('group6')!;
          items.add(ParsedItem(number: numStr, playType: 'group6', playTypeName: '组六', multiplier: effectiveMult, color: config.color, baseAmount: config.baseAmount));
        }
      }
      return items;
    }

    final config = PlayTypes.getByCode(playTypeCode);
    if (config == null) return _splitAndCreate(content, PlayTypes.getByCode('single')!, defaultMultiplier);

    if (_isPosCompositeFormat(content)) {
      return _parsePosComposite(content, forcePlayType: playTypeCode, defaultMultiplier: defaultMultiplier);
    }

    if (_isZqPlayType(playTypeCode)) {
      return _parseZqComposite(content, playTypeCode, defaultMultiplier);
    }

    if (config.isWholeLine) {
      if (content.trim().isEmpty) return [];
      return [_createItem(content, config, defaultMultiplier)];
    }

    if (playTypeCode == 'pos1') {
      final posName = _extractPosName(prefix);
      final parts = _splitContent(content);
      final items = <ParsedItem>[];
      for (final part in parts) {
        final trimmed = part.trim();
        if (trimmed.isEmpty) continue;
        final mult = _extractMultiplier(trimmed);
        final numStr = trimmed.replaceAll(_multiplierRegex, '').trim();
        if (numStr.isEmpty) continue;
        items.add(ParsedItem(number: '$posName,$numStr', playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
      }
      return items;
    }

    if (playTypeCode == 'pos2') {
      final posName = _extractPos2Name(prefix);
      final parts = _splitContent(content);
      final items = <ParsedItem>[];
      for (final part in parts) {
        final trimmed = part.trim();
        if (trimmed.isEmpty) continue;
        final mult = _extractMultiplier(trimmed);
        final numStr = trimmed.replaceAll(_multiplierRegex, '').trim();
        if (numStr.isEmpty) continue;
        items.add(ParsedItem(number: '$posName,$numStr', playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
      }
      return items;
    }

    return _splitAndCreate(content, config, defaultMultiplier);
  }

  static String _extractPosName(String prefix) {
    if (prefix.contains('百')) return '百位';
    if (prefix.contains('十')) return '十位';
    if (prefix.contains('个')) return '个位';
    return '百位';
  }

  static String _extractPos2Name(String prefix) {
    if (prefix.contains('前两')) return '前两位';  // 前两位
    if (prefix.contains('后两')) return '后两位';  // 后两位
    if (prefix.contains('首尾')) return '首尾';    // 首尾（修复：原来错误返回'前两位'）
    return '前两位';                              // 默认前两位
  }

  static String _extractPosNameFromLine(String line) {
    if (line.contains('百')) return '百位';
    if (line.contains('十')) return '十位';
    if (line.contains('个')) return '个位';
    return '百位';
  }

  static String _extractPos2NameFromLine(String line) {
    if (line.contains('前两')) return '前两位';  // 前两位
    if (line.contains('后两')) return '后两位';  // 后两位
    if (line.contains('首尾')) return '首尾';    // 首尾（修复：原来错误返回'前两位'）
    return '前两位';                            // 默认前两位
  }

  static List<ParsedItem> _parsePos2Auto(String line, PlayTypeConfig pc, double defaultMultiplier) {
    // 优先检测"两个独立位置词"格式（百位3 十位5 等）
    final twoPosResult = _parsePos2FromTwoPositions(line, defaultMultiplier);
    if (twoPosResult != null) return twoPosResult;

    final mult = _extractMultiplier(line);
    final clean = line.replaceAll(_multiplierRegex, '').trim();

    final starMatch = RegExp(r'^(\d{2})[\*\-]$').firstMatch(clean);
    if (starMatch != null) {
      return [ParsedItem(number: '前两位,${starMatch.group(1)}', playType: pc.code, playTypeName: pc.name, multiplier: mult ?? defaultMultiplier, color: pc.color, baseAmount: pc.baseAmount)];
    }

    final starPrefixMatch = RegExp(r'^[\*\-](\d{2})$').firstMatch(clean);
    if (starPrefixMatch != null) {
      return [ParsedItem(number: '后两位,${starPrefixMatch.group(1)}', playType: pc.code, playTypeName: pc.name, multiplier: mult ?? defaultMultiplier, color: pc.color, baseAmount: pc.baseAmount)];
    }

    final starMidMatch = RegExp(r'^(\d)[\*\-](\d)$').firstMatch(clean);
    if (starMidMatch != null) {
      return [ParsedItem(number: '首尾,${starMidMatch.group(1)}${starMidMatch.group(2)}', playType: pc.code, playTypeName: pc.name, multiplier: mult ?? defaultMultiplier, color: pc.color, baseAmount: pc.baseAmount)];
    }

    final posName = _extractPos2NameFromLine(line);
    final numStr = line.replaceAll(RegExp(r'[^\d]'), '').trim();
    if (numStr.length == 2) {
      return [ParsedItem(number: '$posName,$numStr', playType: pc.code, playTypeName: pc.name, multiplier: mult ?? defaultMultiplier, color: pc.color, baseAmount: pc.baseAmount)];
    }

    return _splitAndCreate(line, pc, defaultMultiplier);
  }

  static List<ParsedItem> _parsePos2Forced(String line, double defaultMultiplier) {
    final config = PlayTypes.getByCode('pos2')!;
    final items = <ParsedItem>[];

    // ---- 第0步：优先检测"两个独立位置词"格式（百位3 十位5、百3 个7 等）----
    // 决策2：二码定位前缀可要可不要，支持无前缀自动识别
    final twoPosResult = _parsePos2FromTwoPositions(line, defaultMultiplier);
    if (twoPosResult != null) return twoPosResult;

    // ---- 第一步：检测整行是否包含位置关键词（前两/后两/首尾）----
    // 如果包含，则位置关键词优先，整体提取位置+数字，不 split，不被星号格式覆盖
    final hasPosKeyword = line.contains('前两') || line.contains('后两') || line.contains('首尾');
    if (hasPosKeyword) {
      final mult = _extractMultiplier(line) ?? defaultMultiplier; // 提取倍数
      final posName = _extractPos2NameFromLine(line);             // 提取位置名称（位置关键词优先）
      final clean = line.replaceAll(_multiplierRegex, '').trim(); // 去掉倍数后缀

      // 从整行提取所有数字（去掉星号、横杠等非数字符号）
      // 这样"首尾，4*9"→数字"49"→"首尾,49"；"后两位，*35"→数字"35"→"后两位,35"
      final numStr = clean.replaceAll(RegExp(r'[^\d]'), '').trim();
      if (numStr.length == 2) {
        // 2位数字 → 组合为 "位置,数字"
        items.add(ParsedItem(number: '$posName,$numStr', playType: config.code, playTypeName: config.name, multiplier: mult, color: config.color, baseAmount: config.baseAmount));
        return items;
      }
      if (numStr.length > 2 && numStr.length % 2 == 0) {
        // 多组2位数字（如"后两位 35 58"→ "3558"）→ 按每2位拆分
        for (var i = 0; i < numStr.length; i += 2) {
          items.add(ParsedItem(number: '$posName,${numStr.substring(i, i + 2)}', playType: config.code, playTypeName: config.name, multiplier: mult, color: config.color, baseAmount: config.baseAmount));
        }
        return items;
      }
      // 数字长度异常，跳过（不产生无效记录）
      return items;
    }

    // ---- 第二步：不含位置关键词，走原来的 split 逻辑（支持批量如"35,58,38"）----
    final parts = _splitContent(line);

    for (final part in parts) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final mult = _extractMultiplier(trimmed);
      final clean = trimmed.replaceAll(_multiplierRegex, '').trim();

      final starMatch = RegExp(r'^(\d{2})[\*\-]$').firstMatch(clean);
      if (starMatch != null) {
        items.add(ParsedItem(number: '前两位,${starMatch.group(1)}', playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
        continue;
      }

      final starPrefixMatch = RegExp(r'^[\*\-](\d{2})$').firstMatch(clean);
      if (starPrefixMatch != null) {
        items.add(ParsedItem(number: '后两位,${starPrefixMatch.group(1)}', playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
        continue;
      }

      final starMidMatch = RegExp(r'^(\d)[\*\-](\d)$').firstMatch(clean);
      if (starMidMatch != null) {
        items.add(ParsedItem(number: '首尾,${starMidMatch.group(1)}${starMidMatch.group(2)}', playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
        continue;
      }

      final numStr = clean.replaceAll(RegExp(r'[^\d]'), '').trim();
      if (numStr.length == 2) {
        items.add(ParsedItem(number: '前两位,$numStr', playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
        continue;
      }

      items.add(ParsedItem(number: clean, playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
    }

    return items;
  }

  static String? _autoDetectPlayType(String line) {
    final clean = line.replaceAll(RegExp(r'[ *×xX]\d+\.?\d*$'), '').trim();
    if (clean == '大' || clean == '小' || clean == '大小') return 'bigsmall';
    if (clean == '单' || clean == '双' || clean == '单双') return 'oddeven';
    if (RegExp(r'^[0-9]$').hasMatch(clean)) return 'dan';
    if (RegExp(r'^(百|十|个)位?\d$').hasMatch(clean)) return 'pos1';
    // 新增：两位置词组合自动识别为 pos2（百位3 十位5、百3 个7 等）
    final posPairs = _posPairRegex.allMatches(clean).toList();
    if (posPairs.length == 2) {
      final posSet = {posPairs[0].group(1)!, posPairs[1].group(1)!};
      if (posSet.length == 2) return 'pos2';
    }
    if (RegExp(r'^(前两[位码]|后两[位码]|首尾)[,，：:]\d{2}$').hasMatch(clean)) return 'pos2'; // 兼容"位/码"和多种分隔符
    if (RegExp(r'^\d{2}[\*\-]$').hasMatch(clean) || RegExp(r'^[\*\-]\d{2}$').hasMatch(clean) || RegExp(r'^\d[\*\-]\d$').hasMatch(clean)) return 'pos2';
    final spanMatch = RegExp(r'^(\d)跨').firstMatch(clean);
    if (spanMatch != null) return 'span${spanMatch.group(1)}';
    // 已删除"三位数双飞"规则（^\d{3},\d{3}$）：双飞本质是两位数，
    // 该规则会把正常的两注号码(如358,467)误判为双飞
    if (RegExp(r'^\d{3}$').hasMatch(clean)) return hasDuplicateDigit(clean) ? 'group3' : 'group6';
    final numVal = int.tryParse(clean);
    if (numVal != null && numVal >= 0 && numVal <= 27) return 'sum_$numVal';
    // 修复：多组2位数字（"12 23"→"12,23"→"1223"）不应被合并识别为g6_4
    // 若含分隔符且拆分后每组都是2位数字，则识别为 g3_2（交由后续拆分多组处理）
    if (RegExp(r'^\d{2}[,，、\s]\d{2}(?:[,，、\s]\d{2})*$').hasMatch(clean)) return 'g3_2';
    final digitsOnly = clean.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.length >= 2 && digitsOnly.length <= 9) {
      final uniqueDigits = digitsOnly.split('').toSet().length;
      if (uniqueDigits >= 2 && uniqueDigits <= 9 && uniqueDigits == digitsOnly.length) {
        if (uniqueDigits <= 3) {
          if (uniqueDigits == 2) return 'g3_2';
          return 'group6';
        }
        if (uniqueDigits == 4) return 'g6_4';
        return 'g6_$uniqueDigits';
      }
    }
    return null;
  }

  static bool hasDuplicateDigit(String s) => s.split('').toSet().length < s.length;

  static List<ParsedItem> _splitDanDigits(String content, double defaultMultiplier) {
    final config = PlayTypes.getByCode('dan')!;
    final digitsOnly = content.replaceAll(RegExp(r'[^0-9]'), '');
    final items = <ParsedItem>[];
    for (final digit in digitsOnly.split('')) {
      items.add(ParsedItem(
        number: digit,
        playType: config.code,
        playTypeName: config.name,
        multiplier: defaultMultiplier,
        color: config.color,
        baseAmount: config.baseAmount,
      ));
    }
    return items;
  }

  static List<ParsedItem> _splitAndCreate(String content, PlayTypeConfig config, double defaultMultiplier) {
    final parts = _splitContent(content);
    final items = <ParsedItem>[];
    for (final part in parts) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final mult = _extractMultiplier(trimmed);
      final numStr = trimmed.replaceAll(_multiplierRegex, '').trim();
      if (numStr.isEmpty) continue;
      items.add(ParsedItem(number: numStr, playType: config.code, playTypeName: config.name, multiplier: mult ?? defaultMultiplier, color: config.color, baseAmount: config.baseAmount));
    }
    return items;
  }

  static List<String> _splitContent(String content) {
    final result = _normalizeSeparators(content);
    return result.split(',').where((s) => s.trim().isNotEmpty).toList();
  }

  static double? _extractMultiplier(String text) {
    final match = _multiplierRegex.firstMatch(text);
    if (match == null) return null;
    final parsed = double.tryParse(match.group(1)!);
    return parsed != null && parsed >= 0 ? parsed : null;
  }

  static ParsedItem _createItem(String number, PlayTypeConfig config, double multiplier) {
    final mult = _extractMultiplier(number) ?? multiplier;
    var cleanNum = number.replaceAll(_multiplierRegex, '').trim();
    if (config.isWholeLine) {
      cleanNum = cleanNum.replaceAll(RegExp(r'[ *×xX]\d+\.?\d*$'), '').trim();
    }
    return ParsedItem(number: cleanNum.isEmpty ? number : cleanNum, playType: config.code, playTypeName: config.name, multiplier: mult, color: config.color, baseAmount: config.baseAmount);
  }

  // ==================== 口语化前缀识别（新增） ====================

  // 口语化前缀正则定义
  // 组三N码（N=2~9）+ 全包：匹配"两码组三"、"2码组3"、"组三两码"、"组三2"、"组三全包"
  static final RegExp _g3SpokenRegex = RegExp(
    r'^(?:([两二三四五六七八九2-9])\s*码\s*)?组\s*[三3]\s*(?:([两二三四五六七八九2-9])\s*码\s*)?(全包)?$'
  );
  // 组六N码（N=4~9）+ 全包：匹配"四码组六"、"4码组6"、"组六四码"、"组六4"、"组六全包"
  static final RegExp _g6SpokenRegex = RegExp(
    r'^(?:([四五六七八九4-9])\s*码\s*)?组\s*[六6]\s*(?:([四五六七八九4-9])\s*码\s*)?(全包)?$'
  );
  // 复式N码（N=3~9）+ 全包：匹配"复式三码"、"复式3码"、"复式全包"
  static final RegExp _fsSpokenRegex = RegExp(
    r'^复式\s*(?:([三三四五六七八九3-9])\s*码\s*)?(全包)?$'
  );
  // 转圈组六/组三N码 + 全包 + 转圈直选
  static final RegExp _zqSpokenRegex = RegExp(
    r'^转圈\s*(?:组\s*[六6]\s*(?:([三三四五六七八九3-9])\s*码\s*)?(全包)?|组\s*[三3]\s*(?:([二两三四五六七八九2-9])\s*码\s*)?(全包)?|直选)$'
  );
  // 沾边组六/组三N胆
  static final RegExp _zblSpokenRegex = RegExp(
    r'^沾边\s*组\s*[六6三3]\s*([1-7])\s*胆$'
  );
  // 胆拖：组六/组三 1胆N拖
  static final RegExp _dtSpokenRegex = RegExp(
    r'^组\s*[六6三3]\s*1\s*胆\s*([2-9])\s*拖$'
  );
  // 位置词+数字提取：匹配"百位3"、"百3"、"十位57"、"个位9"等
  static final RegExp _posPairRegex = RegExp(r'(百|十|个)位?\s*(\d+)');
  // 跨度口语化：匹配"5跨"、"五跨"
  static final RegExp _spanSpokenRegex = RegExp(r'^([0-9])\s*跨$');
  // 和数口语化：匹配"和数18"
  static final RegExp _sumSpokenRegex = RegExp(r'^和数\s*([0-9]{1,2})$');

  // 直接对应code的前缀映射（按长度降序匹配，避免短前缀截断长前缀）
  static const List<MapEntry<String, String>> _directPrefixMap = [
    MapEntry<String, String>('双飞对子', 'shuangfei_g3'),
    MapEntry<String, String>('双飞组六', 'shuangfei_g6'),
    MapEntry<String, String>('豹子直选', 'baozi_single'),
    MapEntry<String, String>('豹子全包', 'baozi_all'),
    MapEntry<String, String>('一码定位', 'pos1'),
    MapEntry<String, String>('二码定位', 'pos2'),
    MapEntry<String, String>('两码定位', 'pos2'),
    MapEntry<String, String>('转圈直选组六', 'zq6_direct'), // 转圈直选组六：多组号码展开为组六全排列直选
    MapEntry<String, String>('转圈直选组三', 'zq3_direct'), // 转圈直选组三：多组号码展开为组三全排列直选
    MapEntry<String, String>('转圈直选', 'zq_direct'), // 特殊标记，多组3位数分别全排列
    MapEntry<String, String>('复试', 'fs_auto'), // 复试=复式别名，自动推断
    MapEntry<String, String>('独胆', 'dan'),
    MapEntry<String, String>('直选', 'single'),
    MapEntry<String, String>('组三', 'group3'),
    MapEntry<String, String>('组六', 'group6'),
    MapEntry<String, String>('豹子', 'baozi_single'),
    MapEntry<String, String>('大小', 'bigsmall'),
    MapEntry<String, String>('单双', 'oddeven'),
  ];

  /// 从行中提取"前缀玩法词"和"剩余数字内容"
  /// 决策4：可分隔可不分隔
  /// 核心思路：玩法词由中文字符和"X码/X胆/X拖/全包/直选"组成
  /// 数字部分（投注号码）是连续的纯数字串（可能含分隔符和倍数后缀）
  /// 用正则定位玩法词边界：玩法词必须含中文字符，数字部分以连续2位以上数字开头
  /// "两码组三12 23" → ("两码组三", "12 23")
  /// "2码组三12 23" → ("2码组三", "12 23")（阿拉伯数字位数词属玩法词部分）
  /// "组三2码12 23" → ("组三2码", "12 23")
  /// "转圈直选123 342" → ("转圈直选", "123 342")
  /// "独胆5" → ("独胆", "5")（1位数字兜底）
  static (String, String) _splitPrefixAndNumbers(String line) {
    // 策略：玩法词 = 含中文字符的任意串（可夹杂数字、字母、码胆拖等）
    // 数字部分 = 玩法词之后紧跟的连续2位以上数字串（投注号码）
    // 关键：玩法词必须含中文，以此区分位数词数字和投注号码数字
    // 正则：^(玩法词)\s*[:：]?\s*(2位以上数字...)$
    //   - 玩法词: (.+?[\u4e00-\u9fa5].*?) 非贪婪，要求至少含1个中文
    //   - 数字部分: (\d{2,}.*) 以2位以上数字开头
    final match = RegExp(r'^(.+?[\u4e00-\u9fa5].*?)\s*[:：]?\s*(\d{2,}.*)$').firstMatch(line);
    if (match != null) {
      final prefix = match.group(1)!.trim();
      final numbers = match.group(2)!.trim();
      // 确保前缀不以纯数字结尾（避免把投注号码算进前缀）
      return (prefix, numbers);
    }
    // 兜底：1位数字开头（独胆场景，如"独胆5"）
    final singleMatch = RegExp(r'^(.+?[\u4e00-\u9fa5].*?)\s*[:：]?\s*(\d{1}.*)$').firstMatch(line);
    if (singleMatch != null) {
      final prefix = singleMatch.group(1)!.trim();
      final numbers = singleMatch.group(2)!.trim();
      return (prefix, numbers);
    }
    // 纯中文无数字（如"大小"、"单双"）
    if (RegExp(r'^[\u4e00-\u9fa5]+$').hasMatch(line.trim())) {
      return (line.trim(), '');
    }
    return ('', line.trim());
  }

  /// 口语化前缀匹配器
  /// 返回: (playTypeCode, 提取的数字内容) 或 null
  static (String, String)? _matchSpokenPrefix(String line) {
    // 福/体前缀识别（最高优先级）
    // 匹配"福123 234十直"、"体123 234五组"、"福123 234 20米直"等
    final fuTiMatch = RegExp(r'^([福体])\s*(.+)$').firstMatch(line.trim());
    if (fuTiMatch != null) {
      final lotteryChar = fuTiMatch.group(1)!;  // 提取"福"或"体"字符
      final rest = fuTiMatch.group(2)!.trim();  // 提取剩余内容
      final lotteryType = lotteryChar == '福' ? 1 : 2;  // 福=1(福彩3D), 体=2(体彩P3)
      // 返回lottery标记+类型编号，后续处理中递归识别剩余部分
      return ('lottery_$lotteryType', rest);
    }

    // 优先处理"数字在前的整行玩法"：5跨、和数18（这些数字是玩法标识，不是投注号码）
    // 跨度（5跨、五跨）：数字+跨，整行匹配
    final spanMatch = _spanSpokenRegex.firstMatch(line.trim());
    if (spanMatch != null) {
      final n = int.tryParse(spanMatch.group(1)!);
      if (n != null && n >= 0 && n <= 9) return ('span$n', '');
    }
    // 和数（和数18）：中文+数字，整行匹配
    final sumMatch = _sumSpokenRegex.firstMatch(line.trim());
    if (sumMatch != null) {
      final n = int.tryParse(sumMatch.group(1)!);
      if (n != null && n >= 0 && n <= 27) return ('sum_$n', '');
    }

    // 和值（和值5、和值5 6 7）：中文+数字，支持多值
    final heZhiMatch = RegExp(r'^和值\s*([\d\s,，、]+)$').firstMatch(line.trim());
    if (heZhiMatch != null) {
      // 返回特殊标记，后续处理多值
      return ('hezhi_multi', heZhiMatch.group(1)!.trim());
    }

    // 组选后缀：匹配"123 234组选各50米"、"123 234组选各50元"等
    // 号码在前，组选关键词在后，带金额
    final zuXuanMatch = RegExp(r'^(\d[\d\s,，、]*)\s*组选\s*各?\s*(\d+(?:\.\d+)?)\s*(米|元|倍)?$').firstMatch(line.trim());
    if (zuXuanMatch != null) {
      // 返回标记：号码|金额|单位
      return ('zuxuan_amount', '${zuXuanMatch.group(1)}|${zuXuanMatch.group(2)}|${zuXuanMatch.group(3) ?? '元'}');
    }

    // 倍数组选："123 234五组" / "123 234五倍组" / "123 234五倍组选" / "123 234各五组" 等
    // "倍"字可选，支持"五组"=5倍组选
    final zuXuanMultMatch = RegExp(r'^(\d[\d\s,，、]*)\s*各?\s*([一二两三四五六七八九十\d]+)\s*(?:倍)?\s*组选?\s*$').firstMatch(line.trim());
    if (zuXuanMultMatch != null) {
      // 解析中文/阿拉伯数字为倍数
      final mult = _parseChineseNum(zuXuanMultMatch.group(2) ?? '') ?? 1;
      // 返回标记：号码|倍数
      return ('zuxuan_mult', '${zuXuanMultMatch.group(1)}|$mult');
    }

    // 直选倍数后缀："123 234五直" / "123 234五倍直" / "123 234五倍直选" 等
    final zhiXuanMultMatch = RegExp(r'^(\d[\d\s,，、]*)\s*各?\s*([一二两三四五六七八九十\d]+)\s*(?:倍)?\s*直选?\s*$').firstMatch(line.trim());
    if (zhiXuanMultMatch != null) {
      // 解析中文/阿拉伯数字为倍数
      final mult = _parseChineseNum(zhiXuanMultMatch.group(2) ?? '') ?? 1;
      // 返回标记：号码|倍数
      return ('single_mult', '${zhiXuanMultMatch.group(1)}|$mult');
    }

    // 多码+组三组六分别金额：
    // "0347组三50组六20" → 组三50米+组六20米
    // "356789组三组六200" → 组三200米+组六200米（同金额格式）
    // 优先匹配"组三金额+组六金额"格式
    final nCodeG3G6BothMatch = RegExp(r'^(\d{2,9})\s*组\s*[三3]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*组\s*[六6]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$').firstMatch(line.trim());
    if (nCodeG3G6BothMatch != null) {
      final digits = nCodeG3G6BothMatch.group(1)!;  // 多码数字
      final g3Amt = nCodeG3G6BothMatch.group(2)!;   // 组三金额
      final g6Amt = nCodeG3G6BothMatch.group(3)!;   // 组六金额
      return ('ncode_g3g6', '$digits|$g3Amt|$g6Amt');
    }
    // 再匹配"组三组六同金额"格式：356789组三组六200
    final nCodeG3G6SameMatch = RegExp(r'^(\d{2,9})\s*组\s*[三3]\s*组\s*[六6]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$').firstMatch(line.trim());
    if (nCodeG3G6SameMatch != null) {
      final digits = nCodeG3G6SameMatch.group(1)!;  // 多码数字
      final amount = nCodeG3G6SameMatch.group(2)!;  // 同金额
      return ('ncode_g3g6', '$digits|$amount|$amount');  // 组三和组六用相同金额
    }
    // 最后匹配"仅组三"或"仅组六"格式：0347组三50 或 0347组六20
    final nCodeG3OnlyMatch = RegExp(r'^(\d{2,9})\s*组\s*[三3]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$').firstMatch(line.trim());
    if (nCodeG3OnlyMatch != null) {
      final digits = nCodeG3OnlyMatch.group(1)!;
      final g3Amt = nCodeG3OnlyMatch.group(2)!;
      return ('ncode_g3g6', '$digits|$g3Amt|');  // 组六金额为空
    }
    final nCodeG6OnlyMatch = RegExp(r'^(\d{2,9})\s*组\s*[六6]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$').firstMatch(line.trim());
    if (nCodeG6OnlyMatch != null) {
      final digits = nCodeG6OnlyMatch.group(1)!;
      final g6Amt = nCodeG6OnlyMatch.group(2)!;
      return ('ncode_g3g6', '$digits||$g6Amt');  // 组三金额为空
    }

    // 胆拖特殊处理：组六1胆2拖1:23 1:34（冒号前数字不能被吞）
    // 用整行正则提取"前缀玩法词"+"胆:拖数字部分"
    final dtLineMatch = RegExp(r'^(组\s*[六6三3]\s*1\s*胆\s*([2-9])\s*拖)\s*[:：]?\s*(.+)$').firstMatch(line.trim());
    if (dtLineMatch != null) {
      final dtPrefix = dtLineMatch.group(1)!.trim();
      final n = int.tryParse(dtLineMatch.group(2)!) ?? 2;
      final numbers = dtLineMatch.group(3)!.trim();
      final isG6 = dtPrefix.contains('六') || dtPrefix.contains('6');
      return ('${isG6 ? 'g6' : 'g3'}_dt$n', numbers);
    }

    // 沾边特殊处理：沾边组六1胆1234（避免位数词数字被吞）
    final zblLineMatch = RegExp(r'^(沾边\s*组\s*[六6三3]\s*([1-7])\s*胆)\s*[:：]?\s*(.+)$').firstMatch(line.trim());
    if (zblLineMatch != null) {
      final zblPrefix = zblLineMatch.group(1)!.trim();
      final n = int.tryParse(zblLineMatch.group(2)!) ?? 1;
      final numbers = zblLineMatch.group(3)!.trim();
      final isG6 = zblPrefix.contains('六') || zblPrefix.contains('6');
      return ('zbl_${isG6 ? 'g6' : 'g3'}_$n', numbers);
    }

    // 其他玩法：分离前缀和数字
    final (prefixRaw, numbers) = _splitPrefixAndNumbers(line);
    if (prefixRaw.isEmpty) return null;
    final prefix = prefixRaw.replaceAll(RegExp(r'[:：]$'), '').trim();
    if (prefix.isEmpty) return null;

    // 3. 胆拖（组六1胆2拖）—— 已在上方整行匹配处理，此处兜底
    final dtMatch = _dtSpokenRegex.firstMatch(prefix);
    if (dtMatch != null) {
      final n = int.tryParse(dtMatch.group(1)!) ?? 2;
      final isG6 = prefix.contains('六') || prefix.contains('6');
      return ('${isG6 ? 'g6' : 'g3'}_dt$n', numbers);
    }

    // 4. 沾边（沾边组六1胆）—— 已在上方整行匹配处理，此处兜底
    final zblMatch = _zblSpokenRegex.firstMatch(prefix);
    if (zblMatch != null) {
      final n = int.tryParse(zblMatch.group(1)!) ?? 1;
      final isG6 = prefix.contains('六') || prefix.contains('6');
      return ('zbl_${isG6 ? 'g6' : 'g3'}_$n', numbers);
    }

    // 5. 转圈（转圈组六三码、转圈组三2码、转圈直选）
    final zqMatch = _zqSpokenRegex.firstMatch(prefix);
    if (zqMatch != null) {
      // 转圈直选（特殊标记）
      if (prefix.contains('直选')) return ('zq_direct', numbers);
      final isG6 = prefix.contains('六') || prefix.contains('6');
      final isAll = zqMatch.group(2) == '全包' || zqMatch.group(4) == '全包';
      if (isAll) return (isG6 ? 'zq6_all' : 'zq3_all', numbers);
      final digit1Str = zqMatch.group(1) ?? zqMatch.group(3);
      if (digit1Str != null) {
        final n = _parseChineseNum(digit1Str);
        if (n != null) {
          if (isG6 && n >= 3 && n <= 9) return ('zq6_$n', numbers);
          if (!isG6 && n >= 2 && n <= 9) return ('zq3_$n', numbers);
        }
      }
      // 无码数标注时自动按号码位数推断（转圈组六 481 → zq6_3；转圈组三 48 → zq3_2）
      if (numbers.trim().isNotEmpty) {
        return (isG6 ? 'zq6_auto' : 'zq3_auto', numbers);
      }
    }

    // 5b. 复试 = 复式的别名（复试三码 → fs_3）
    if (prefix.contains('复试')) {
      // 将"复试"替换为"复式"后走复式匹配逻辑
      final fsPrefix = prefix.replaceFirst('复试', '复式');
      final fsMatch2 = _fsSpokenRegex.firstMatch(fsPrefix);
      if (fsMatch2 != null) {
        // 匹配到"全包"
        if (fsMatch2.group(2) == '全包') return ('fs_all', numbers);
        final dStr = fsMatch2.group(1);
        if (dStr != null) {
          final n = _parseChineseNum(dStr);
          if (n != null && n >= 3 && n <= 9) return ('fs_$n', numbers);
        }
        // 复试无位数词时，根据数字长度推断
        return ('fs_auto', numbers);  // 新标记：自动推断
      }
    }

    // 6. 复式（复式三码、复式3码、复式全包）
    final fsMatch = _fsSpokenRegex.firstMatch(prefix);
    if (fsMatch != null) {
      if (fsMatch.group(2) == '全包') return ('fs_all', numbers);
      final dStr = fsMatch.group(1);
      if (dStr != null) {
        final n = _parseChineseNum(dStr);
        if (n != null && n >= 3 && n <= 9) return ('fs_$n', numbers);
      }
    }

    // 7. 组三N码（两码组三、2码组三、组三2、组三全包）
    final g3Match = _g3SpokenRegex.firstMatch(prefix);
    if (g3Match != null) {
      if (g3Match.group(3) == '全包') return ('g3_all', numbers);
      final d1 = g3Match.group(1);
      final d2 = g3Match.group(2);
      int? n;
      if (d1 != null) n = _parseChineseNum(d1);
      if (d2 != null) n = _parseChineseNum(d2);
      if (n != null && n >= 2 && n <= 9) return ('g3_$n', numbers);
      // 无位数词时（仅"组三"）根据数字长度推断（在调用方处理）
    }

    // 8. 组六N码（四码组六、4码组六、组六4、组六全包）
    final g6Match = _g6SpokenRegex.firstMatch(prefix);
    if (g6Match != null) {
      if (g6Match.group(3) == '全包') return ('g6_all', numbers);
      final d1 = g6Match.group(1);
      final d2 = g6Match.group(2);
      int? n;
      if (d1 != null) n = _parseChineseNum(d1);
      if (d2 != null) n = _parseChineseNum(d2);
      if (n != null && n >= 4 && n <= 9) return ('g6_$n', numbers);
    }

    // 9. 直接映射（双飞对子、豹子直选、二码定位等）
    for (final entry in _directPrefixMap) {
      if (prefix == entry.key) return (entry.value, numbers);
    }

    return null;
  }

  /// 统一口语化前缀识别入口
  /// 优先于现有 _detectPrefix 调用
  static List<ParsedItem>? _tryParseSpokenPrefix(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    // 方案B：口语前缀识别在逐字过滤之前运行（_cleanOnlyInput 保留"五组/五直"等中文倍数后缀）
    final preprocessed = _cleanOnlyInput(input);
    if (preprocessed.trim().isEmpty) return null;

    final lines = preprocessed.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return null;

    final allResults = <ParsedItem>[];
    var hasMatched = false;

    for (final line in lines) {
      final trimmed = line.trim();
      final match = _matchSpokenPrefix(trimmed);

      if (match == null) {
        // 未匹配口语前缀，交给现有逻辑处理（兜底仍走过滤路径，确保噪声被清掉）
        final items = _parseLine(_preprocessInput(trimmed), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        allResults.addAll(items);
        continue;
      }

      final (code, numbers) = match;
      final parsed = _buildSpokenItems(code, numbers, defaultMultiplier);
      if (parsed.isNotEmpty) {
        allResults.addAll(parsed);
        hasMatched = true;
      } else {
        // 匹配到前缀但数字解析失败，回退到现有逻辑（兜底仍走过滤路径）
        final items = _parseLine(_preprocessInput(trimmed), forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        allResults.addAll(items);
      }
    }

    return hasMatched ? allResults : null;
  }

  /// 根据玩法code和数字内容构建 ParsedItem 列表
  static List<ParsedItem> _buildSpokenItems(String code, String numbers, double defaultMultiplier) {
    final mult = _extractMultiplier(numbers);
    final cleanNumbers = numbers.replaceAll(_multiplierRegex, '').trim();
    final effectiveMult = mult ?? defaultMultiplier;

    // 转圈直选特殊处理：多组3位数分别全排列
    if (code == 'zq_direct') {
      return _expandZqDirect(cleanNumbers, effectiveMult);
    }

    // 转圈直选组六：多组3位数分别组六全排列（6注/组）
    if (code == 'zq6_direct') {
      return _expandZq6Direct(cleanNumbers, effectiveMult);
    }

    // 转圈直选组三：多组2位数分别组三全排列（6注/组）
    if (code == 'zq3_direct') {
      return _expandZq3Direct(cleanNumbers, effectiveMult);
    }

    // 转圈组六/组三自动推断码数：按每组号码唯一数字位数确定玩法
    // "转圈组六 481" → zq6_3；"转圈组三 48" → zq3_2；多组分别推断
    if (code == 'zq6_auto' || code == 'zq3_auto') {
      final isG6 = code == 'zq6_auto';
      var mult = effectiveMult;
      var numsStr = cleanNumbers;
      // 支持"转圈组六 481 5倍"中文倍数尾缀
      final suffixMatch = RegExp(r'(\d+(?:\.\d+)?)\s*倍$').firstMatch(numsStr);
      if (suffixMatch != null) {
        final m = double.tryParse(suffixMatch.group(1)!);
        if (m != null && m > 0) {
          mult = m;
          numsStr = numsStr.substring(0, suffixMatch.start).trim();
        }
      }
      final groups = _splitNumbersMulti(numsStr);
      final result = <ParsedItem>[];
      for (final group in groups) {
        // 组六遇3位含重复数字（如448）自动降级基础组三（448/484/844三注排列）
        final isDup3 = isG6 && group.length == 3 && group.split('').toSet().length < 3;
        if (isDup3) {
          final g3Config = PlayTypes.getByCode('group3');
          if (g3Config != null) {
            result.add(ParsedItem(
              number: group,
              playType: g3Config.code,
              playTypeName: g3Config.name,
              multiplier: mult,
              color: g3Config.color,
              baseAmount: g3Config.baseAmount,
            ));
          }
          continue;
        }
        final uniqueDigits = group.split('').toSet().toList()..sort();
        final count = uniqueDigits.length;
        // 10位唯一数字（0123456789）= 全包语义
        if (count == 10) {
          final allConfig = PlayTypes.getByCode(isG6 ? 'zq6_all' : 'zq3_all');
          if (allConfig != null) {
            result.addAll(expandZqItem(ParsedItem(
              number: uniqueDigits.join(),
              playType: allConfig.code,
              playTypeName: allConfig.name,
              multiplier: mult,
              color: allConfig.color,
              baseAmount: allConfig.baseAmount,
            )));
          }
          continue;
        }
        final zqCode = isG6 ? 'zq6_$count' : 'zq3_$count';
        final config = PlayTypes.getByCode(zqCode);
        if (config == null) continue;
        final baseItem = ParsedItem(
          number: uniqueDigits.join(),
          playType: config.code,
          playTypeName: config.name,
          multiplier: mult,
          color: config.color,
          baseAmount: config.baseAmount,
        );
        result.addAll(expandZqItem(baseItem));
      }
      return result;
    }

    // 复试自动推断：根据输入数字位数确定复式码数
    if (code == 'fs_auto') {
      if (cleanNumbers.isEmpty) return [];  // 无数字则返回空
      final groups = _splitNumbersMulti(cleanNumbers);  // 拆分多组数字
      final result = <ParsedItem>[];
      for (final group in groups) {
        // 提取唯一数字并排序
        final uniqueDigits = group.split('').toSet().toList()..sort();
        final count = uniqueDigits.length;  // 唯一数字个数即为复式码数
        if (count < 3 || count > 9) continue;  // 码数范围3~9
        final config = PlayTypes.getByCode('fs_$count');
        if (config == null) continue;  // 玩法配置不存在则跳过
        result.add(ParsedItem(
          number: uniqueDigits.join(),  // 排序后的数字作为号码
          playType: config.code,
          playTypeName: config.name,
          multiplier: effectiveMult,
          color: config.color,
          baseAmount: config.baseAmount,
        ));
      }
      return result;
    }

    // 和值多值：和值5 6 7 → 分别展开每个和值的直选号码
    if (code == 'hezhi_multi') {
      // 按分隔符拆分多个和值
      final values = cleanNumbers.split(RegExp(r'[\s,，、]+')).where((s) => s.isNotEmpty).toList();
      final result = <ParsedItem>[];
      for (final val in values) {
        final n = int.tryParse(val);  // 解析为整数
        if (n == null || n < 0 || n > 27) continue;  // 和值范围0~27
        final config = PlayTypes.getByCode('sum_$n');
        if (config == null) continue;  // 玩法配置不存在则跳过
        result.add(ParsedItem(
          number: 'sum_$n',  // 和值标记作为号码
          playType: config.code,
          playTypeName: config.name,
          multiplier: effectiveMult,
          color: config.color,
          baseAmount: config.baseAmount,
        ));
      }
      return result;
    }

    // 组选+金额：每个号码按金额展开为转圈直选
    // 格式："123 234组选各50米" → 每个号码50元展开为全排列直选
    if (code == 'zuxuan_amount') {
      final parts = cleanNumbers.split('|');  // 拆分号码|金额|单位
      if (parts.length < 2) return [];  // 格式不对则返回空
      final nums = parts[0];  // 号码部分
      final amount = double.tryParse(parts[1]) ?? 0;  // 金额
      // 拆分多组号码
      final groups = _splitNumbersMulti(nums);
      final result = <ParsedItem>[];
      for (final group in groups) {
        // 判断组六还是组三（有无重复数字）
        final isGroup3 = hasDuplicateDigit(group);
        // 展开为全排列号码
        final expanded = isGroup3 ? _permute3WithDup(group) : _permute(group.split(''));
        // 均分金额到每注
        final perBetAmount = amount / expanded.length;
        final perBetMult = perBetAmount / 2.0;  // 每注2元基础
        final singleConfig = PlayTypes.getByCode('single')!;
        for (final num in expanded) {
          result.add(ParsedItem(
            number: num,
            playType: 'single',
            playTypeName: '直选',
            multiplier: perBetMult,  // 均分后的倍数
            color: singleConfig.color,
            baseAmount: 2.0,
            isMultiplierCustomized: true,  // 标记倍数为自定义
          ));
        }
      }
      return result;
    }

    // 组选+倍数：每个号码按倍数展开为转圈直选
    // 格式："123 234五组" → 5倍组选→全排列直选（赔率换算）
    if (code == 'zuxuan_mult') {
      final parts = cleanNumbers.split('|');  // 拆分号码|倍数
      if (parts.length < 2) return [];  // 格式不对则返回空
      final nums = parts[0];  // 号码部分
      final mult = double.tryParse(parts[1]) ?? 1;  // 倍数
      final groups = _splitNumbersMulti(nums);
      final result = <ParsedItem>[];
      for (final group in groups) {
        // 判断组六还是组三，只产出组选玩法，由 PlayTypeExpander 统一转直选
        final isGroup3 = hasDuplicateDigit(group);
        final playTypeCode = isGroup3 ? 'group3' : 'group6';
        final config = PlayTypes.getByCode(playTypeCode);
        if (config == null) continue;
        result.add(ParsedItem(
          number: group,
          playType: config.code,
          playTypeName: config.name,
          multiplier: mult,
          color: config.color,
          baseAmount: config.baseAmount,
        ));
      }
      return result;
    }

    // 直选+倍数：123 234五直 → 每个号码N倍直选
    if (code == 'single_mult') {
      final parts = cleanNumbers.split('|');  // 拆分号码|倍数
      if (parts.length < 2) return [];  // 格式不对则返回空
      final nums = parts[0];  // 号码部分
      final mult = double.tryParse(parts[1]) ?? 1;  // 倍数
      final groups = _splitNumbersMulti(nums);
      final config = PlayTypes.getByCode('single')!;
      // 每组号码生成1条直选记录
      return groups.map((g) => ParsedItem(
        number: g,
        playType: 'single',
        playTypeName: '直选',
        multiplier: mult,
        color: config.color,
        baseAmount: config.baseAmount,
      )).toList();
    }

    // 福/体前缀：递归识别剩余内容，并设置lotteryType
    if (code.startsWith('lottery_')) {
      // 从code中提取彩票类型（1=福彩,2=体彩）
      final lotteryType = int.tryParse(code.substring(8)) ?? 1;
      // 递归识别numbers部分
      final innerMatch = _matchSpokenPrefix(numbers);
      if (innerMatch != null) {
        // 内部匹配成功，对结果设置lotteryType
        final innerItems = _buildSpokenItems(innerMatch.$1, innerMatch.$2, defaultMultiplier);
        for (final item in innerItems) {
          item.lotteryType = lotteryType;  // 设置彩票类型
        }
        return innerItems;
      }
      // 无内部匹配，走默认直选逻辑
      final groups = _splitNumbersMulti(numbers.replaceAll(_multiplierRegex, '').trim());
      final mult = _extractMultiplier(numbers) ?? defaultMultiplier;
      final config = PlayTypes.getByCode('single')!;
      // 每组号码生成1条直选记录，带lotteryType
      return groups.map((g) => ParsedItem(
        number: g,
        playType: 'single',
        playTypeName: '直选',
        multiplier: mult,
        color: config.color,
        baseAmount: config.baseAmount,
        lotteryType: lotteryType,  // 设置彩票类型
      )).toList();
    }

    // 多码+组三组六分别金额
    // 格式："356789组三组六200" → 组三200米 + 组六200米
    // 格式："0347组三50组六20" → 组三50米 + 组六20米
    if (code == 'ncode_g3g6') {
      return _buildNCodeG3G6Items(cleanNumbers);
    }

    final config = PlayTypes.getByCode(code);
    if (config == null) return [];

    // 整行类玩法（跨度/和数/大小/单双）不拆分多组
    if (config.isWholeLine) {
      if (cleanNumbers.isEmpty) {
        // 无数字的整行玩法（如单独输入"5跨"、"大小"）
        // span/sum 类玩法不需要number内容；大小/单双给默认值
        if (code == 'bigsmall') return [_createItem('大', config, effectiveMult)];
        if (code == 'oddeven') return [_createItem('单', config, effectiveMult)];
        // span0~span9, sum_0~sum_27：number 传 code 自身即可（check 时不依赖number）
        return [_createItem(code, config, effectiveMult)];
      }
      return [_createItem(cleanNumbers, config, effectiveMult)];
    }

    // "全包"类玩法（g3_all/g6_all/baozi_all/fs_all/zq6_all/zq3_all）不需要用户输入号码
    // 空numbers时直接生成1条记录，由 PlayTypeExpander 负责展开所有组合
    // 中文倍数尾缀（如"转圈组六全包 1倍"）视为倍数而非号码
    if (code.endsWith('_all')) {
      final allSuffix = RegExp(r'^(\d+(?:\.\d+)?)\s*倍$').firstMatch(cleanNumbers);
      if (allSuffix != null) {
        final m = double.tryParse(allSuffix.group(1)!);
        if (m != null && m > 0) {
          return [_createItem(code, config, m)];
        }
      }
      if (cleanNumbers.isEmpty) {
        return [_createItem(code, config, effectiveMult)];
      }
    }

    // 拆分多组数字（支持各种分隔符）
    final groups = _splitNumbersMulti(cleanNumbers);
    if (groups.isEmpty) return [];

    // pos2 特殊处理：支持"百位3 十位5"格式
    if (code == 'pos2') {
      return _parsePos2FromTwoPositions(numbers, defaultMultiplier) ?? _buildPos2FromGroups(groups, config, effectiveMult);
    }

    // pos1 特殊处理：支持"百位3 十位5 个位7"多位置
    if (code == 'pos1') {
      return _buildPos1FromGroups(groups, config, effectiveMult);
    }

    // 胆拖特殊处理：每组需含冒号
    if (code.startsWith('g6_dt') || code.startsWith('g3_dt')) {
      final items = <ParsedItem>[];
      for (final g in groups) {
        if (g.contains(':') || g.contains('：')) {
          final normalized = g.replaceAll('：', ':');
          items.add(ParsedItem(number: normalized, playType: config.code, playTypeName: config.name, multiplier: effectiveMult, color: config.color, baseAmount: config.baseAmount));
        }
      }
      return items;
    }

    // 通用：每组生成1条记录
    return groups.map((g) => ParsedItem(
      number: g,
      playType: config.code,
      playTypeName: config.name,
      multiplier: effectiveMult,
      color: config.color,
      baseAmount: config.baseAmount,
    )).toList();
  }

  /// 拆分多组数字（支持各种分隔符）
  static List<String> _splitNumbersMulti(String content) {
    final normalized = _normalizeSeparators(content);
    return normalized.split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// 转圈直选展开：多组3位数分别保持输入顺序全排列
  /// 决策1方案B：保持输入顺序全排列
  static List<ParsedItem> _expandZqDirect(String numbers, double multiplier) {
    final groups = _splitNumbersMulti(numbers);
    final singleConfig = PlayTypes.getByCode('single')!;
    final result = <ParsedItem>[];
    for (final group in groups) {
      // 只处理3位数
      if (group.length != 3) continue;
      final digits = group.split('');
      // _permute 全排列天然包含输入顺序本身作为第一个结果
      for (final perm in _permute(digits)) {
        result.add(ParsedItem(
          number: perm,
          playType: 'single',
          playTypeName: '直选',
          multiplier: multiplier,
          color: singleConfig.color,
          baseAmount: 2.0,
        ));
      }
    }
    return result;
  }

  /// 从"两个独立位置词"解析 pos2（支持多位数字笛卡尔积）
  /// 输入示例: "百位35 十位7" → 前两位,37 + 前两位,57
  /// 返回 null 表示未匹配（交给后续逻辑）
  static List<ParsedItem>? _parsePos2FromTwoPositions(String line, double defaultMultiplier) {
    final mult = _extractMultiplier(line);
    final clean = line.replaceAll(_multiplierRegex, '').trim();
    final effectiveMult = mult ?? defaultMultiplier;

    // 提取所有"位置词+数字"对
    final matches = _posPairRegex.allMatches(clean).toList();
    if (matches.isEmpty) return null;

    // 统计位置词种类
    final posSet = <String>{};
    for (final m in matches) {
      posSet.add(m.group(1)!);
    }

    // 三位置齐全 → 走整体定位直选（决策3）
    if (posSet.length == 3) {
      return null; // 交给 _parsePosComposite 处理
    }

    // 只有2种位置词 → pos2
    if (posSet.length != 2) return null;

    final config = PlayTypes.getByCode('pos2')!;
    final items = <ParsedItem>[];

    // 按顺序每2个位置词一组（支持"百位3 十位5 百位7 个位9"多组）
    for (var i = 0; i + 1 < matches.length; i += 2) {
      final m1 = matches[i];
      final m2 = matches[i + 1];
      final pos1 = m1.group(1)!;
      final num1 = m1.group(2)!;
      final pos2 = m2.group(1)!;
      final num2 = m2.group(2)!;

      final posName = _inferPos2FromTwoPositions(pos1, pos2);
      if (posName == null) continue;

      // 提取候选数字列表（每位数字都是独立候选）
      final digits1 = num1.split('');
      final digits2 = num2.split('');

      // 按物理顺序组合（百→十→个）
      final (orderedDigits1, orderedDigits2) = _orderDigitsByPosName(posName, pos1, digits1, pos2, digits2);

      // 笛卡尔积
      for (final d1 in orderedDigits1) {
        for (final d2 in orderedDigits2) {
          items.add(ParsedItem(
            number: '$posName,$d1$d2',
            playType: config.code,
            playTypeName: config.name,
            multiplier: effectiveMult,
            color: config.color,
            baseAmount: config.baseAmount,
          ));
        }
      }
    }

    return items.isEmpty ? null : items;
  }

  /// 两个位置词 → pos2 位置名映射
  static String? _inferPos2FromTwoPositions(String pos1, String pos2) {
    final posSet = {pos1, pos2};
    if (posSet.contains('百') && posSet.contains('十')) return '前两位'; // 百+十 → 前两位
    if (posSet.contains('十') && posSet.contains('个')) return '后两位'; // 十+个 → 后两位
    if (posSet.contains('百') && posSet.contains('个')) return '首尾';   // 百+个 → 首尾
    return null; // 无效组合
  }

  /// 按 pos2 位置名的物理顺序排列数字（百→十→个）
  /// 返回 (第一位数字列表, 第二位数字列表)
  static (List<String>, List<String>) _orderDigitsByPosName(
    String posName,
    String pos1, List<String> digits1,
    String pos2, List<String> digits2,
  ) {
    if (posName == '前两位') {
      // 百在前，十在后
      if (pos1 == '百') return (digits1, digits2);
      return (digits2, digits1);
    }
    if (posName == '后两位') {
      // 十在前，个在后
      if (pos1 == '十') return (digits1, digits2);
      return (digits2, digits1);
    }
    // 首尾：百在前，个在后
    if (pos1 == '百') return (digits1, digits2);
    return (digits2, digits1);
  }

  /// 从已拆分的数字组构建 pos2 记录（兜底，无位置词时用）
  static List<ParsedItem> _buildPos2FromGroups(List<String> groups, PlayTypeConfig config, double multiplier) {
    return groups.map((g) {
      // 每组应是2位数字
      final numStr = g.replaceAll(RegExp(r'[^\d]'), '');
      if (numStr.length == 2) {
        return ParsedItem(number: '前两位,$numStr', playType: config.code, playTypeName: config.name, multiplier: multiplier, color: config.color, baseAmount: config.baseAmount);
      }
      return ParsedItem(number: g, playType: config.code, playTypeName: config.name, multiplier: multiplier, color: config.color, baseAmount: config.baseAmount);
    }).toList();
  }

  /// 从已拆分的数字组构建 pos1 记录
  static List<ParsedItem> _buildPos1FromGroups(List<String> groups, PlayTypeConfig config, double multiplier) {
    final items = <ParsedItem>[];
    for (final g in groups) {
      // 支持"百位3"格式
      final match = RegExp(r'^(百|十|个)位?\s*(\d+)$').firstMatch(g);
      if (match != null) {
        final posName = match.group(1) == '百' ? '百位' : (match.group(1) == '十' ? '十位' : '个位');
        items.add(ParsedItem(number: '$posName,${match.group(2)}', playType: config.code, playTypeName: config.name, multiplier: multiplier, color: config.color, baseAmount: config.baseAmount));
      } else {
        items.add(ParsedItem(number: g, playType: config.code, playTypeName: config.name, multiplier: multiplier, color: config.color, baseAmount: config.baseAmount));
      }
    }
    return items;
  }

  // ==================== 新增方法（功能1~12扩展） ====================

  /// 转圈直选组六展开：多组3位数分别组六全排列
  /// 输入"123 234"，分别展开为6注直选（每组3位不同数字全排列）
  static List<ParsedItem> _expandZq6Direct(String numbers, double multiplier) {
    final groups = _splitNumbersMulti(numbers);  // 拆分多组数字
    final singleConfig = PlayTypes.getByCode('single')!;
    final result = <ParsedItem>[];
    for (final group in groups) {
      if (group.length != 3) continue;  // 只处理3位数
      // 检查是否有重复数字（组六要求3位不同）
      if (hasDuplicateDigit(group)) continue;
      final digits = group.split('');
      // 全排列6注
      for (final perm in _permute(digits)) {
        result.add(ParsedItem(
          number: perm,
          playType: 'single',
          playTypeName: '直选',
          multiplier: multiplier,
          color: singleConfig.color,
          baseAmount: 2.0,  // 展开后每注2元
        ));
      }
    }
    return result;
  }

  /// 转圈直选组三展开：多组2位或3位数分别组三全排列
  /// 输入"12 23"：2位数→展开为6注直选（对子a单b3排列 + 对子b单a3排列）
  /// 输入"112 223"：3位数→去重全排列（如112→112,121,211）
  static List<ParsedItem> _expandZq3Direct(String numbers, double multiplier) {
    final groups = _splitNumbersMulti(numbers);  // 拆分多组数字
    final singleConfig = PlayTypes.getByCode('single')!;
    final result = <ParsedItem>[];
    for (final group in groups) {
      if (group.length == 3 && hasDuplicateDigit(group)) {
        // 3位数组三号码（如112）→去重全排列
        final perms = _permute3WithDup(group);
        for (final perm in perms) {
          result.add(_makeSingleItem(perm, multiplier, singleConfig));
        }
        continue;  // 处理下一组
      }
      if (group.length < 2) continue;  // 至少2位数
      final a = group[0];  // 第一个数字
      final b = group[1];  // 第二个数字
      // 对子a+单b: aab, aba, baa
      result.addAll([
        _makeSingleItem('$a$a$b', multiplier, singleConfig),
        _makeSingleItem('$a$b$a', multiplier, singleConfig),
        _makeSingleItem('$b$a$a', multiplier, singleConfig),
      ]);
      // 对子b+单a: bba, bab, abb
      result.addAll([
        _makeSingleItem('$b$b$a', multiplier, singleConfig),
        _makeSingleItem('$b$a$b', multiplier, singleConfig),
        _makeSingleItem('$a$b$b', multiplier, singleConfig),
      ]);
    }
    return result;
  }

  /// 创建直选ParsedItem的辅助方法
  static ParsedItem _makeSingleItem(String number, double multiplier, PlayTypeConfig config) {
    return ParsedItem(
      number: number,
      playType: 'single',
      playTypeName: '直选',
      multiplier: multiplier,
      color: config.color,
      baseAmount: 2.0,  // 直选每注2元
    );
  }

  /// 展开双飞：同时包含d1和d2的所有三位数直选
  /// 遍历000~999，筛选同时包含两个指定数字的三位数
  static List<String> _expandShuangFeiDigits(String d1, String d2) {
    final result = <String>[];
    if (d1 == d2) {
      // 双飞对子（如22）：展开为含该对子的组三号码（d1d1X、d1Xd1、Xd1d1，X≠d1），共27注
      final d = d1;
      for (var x = 0; x <= 9; x++) {
        if (x == int.parse(d)) continue;
        result.add('$d$d$x');
        result.add('$d$x$d');
        result.add('$x$d$d');
      }
      return result;
    }
    // 双飞组六（如12）：展开为同时包含d1、d2且三位互不相同的直选号码（组六），共48注
    for (var a = 0; a <= 9; a++) {
      for (var b = 0; b <= 9; b++) {
        for (var c = 0; c <= 9; c++) {
          if (a == b || b == c || a == c) continue; // 仅组六（三位互异）
          final num = '$a$b$c';
          if (num.contains(d1) && num.contains(d2)) result.add(num);
        }
      }
    }
    return result;
  }

  /// 组三号码含重复数字时的全排列（去重）
  /// 如"112" → 112, 121, 211（去重后的全排列）
  static List<String> _permute3WithDup(String digits) {
    // 先用_permute生成所有排列（可能含重复），再用toSet去重
    final perms = _permute(digits.split(''));
    return perms.toSet().toList();
  }

  /// 构建多码组三/组六分别金额的 ParsedItem 列表
  /// 输入格式（来自 ncode_g3g6）："号码|组三金额|组六金额"
  /// - 号码：2~9 位数字（多码，可含重复）
  /// - 组三金额：可空字符串
  /// - 组六金额：可空字符串
  /// 返回展开后的多条直选记录，金额均分到每注
  static List<ParsedItem> _buildNCodeG3G6Items(String params) {
    // 拆分 号码|组三金额|组六金额
    final parts = params.split('|');
    if (parts.length < 2) return [];  // 格式错误返回空
    final digits = parts[0];  // 多码数字
    final g3AmountStr = parts.length > 1 ? parts[1] : '';
    final g6AmountStr = parts.length > 2 ? parts[2] : '';
    final double g3Amount = g3AmountStr.isNotEmpty ? double.tryParse(g3AmountStr) ?? 0.0 : 0.0;
    final double g6Amount = g6AmountStr.isNotEmpty ? double.tryParse(g6AmountStr) ?? 0.0 : 0.0;

    // 提取唯一数字并排序
    final uniqueDigits = digits.split('').toSet().toList()..sort();
    final count = uniqueDigits.length;  // 唯一数字个数
    final result = <ParsedItem>[];

    // 组三部分：至少2个唯一数字（选2码才有组三）。只产出组选玩法，由 PlayTypeExpander 统一转直选
    if (g3Amount > 0 && count >= 2) {
      // 4码组三 = g3_4（赔率25），不是 group3（赔率305）
      final g3Code = count >= 10 ? 'g3_all' : 'g3_$count';
      final config = PlayTypes.getByCode(g3Code);
      if (config != null) {
        result.add(ParsedItem(
          number: uniqueDigits.join(),
          playType: config.code,
          playTypeName: config.name,
          multiplier: g3Amount / config.baseAmount,
          color: config.color,
          baseAmount: config.baseAmount,
        ));
      }
    }

    // 组六部分：至少3个唯一数字（选3码才有组六）
    if (g6Amount > 0 && count >= 3) {
      // 4码组六 = g6_4（赔率37），不是 group6（赔率152.5）
      final g6Code = count >= 10 ? 'g6_all' : 'g6_$count';
      final config = PlayTypes.getByCode(g6Code);
      if (config != null) {
        result.add(ParsedItem(
          number: uniqueDigits.join(),
          playType: config.code,
          playTypeName: config.name,
          multiplier: g6Amount / config.baseAmount,
          color: config.color,
          baseAmount: config.baseAmount,
        ));
      }
    }

    return result;
  }

  /// 多行多码组三/组六金额输入识别
  /// 输入示例：
  /// ```
  /// 1367组六30组三10
  /// 12367组六50组三20
  /// ```
  /// 每行独立按 ncode_g3g6 解析，组六/组三都生成记录（无金额则跳过该部分）
  static List<ParsedItem>? _tryParseMultiLineNCodeG3G6(String input, {String? forcePlayType, double defaultMultiplier = 1.0}) {
    // 拆分为多行
    final lines = input.split(RegExp(r'[\n\r]')).where((l) => l.trim().isNotEmpty).toList();
    // 至少2行才走多行模式（单行走单行 ncode_g3g6 处理）
    if (lines.length < 2) return null;

    // 行级正则：号码 + 可选组六金额 + 可选组三金额
    // 号码部分：2~9位纯数字（多码）
    final lineRegex = RegExp(r'^(\d{2,9})\s*组\s*[六6]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*组\s*[三3]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$');
    // 顺序倒过来：组三在前的格式
    final lineRegexReverse = RegExp(r'^(\d{2,9})\s*组\s*[三3]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*组\s*[六6]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$');
    // 组三组六同金额
    final lineRegexSame = RegExp(r'^(\d{2,9})\s*组\s*[三3]\s*组\s*[六6]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$');
    // 仅组六
    final lineRegexG6Only = RegExp(r'^(\d{2,9})\s*组\s*[六6]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$');
    // 仅组三
    final lineRegexG3Only = RegExp(r'^(\d{2,9})\s*组\s*[三3]\s*(\d+(?:\.\d+)?)\s*(?:元|米|块)?\s*$');

    final result = <ParsedItem>[];
    var hasMatched = 0;  // 至少匹配到的行数
    final normalLines = <String>[];  // 未匹配的行

    for (final line in lines) {
      final trimmed = line.trim();
      // 尝试各正则
      RegExpMatch? match = lineRegex.firstMatch(trimmed);
      String? digits;
      String? g3AmountStr;
      String? g6AmountStr;

      if (match != null) {
        // 组六在前 + 组三在后
        digits = match.group(1);
        g6AmountStr = match.group(2);
        g3AmountStr = match.group(3);
      } else {
        match = lineRegexReverse.firstMatch(trimmed);
        if (match != null) {
          // 组三在前 + 组六在后
          digits = match.group(1);
          g3AmountStr = match.group(2);
          g6AmountStr = match.group(3);
        } else {
          match = lineRegexSame.firstMatch(trimmed);
          if (match != null) {
            // 组三组六同金额
            digits = match.group(1);
            g3AmountStr = match.group(2);
            g6AmountStr = match.group(2);
          } else {
            match = lineRegexG6Only.firstMatch(trimmed);
            if (match != null) {
              // 仅组六
              digits = match.group(1);
              g6AmountStr = match.group(2);
            } else {
              match = lineRegexG3Only.firstMatch(trimmed);
              if (match != null) {
                // 仅组三
                digits = match.group(1);
                g3AmountStr = match.group(2);
              }
            }
          }
        }
      }

      if (match == null || digits == null) {
        // 该行不匹配多行格式，交给后续逻辑处理
        normalLines.add(trimmed);
        continue;
      }

      // 解析金额，允许为空
      final g3Amount = (g3AmountStr != null && g3AmountStr.isNotEmpty) ? double.tryParse(g3AmountStr) ?? 0 : 0;
      final g6Amount = (g6AmountStr != null && g6AmountStr.isNotEmpty) ? double.tryParse(g6AmountStr) ?? 0 : 0;

      // 调用统一的 ncode_g3g6 处理逻辑
      final params = '$digits|${g3AmountStr ?? ''}|${g6AmountStr ?? ''}';
      final items = _buildNCodeG3G6Items(params);
      if (items.isNotEmpty) {
        result.addAll(items);
        hasMatched++;
      } else if (g3Amount > 0 || g6Amount > 0) {
        // 有金额但未能生成记录（可能是号码非法），跳过该行
        hasMatched++;
      } else {
        // 没有任何金额，整行跳过
        normalLines.add(trimmed);
      }
    }

    // 至少匹配到2行才算多行模式
    if (hasMatched < 2) return null;

    // 处理未匹配的行
    if (normalLines.isNotEmpty) {
      for (final line in normalLines) {
        final items = _parseLine(line, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
        result.addAll(items);
      }
    }

    return result.isEmpty ? null : result;
  }
}
