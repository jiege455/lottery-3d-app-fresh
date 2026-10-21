import '../../core/constants/play_types.dart';
import '../../core/utils/batch_parser.dart';
import '../../core/utils/keyword_rule_scanner.dart';
import 'ai_config_service.dart';
import 'ai_recognize_models.dart';
import 'ai_recognize_service.dart';
import 'ai_provider_registry.dart';
import 'ai_result_validator.dart';
import 'ai_recognize_logger.dart';
import 'pattern/user_pattern.dart';
import 'pattern/user_pattern_matcher.dart';
import 'pattern/user_pattern_store.dart';

class _FallbackOutcome {
  final AiRawResponse raw;
  final String actualProviderId;
  final String primaryProviderId;

  const _FallbackOutcome({
    required this.raw,
    required this.actualProviderId,
    required this.primaryProviderId,
  });
}

class AiRecognizeCoordinator {
  static const Set<AiErrorType> _fallbackEligibleErrors = {
    AiErrorType.networkTimeout,
    AiErrorType.serviceUnavailable,
    AiErrorType.authFailed,
  };

  AiRecognizeState _state = AiRecognizeState.idle;
  AiErrorType? _lastErrorType;
  String? _lastErrorMsg;
  String? _lastFilterInfo;
  int _lastResultCount = 0;
  bool _isProcessing = false;
  String? _lastRecognizeProviderId;
  bool _lastFallbackHappened = false;
  String? _pendingFallbackInfo;
  String? _pendingFallbackNotice;

  AiRecognizeState get state => _state;
  AiErrorType? get lastErrorType => _lastErrorType;
  String? get lastErrorMsg => _lastErrorMsg;
  String? get lastFilterInfo => _lastFilterInfo;
  int get lastResultCount => _lastResultCount;
  bool get isProcessing => _isProcessing;
  String? get lastRecognizeProviderId => _lastRecognizeProviderId;
  bool get lastFallbackHappened => _lastFallbackHappened;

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
    return _recognizeCore(
      input: input,
      apiKey: apiKey,
      trigger: trigger,
      model: model,
      forcePlayType: forcePlayType,
      timeoutSeconds: timeoutSeconds,
      lotteryType: lotteryType,
      skipLocalLayers: false,
    );
  }

  /// 长按强制AI识别入口：跳过 L1 本地规则与 L2 用户习惯层，直接走 L3 AI 兜底
  /// （成功后经既有 insertOrUpdate 覆盖旧习惯映射；失败不学习，旧映射保留）。
  /// 签名与 [recognize] 完全同构；单次生效，无任何持久状态。
  Future<List<ParsedItem>> recognizeForceAi({
    required String input,
    required String apiKey,
    required AiTriggerType trigger,
    String model = 'deepseek-chat',
    String? forcePlayType,
    int timeoutSeconds = 30,
    int lotteryType = 1,
  }) async {
    return _recognizeCore(
      input: input,
      apiKey: apiKey,
      trigger: trigger,
      model: model,
      forcePlayType: forcePlayType,
      timeoutSeconds: timeoutSeconds,
      lotteryType: lotteryType,
      skipLocalLayers: true,
    );
  }

  Future<List<ParsedItem>> _recognizeCore({
    required String input,
    required String apiKey,
    required AiTriggerType trigger,
    String model = 'deepseek-chat',
    String? forcePlayType,
    int timeoutSeconds = 30,
    int lotteryType = 1,
    required bool skipLocalLayers,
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
    _lastRecognizeProviderId = null;
    _lastFallbackHappened = false;
    _pendingFallbackInfo = null;
    _pendingFallbackNotice = null;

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

      if (!skipLocalLayers && (forcePlayType == null || forcePlayType == 'auto')) {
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
      final outcome = await _recognizeWithFallback(
        input: input,
        apiKey: apiKey,
        model: model,
        forcePlayType: forcePlayType,
        timeoutSeconds: timeoutSeconds,
        trigger: trigger,
      );
      final rawResponse = outcome.raw;
      providerId = outcome.actualProviderId;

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
      if (_pendingFallbackNotice != null) {
        _lastFilterInfo = _lastFilterInfo == null
            ? _pendingFallbackNotice
            : '$_lastFilterInfo；$_pendingFallbackNotice';
        _pendingFallbackNotice = null;
      }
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
        fallbackInfo: _pendingFallbackInfo,
      );
      _pendingFallbackInfo = null;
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
        fallbackInfo: _pendingFallbackInfo,
      );
      _pendingFallbackInfo = null;
      _pendingFallbackNotice = null;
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
        fallbackInfo: _pendingFallbackInfo,
      );
      _pendingFallbackInfo = null;
      _pendingFallbackNotice = null;
      return [];
    } finally {
      _isProcessing = false;
      stopwatch.stop();
    }
  }

  Future<_FallbackOutcome> _recognizeWithFallback({
    required String input,
    required String apiKey,
    required String model,
    String? forcePlayType,
    required int timeoutSeconds,
    required AiTriggerType trigger,
  }) async {
    final primaryId = await AiConfigService.getActiveProviderId();
    final primaryEnabled =
        await AiConfigService.getProviderEnabledFor(primaryId);

    String headId;
    String headKey;
    String headModel;
    if (primaryEnabled) {
      headId = primaryId;
      headKey = apiKey;
      headModel = model;
    } else {
      final fallbackHead = await _findFirstAvailableProvider();
      if (fallbackHead == null) {
        throw const AiRecognizeException(
            AiErrorType.serviceUnavailable, '无可用AI提供商');
      }
      headId = fallbackHead;
      headKey = (await AiConfigService.getApiKeyFor(headId))!;
      headModel = await AiConfigService.getModelFor(headId);
    }

    final tried = <String>[];
    final segments = <String>[];
    AiErrorType? headErrorType;
    String? headErrorMsg;

    var currentId = headId;
    var currentKey = headKey;
    var currentModel = headModel;
    var isHeadAttempt = true;

    while (true) {
      tried.add(currentId);
      final segmentStopwatch = Stopwatch()..start();
      try {
        final raw = await AiRecognizeService.recognize(
          input: input,
          apiKey: currentKey,
          model: currentModel,
          forcePlayType: forcePlayType,
          timeoutSeconds: timeoutSeconds,
          providerId: currentId,
          fastFail: !isHeadAttempt,
        );
        segmentStopwatch.stop();
        await AiConfigService.saveLastUsedProvider(
          providerId: currentId,
          primaryProviderId: primaryId,
        );
        _lastRecognizeProviderId = currentId;
        _lastFallbackHappened = currentId != primaryId;
        if (currentId != primaryId) {
          final displayName = AiProviderRegistry.byId(currentId).displayName;
          _pendingFallbackNotice = '主选不可用，已切换至$displayName识别';
        }
        _pendingFallbackInfo =
            segments.isEmpty ? null : '${segments.join('→')}→$currentId';
        return _FallbackOutcome(
          raw: raw,
          actualProviderId: currentId,
          primaryProviderId: primaryId,
        );
      } on AiRecognizeException catch (e) {
        segmentStopwatch.stop();
        segments.add('$currentId[${e.errorType.name}]');
        headErrorType ??= e.errorType;
        headErrorMsg ??= e.message;
        AiRecognizeLogger.log(
          trigger: trigger,
          input: input,
          duration: segmentStopwatch.elapsed,
          success: false,
          errorType: e.errorType,
          errorMsg: e.message,
          providerId: currentId,
        );
        final canFallback = _fallbackEligibleErrors.contains(e.errorType);
        final next = canFallback ? await _findNextCandidate(tried: tried) : null;
        if (next == null) {
          await AiConfigService.saveLastUsedProvider(
            providerId: currentId,
            primaryProviderId: primaryId,
          );
          _lastRecognizeProviderId = currentId;
          _lastFallbackHappened = currentId != primaryId;
          _pendingFallbackInfo = segments.join('→');
          if (!canFallback) rethrow;
          throw AiRecognizeException(headErrorType, headErrorMsg);
        }
        currentId = next;
        currentKey = (await AiConfigService.getApiKeyFor(next))!;
        currentModel = await AiConfigService.getModelFor(next);
        isHeadAttempt = false;
      }
    }
  }

  Future<String?> _findFirstAvailableProvider() async {
    for (final config in AiProviderRegistry.all) {
      final enabled =
          await AiConfigService.getProviderEnabledFor(config.providerId);
      if (!enabled) continue;
      final key = await AiConfigService.getApiKeyFor(config.providerId);
      if (key == null || key.isEmpty) continue;
      return config.providerId;
    }
    return null;
  }

  Future<String?> _findNextCandidate({required List<String> tried}) async {
    for (final config in AiProviderRegistry.all) {
      if (tried.contains(config.providerId)) continue;
      final enabled =
          await AiConfigService.getProviderEnabledFor(config.providerId);
      if (!enabled) continue;
      final key = await AiConfigService.getApiKeyFor(config.providerId);
      if (key == null || key.isEmpty) continue;
      return config.providerId;
    }
    return null;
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
    _lastRecognizeProviderId = null;
    _lastFallbackHappened = false;
    _pendingFallbackInfo = null;
    _pendingFallbackNotice = null;
  }
}