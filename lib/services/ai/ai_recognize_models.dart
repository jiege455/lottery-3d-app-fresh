import '../../core/utils/batch_parser.dart';
import '../../core/utils/slang_normalize_result.dart';

enum AiRecognizeState { idle, loading, success, failed }

enum AiTriggerType { autoFallback, manual, manualForce }

enum AiErrorType { networkTimeout, authFailed, parseFailed, serviceUnavailable, emptyResult, busy }

class AiRecognizeItem {
  final String number;
  final String playTypeCode;
  final String playTypeName;
  final double multiplier;
  final int lotteryType;
  final double confidence;

  const AiRecognizeItem({
    required this.number,
    required this.playTypeCode,
    required this.playTypeName,
    this.multiplier = 1.0,
    this.lotteryType = 1,
    this.confidence = 1.0,
  });

  factory AiRecognizeItem.fromJson(Map<String, dynamic> json) {
    return AiRecognizeItem(
      number: (json['number'] ?? '').toString().trim(),
      playTypeCode: (json['playTypeCode'] ?? json['playType'] ?? '').toString().trim(),
      playTypeName: (json['playTypeName'] ?? json['playName'] ?? '').toString().trim(),
      multiplier: (json['multiplier'] as num?)?.toDouble() ?? 1.0,
      lotteryType: (json['lotteryType'] as num?)?.toInt() ?? 1,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'number': number,
    'playTypeCode': playTypeCode,
    'playTypeName': playTypeName,
    'multiplier': multiplier,
    'lotteryType': lotteryType,
    'confidence': confidence,
  };
}

class AiRawResponse {
  final String rawText;
  final List<AiRecognizeItem> items;
  final int truncatedChars;
  final List<SlangHit> slangHits;

  const AiRawResponse({
    required this.rawText,
    required this.items,
    this.truncatedChars = 0,
    this.slangHits = const [],
  });
}

class AiValidationResult {
  final List<ParsedItem> validItems;
  final int filteredCount;
  final bool truncated;
  final int lowConfidenceCount;

  const AiValidationResult({
    required this.validItems,
    this.filteredCount = 0,
    this.truncated = false,
    this.lowConfidenceCount = 0,
  });
}

class AiRecognizeResult {
  final List<ParsedItem> items;
  final AiRecognizeState state;
  final AiErrorType? errorType;
  final String? errorMsg;
  final Duration duration;

  const AiRecognizeResult({
    required this.items,
    required this.state,
    this.errorType,
    this.errorMsg,
    this.duration = Duration.zero,
  });
}

class AiConfig {
  final String? apiKey;
  final String model;
  final bool enabled;
  final int timeoutSeconds;
  final String providerId;

  const AiConfig({
    this.apiKey,
    this.model = 'deepseek-chat',
    this.enabled = false,
    this.timeoutSeconds = 30,
    this.providerId = 'deepseek',
  });

  AiConfig copyWith({
    String? apiKey,
    String? model,
    bool? enabled,
    int? timeoutSeconds,
    String? providerId,
  }) {
    return AiConfig(
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      enabled: enabled ?? this.enabled,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
      providerId: providerId ?? this.providerId,
    );
  }
}

class AiLastUsedInfo {
  final String providerId;
  final String primaryProviderId;
  final DateTime happenedAt;

  const AiLastUsedInfo({
    required this.providerId,
    required this.primaryProviderId,
    required this.happenedAt,
  });

  bool get fallbackHappened => providerId != primaryProviderId;
}

class AiRecognizeException implements Exception {
  final AiErrorType errorType;
  final String message;

  const AiRecognizeException(this.errorType, this.message);

  @override
  String toString() => 'AiRecognizeException($errorType): $message';
}