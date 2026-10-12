import '../../core/constants/play_types.dart';
import '../../core/utils/batch_parser.dart';
import 'ai_confidence_config.dart';
import 'ai_recognize_models.dart';

class AiResultValidator {
  static const int _maxResults = BatchParser.previewMax;

  static AiValidationResult validateAndConvert({
    required List<AiRecognizeItem> items,
    int lotteryType = 1,
  }) {
    final lowConfidenceCount = _countLowConfidence(items);

    final validItems = <ParsedItem>[];
    int filteredCount = 0;
    bool truncated = false;

    final playTypeMap = <String, PlayTypeConfig>{};
    for (final pt in PlayTypes.all) {
      playTypeMap[pt.code] = pt;
    }

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      if (validItems.length >= _maxResults) {
        truncated = true;
        filteredCount += items.length - i;
        break;
      }

      final config = playTypeMap[item.playTypeCode];
      if (config == null) {
        filteredCount++;
        continue;
      }

      final normalizedNumber = _normalizeNumber(item.number, item.playTypeCode);
      if (!_isValidNumber(normalizedNumber, item.playTypeCode)) {
        filteredCount++;
        continue;
      }

      double multiplier = item.multiplier;
      if (multiplier <= 0 || multiplier.isNaN || multiplier.isInfinite) {
        multiplier = 1.0;
      }

      final parsedItem = ParsedItem(
        number: normalizedNumber,
        playType: config.code,
        playTypeName: config.name,
        multiplier: multiplier,
        color: config.color,
        baseAmount: config.baseAmount,
        isMultiplierCustomized: (multiplier - 1.0).abs() > 0.001,
        lotteryType: item.lotteryType > 0 ? item.lotteryType : lotteryType,
      );

      validItems.add(parsedItem);
    }

    return AiValidationResult(
      validItems: validItems,
      filteredCount: filteredCount,
      truncated: truncated,
      lowConfidenceCount: lowConfidenceCount,
    );
  }

  static int _countLowConfidence(List<AiRecognizeItem> items) {
    int count = 0;
    for (final item in items) {
      if (AiConfidenceConfig.isAbnormal(item.confidence)) continue;
      if (AiConfidenceConfig.isLowConfidence(item.confidence)) count++;
    }
    return count;
  }

  static String _normalizeNumber(String number, String playTypeCode) {
    if (number.isEmpty) return number;
    switch (playTypeCode) {
      case 'single':
      case 'group3':
      case 'group6':
      case 'baozi_single':
        final digits = number.replaceAll(RegExp(r'[^\d]'), '');
        return digits.length >= 3 ? digits.substring(0, 3) : digits;
      case 'dan':
        final digits = number.replaceAll(RegExp(r'[^\d]'), '');
        return digits.isNotEmpty ? digits.substring(0, 1) : digits;
      default:
        return number;
    }
  }

  static bool _isValidNumber(String number, String playTypeCode) {
    if (number.isEmpty) return false;

    switch (playTypeCode) {
      case 'single':
      case 'group3':
      case 'group6':
      case 'baozi_single':
        return number.length == 3 && RegExp(r'^\d{3}$').hasMatch(number);

      case 'dan':
        return number.length == 1 && RegExp(r'^\d$').hasMatch(number);

      case 'pos1':
        return RegExp(r'^\d{1,3}$').hasMatch(number);

      case 'pos2':
        return RegExp(r'^[\d*\-]+$').hasMatch(number);

      case 'g3_2':
        return RegExp(r'^\d{2}$').hasMatch(number);
      case 'g3_3':
      case 'g6_4':
      case 'fs_3':
      case 'zq6_3':
        return RegExp(r'^\d{3,}$').hasMatch(number);
      case 'g3_4':
      case 'g6_5':
      case 'fs_4':
      case 'zq6_4':
        return RegExp(r'^\d{4,}$').hasMatch(number);
      case 'g3_5':
      case 'g6_6':
      case 'fs_5':
      case 'zq6_5':
        return RegExp(r'^\d{5,}$').hasMatch(number);
      case 'g3_6':
      case 'g6_7':
      case 'fs_6':
      case 'zq6_6':
        return RegExp(r'^\d{6,}$').hasMatch(number);
      case 'g3_7':
      case 'g6_8':
      case 'fs_7':
      case 'zq6_7':
        return RegExp(r'^\d{7,}$').hasMatch(number);
      case 'g3_8':
      case 'g6_9':
      case 'fs_8':
      case 'zq6_8':
        return RegExp(r'^\d{8,}$').hasMatch(number);
      case 'g3_9':
      case 'fs_9':
      case 'zq6_9':
        return RegExp(r'^\d{9,}$').hasMatch(number);

      case 'g6_dt2':
      case 'g3_dt2':
        return RegExp(r'^\d{3,}$').hasMatch(number);
      case 'g6_dt3':
      case 'g3_dt3':
        return RegExp(r'^\d{4,}$').hasMatch(number);
      case 'g6_dt4':
      case 'g3_dt4':
        return RegExp(r'^\d{5,}$').hasMatch(number);
      case 'g6_dt5':
      case 'g3_dt5':
        return RegExp(r'^\d{6,}$').hasMatch(number);
      case 'g6_dt6':
      case 'g3_dt6':
        return RegExp(r'^\d{7,}$').hasMatch(number);
      case 'g6_dt7':
      case 'g3_dt7':
        return RegExp(r'^\d{8,}$').hasMatch(number);
      case 'g6_dt8':
      case 'g3_dt8':
        return RegExp(r'^\d{9,}$').hasMatch(number);
      case 'g6_dt9':
      case 'g3_dt9':
        return RegExp(r'^\d{10,}$').hasMatch(number);

      case 'zbl_g6_1':
        return RegExp(r'^\d{1,}$').hasMatch(number);
      case 'zbl_g6_2':
        return RegExp(r'^\d{2,}$').hasMatch(number);
      case 'zbl_g6_3':
        return RegExp(r'^\d{3,}$').hasMatch(number);
      case 'zbl_g6_4':
        return RegExp(r'^\d{4,}$').hasMatch(number);
      case 'zbl_g6_5':
        return RegExp(r'^\d{5,}$').hasMatch(number);
      case 'zbl_g6_6':
        return RegExp(r'^\d{6,}$').hasMatch(number);

      case 'shuangfei_g3':
      case 'shuangfei_g6':
        return RegExp(r'^\d{3}$').hasMatch(number);

      case 'zq3_2':
        return RegExp(r'^\d{2,}$').hasMatch(number);
      case 'zq3_3':
        return RegExp(r'^\d{3,}$').hasMatch(number);
      case 'zq3_4':
        return RegExp(r'^\d{4,}$').hasMatch(number);
      case 'zq3_5':
        return RegExp(r'^\d{5,}$').hasMatch(number);
      case 'zq3_6':
        return RegExp(r'^\d{6,}$').hasMatch(number);
      case 'zq3_7':
        return RegExp(r'^\d{7,}$').hasMatch(number);
      case 'zq3_8':
        return RegExp(r'^\d{8,}$').hasMatch(number);
      case 'zq3_9':
        return RegExp(r'^\d{9,}$').hasMatch(number);

      default:
        return RegExp(r'^[\d\*\-]+$').hasMatch(number);
    }
  }
}