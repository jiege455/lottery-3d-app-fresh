import '../../core/utils/batch_parser.dart';
import 'ai_recognize_models.dart';
import 'ai_recognize_service.dart';
import 'ai_result_validator.dart';
import 'ai_recognize_logger.dart';

class AiRecognizeCoordinator {
  AiRecognizeState _state = AiRecognizeState.idle;
  AiErrorType? _lastErrorType;
  String? _lastErrorMsg;
  int _lastResultCount = 0;
  bool _isProcessing = false;

  AiRecognizeState get state => _state;
  AiErrorType? get lastErrorType => _lastErrorType;
  String? get lastErrorMsg => _lastErrorMsg;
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
    if (_isProcessing) return [];

    final stopwatch = Stopwatch()..start();
    _isProcessing = true;
    _state = AiRecognizeState.loading;
    _lastErrorType = null;
    _lastErrorMsg = null;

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

      final rawResponse = await AiRecognizeService.recognize(
        input: input,
        apiKey: apiKey,
        model: model,
        forcePlayType: forcePlayType,
        timeoutSeconds: timeoutSeconds,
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
        );
        return [];
      }

      _state = AiRecognizeState.success;
      _lastResultCount = validationResult.validItems.length;
      AiRecognizeLogger.log(
        trigger: trigger,
        input: input,
        rawResponse: rawResponse.rawText,
        resultCount: validationResult.validItems.length,
        duration: stopwatch.elapsed,
        success: true,
      );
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
      );
      return [];
    } finally {
      _isProcessing = false;
      stopwatch.stop();
    }
  }

  void reset() {
    _state = AiRecognizeState.idle;
    _lastErrorType = null;
    _lastErrorMsg = null;
    _lastResultCount = 0;
    _isProcessing = false;
  }
}