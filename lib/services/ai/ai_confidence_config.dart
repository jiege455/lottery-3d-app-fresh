class AiConfidenceConfig {
  static const double threshold = 0.5;
  static const double fallbackConfidence = 1.0;

  static bool isAbnormal(double confidence) {
    return confidence.isNaN ||
        confidence.isInfinite ||
        confidence < 0 ||
        confidence > 1;
  }

  static bool isLowConfidence(double confidence) {
    if (isAbnormal(confidence)) return false;
    return confidence < threshold;
  }
}