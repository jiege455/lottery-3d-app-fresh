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

  static final RegExp _zhuanQuanRegex = RegExp(r'^(\d{2,9})\s*转圈组([六三63])\s*([*×xX]?\d*\.?\d*)\s*(倍|米|元)?$');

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
    '转圈组六', '转圈组三', '直组各',
    '双飞对子', '双飞组六',
    '豹子直选', '豹子全包',
    '一码定位', '二码定位',
    '复式全包', '组三全包', '组六全包',
    '前两位', '后两位', '前两码', '后两码', // 兼容"位"和"码"两种说法
    '直选', '组三', '组六', '独胆',
    '复式', '和数', '组选',
    '豹子',
    '大小', '单双',
    '百位', '十位', '个位',
    '首尾',
    '大', '小', '单', '双',
    '跨',
    '百', '十', '个',
    '各', '元', '福', '体',
    '全包',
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

  static String _preprocessInput(String input) {
    // Clean PaddleOCR Markdown artifacts: backticks, ## headings, **bold**, *italic*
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
    final lines = text.split('\n');
    final processedLines = <String>[];
    for (final line in lines) {
      var stripped = line.trim();
      stripped = stripped.replaceFirst(RegExp(r'^(福(彩)?|体(彩)?|排列三):\s*'), '');
      var processed = _filterUnrecognizedChinese(stripped);
      processed = _ensurePrefixColon(processed);
      processedLines.add(processed);
    }
    return processedLines.join('\n');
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

            final hasDup = _hasDuplicateDigit(num);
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

            final hasDup = _hasDuplicateDigit(num);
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
      if (count < 2 || count > 9) {
        normalLines.add(trimmed);
        continue;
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
      playTypeCode = 'g3_$count';
    } else {
      if (count <= 3) {
        if (count == 2) {
          playTypeCode = 'g3_2';
        } else if (count == 3) {
          final hasDup = _hasDuplicateDigit(digits);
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

    final multiLinePosResult = _tryParseMultiLinePosition(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (multiLinePosResult != null) return multiLinePosResult;

    final shuangFeiResult = _tryParseShuangFei(input, forcePlayType: forcePlayType, defaultMultiplier: defaultMultiplier);
    if (shuangFeiResult != null) return shuangFeiResult;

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
          final hasDup = _hasDuplicateDigit(numStr);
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
    if (RegExp(r'^(前两[位码]|后两[位码]|首尾)[,，：:]\d{2}$').hasMatch(clean)) return 'pos2'; // 兼容"位/码"和多种分隔符
    if (RegExp(r'^\d{2}[\*\-]$').hasMatch(clean) || RegExp(r'^[\*\-]\d{2}$').hasMatch(clean) || RegExp(r'^\d[\*\-]\d$').hasMatch(clean)) return 'pos2';
    final spanMatch = RegExp(r'^(\d)跨').firstMatch(clean);
    if (spanMatch != null) return 'span${spanMatch.group(1)}';
    if (RegExp(r'^\d{3},\d{3}$').hasMatch(clean)) {
      final parts = clean.split(',');
      final hasPair = _hasDuplicateDigit(parts[0]) || _hasDuplicateDigit(parts[1]);
      return hasPair ? 'shuangfei_g3' : 'shuangfei_g6';
    }
    if (RegExp(r'^\d{3}$').hasMatch(clean)) return _hasDuplicateDigit(clean) ? 'group3' : 'group6';
    final numVal = int.tryParse(clean);
    if (numVal != null && numVal >= 0 && numVal <= 27) return 'sum_$numVal';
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

  static bool _hasDuplicateDigit(String s) => s.split('').toSet().length < s.length;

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
}
