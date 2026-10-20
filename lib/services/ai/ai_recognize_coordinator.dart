import '../../core/constants/play_types.dart';
import '../../core/utils/batch_parser.dart';
import '../../core/utils/keyword_rule_scanner.dart';
import 'ai_config_service.dart';
import 'ai_recognize_models.dart';
import 'ai_recognize_service.dart';
import 'ai_result_validator.dart';
import 'ai_recognize_logger.dart';
import 'pattern/user_pattern.dart';
import 'pattern/user_pattern_matcher.dart';
import 'pattern/user_pattern_store.dart';

class AiRecognizeCoordinator {
  AiRecognizeState _state = AiRecognizeState.idle;
  AiErrorType? _lastErrorType;
  String? _lastErrorMsg;
  String? _lastFilterInfo;
  int _lastResultCount = 0;
  bool _isProcessing = false;

  AiRecognizeState get state => _state;
  AiErrorType? get lastErrorType => _lastErrorType;
  String? get lastErrorMsg => _lastErrorMsg;
  String? get lastFilterInfo => _lastFilterInfo;
  int get lastResultCount => _lastResultCount;
  bool get isProcessing => _isProcessing;

  static String getErrorMessage(AiErrorType errorType) {
    switch (errorType) {
      case AiErrorType.networkTimeout:
        return 'AI识别超时，请检查网络后重试';
      case AiErrorType.authFailed:
        return 'API Key无效，请在设置中检查配置';
      case AiErrorType.parseFailed:
        return 'AI返回格式异常，请重试或调整输入';
      case AiErrorType.serviceUnavailable:
        return 'AI服务暂不可用，请稍后重试';
      case AiErrorType.emptyResult:
        return 'AI未识别出有效投注内容，请调整输入';
      case AiErrorType.busy:
        return '正在处理中，请稍候';
    }
  }

  Future<List<ParsedItem>> recognize({
    required String input,
    required String apiKey,
    required AiTriggerType trigger,
    String model = 'deepseek-chat',
    String? forcePlayType,
    int timeoutSeconds = 30,
    int lotteryType = 1,
  }) async {
    if (_isProcessing) {
      _lastErrorType = AiErrorType.busy;
      _lastErrorMsg = getErrorMessage(AiErrorType.busy);
      AiRecognizeLogger.log(
        trigger: trigger,
        input: input,
        duration: Duration.zero,
        success: false,
        errorType: AiErrorType.busy,
        errorMsg: _lastErrorMsg,
      );
      return [];
    }

    final stopwatch = Stopwatch()..start();
    var providerId = 'deepseek';
    _isProcessing = true;
    _state = AiRecognizeState.loading;
    _lastErrorType = null;
    _lastErrorMsg = null;
    _lastFilterInfo = null;

    try {
      if (input.trim().isEmpty) {
        _state = AiRecognizeState.failed;
        _lastErrorType = AiErrorType.emptyResult;
        _lastErrorMsg = getErrorMessage(AiErrorType.emptyResult);
        AiRecognizeLogger.log(
          trigger: trigger,
          input: input,
          duration: stopwatch.elapsed,
          success: false,
          errorType: AiErrorType.emptyResult,
          errorMsg: _lastErrorMsg,
        );
        return [];
      }

      if (forcePlayType == null || forcePlayType == 'auto') {
        final l1Result = KeywordRuleScanner.scan(input: input, lotteryType: lotteryType);
        if (l1Result.hit) {
          _state = AiRecognizeState.success;
          _lastResultCount = l1Result.items.length;
          _lastFilterInfo = '本地规则识别';
          AiRecognizeLogger.log(
            trigger: trigger,
            input: input,
            resultCount: l1Result.items.length,
            duration: stopwatch.elapsed,
            success: true,
            preprocessInfo: 'L1:${l1Result.matchedKeyword}',
          );
          _saveLearningRecord(input, l1Result.items);
          return l1Result.items;
        }

        try {
          final l2Result = await UserPatternMatcher.match(input: input, lotteryType: lotteryType);
          if (l2Result.hit && l2Result.pattern != null) {
            final l2Items = _constructItemsFromPattern(input, l2Result.pattern!, lotteryType);
            if (l2Items.isNotEmpty) {
              _state = AiRecognizeState.success;
              _lastResultCount = l2Items.length;
              _lastFilterInfo = '用户习惯识别';
              AiRecognizeLogger.log(
                trigger: trigger,
                input: input,
                resultCount: l2Items.length,
                duration: stopwatch.elapsed,
                success: true,
                preprocessInfo: 'L2:${l2Result.pattern!.playTypeCode}',
              );
              _saveLearningRecord(input, l2Items);
              return l2Items;
            }
          }
        } catch (e) {
          // L2异常降级至L3
        }
      }

      providerId = await AiConfigService.getActiveProviderId();
      final rawResponse = await AiRecognizeService.recognize(
        input: input,
        apiKey: apiKey,
        model: model,
        forcePlayType: forcePlayType,
        timeoutSeconds: timeoutSeconds,
        providerId: providerId,
      );

      if (rawResponse.items.isEmpty) {
        _state = AiRecognizeState.failed;
        _lastErrorType = AiErrorType.emptyResult;
        _lastErrorMsg = getErrorMessage(AiErrorType.emptyResult);
        _lastResultCount = 0;
        AiRecognizeLogger.log(
          trigger: trigger,
          input: input,
          rawResponse: rawResponse.rawText,
          resultCount: 0,
          duration: stopwatch.elapsed,
          success: false,
          errorType: AiErrorType.emptyResult,
          errorMsg: _lastErrorMsg,
          providerId: providerId,
        );
        return [];
      }

      final validationResult = AiResultValidator.validateAndConvert(
        items: rawResponse.items,
        lotteryType: lotteryType,
      );

      if (validationResult.validItems.isEmpty) {
        _state = AiRecognizeState.failed;
        _lastErrorType = AiErrorType.parseFailed;
        _lastErrorMsg = getErrorMessage(AiErrorType.parseFailed);
        _lastResultCount = 0;
        AiRecognizeLogger.log(
          trigger: trigger,
          input: input,
          rawResponse: rawResponse.rawText,
          resultCount: 0,
          duration: stopwatch.elapsed,
          success: false,
          errorType: AiErrorType.parseFailed,
          errorMsg: '校验后无有效条目(filtered=${validationResult.filteredCount})',
          providerId: providerId,
        );
        return [];
      }

      _state = AiRecognizeState.success;
      _lastResultCount = validationResult.validItems.length;
      final parts = <String>[];
      if (validationResult.filteredCount > 0) {
        parts.add('识别${rawResponse.items.length}条，过滤${validationResult.filteredCount}条，保留${validationResult.validItems.length}条');
      }
      if (validationResult.truncated) {
        parts.add('已截断至${validationResult.validItems.length}条');
      }
      if (validationResult.lowConfidenceCount > 0) {
        parts.add('${validationResult.lowConfidenceCount}条识别结果置信度较低，请核对');
      }
      if (rawResponse.truncatedChars > 0) {
        parts.add('输入过长，已截断后${rawResponse.truncatedChars}字符，如需识别全部内容请分段输入');
      }
      _lastFilterInfo = parts.isEmpty ? null : parts.join('；');
      final preSummary = rawResponse.slangHits.isEmpty
          ? null
          : rawResponse.slangHits.map((h) => '${h.original}→${h.replacement}×${h.count}').join(', ');
      AiRecognizeLogger.log(
        trigger: trigger,
        input: input,
        rawResponse: rawResponse.rawText,
        resultCount: validationResult.validItems.length,
        duration: stopwatch.elapsed,
        success: true,
        preprocessInfo: preSummary,
        providerId: providerId,
      );
      _saveLearningRecord(input, validationResult.validItems);
      return validationResult.validItems;
    } on AiRecognizeException catch (e) {
      _state = AiRecognizeState.failed;
      _lastErrorType = e.errorType;
      _lastErrorMsg = getErrorMessage(e.errorType);
      _lastResultCount = 0;
      AiRecognizeLogger.log(
        trigger: trigger,
        input: input,
        duration: stopwatch.elapsed,
        success: false,
        errorType: e.errorType,
        errorMsg: e.message,
        providerId: providerId,
      );
      return [];
    } catch (e) {
      _state = AiRecognizeState.failed;
      _lastErrorType = AiErrorType.serviceUnavailable;
      _lastErrorMsg = getErrorMessage(AiErrorType.serviceUnavailable);
      _lastResultCount = 0;
      AiRecognizeLogger.log(
        trigger: trigger,
        input: input,
        duration: stopwatch.elapsed,
        success: false,
        errorType: AiErrorType.serviceUnavailable,
        errorMsg: e.toString(),
        providerId: providerId,
      );
      return [];
    } finally {
      _isProcessing = false;
      stopwatch.stop();
    }
  }

  void _saveLearningRecord(String input, List<ParsedItem> items) {
    if (items.isEmpty) return;
    try {
      final first = items.first;
      UserPatternStore.save(
        input: input,
        playTypeCode: first.playType,
        playTypeName: first.playTypeName,
      );
    } catch (_) {}
  }

  List<ParsedItem> _constructItemsFromPattern(String input, UserPattern pattern, int lotteryType) {
    PlayTypeConfig? config;
    for (final pt in PlayTypes.all) {
      if (pt.code == pattern.playTypeCode) {
        config = pt;
        break;
      }
    }
    if (config == null) return [];

    final numberRegex = RegExp(r'\d{1,3}');
    final matches = numberRegex.allMatches(input);
    if (matches.isEmpty) return [];

    return matches.map((m) {
      final number = m.group(0)!;
      return ParsedItem(
        number: number,
        playType: config!.code,
        playTypeName: config.name,
        multiplier: 1.0,
        color: config.color,
        baseAmount: config.baseAmount,
        lotteryType: lotteryType,
      );
    }).toList();
  }

  void reset() {
    _state = AiRecognizeState.idle;
    _lastErrorType = null;
    _lastErrorMsg = null;
    _lastFilterInfo = null;
    _lastResultCount = 0;
    _isProcessing = false;
  }
}