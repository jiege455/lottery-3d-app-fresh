import '../../core/utils/batch_parser.dart';

enum RecognizeLayer { localRule, userPattern, aiFallback, empty }

class LayeredDiagnosis {
  final bool l1Hit;
  final String? l1Detail;
  final Duration l1Duration;
  final bool l2Hit;
  final String? l2Detail;
  final Duration l2Duration;
  final bool l3Hit;
  final String? l3Detail;
  final Duration l3Duration;
  final String? slangHits;
  final int? truncatedChars;

  const LayeredDiagnosis({
    this.l1Hit = false,
    this.l1Detail,
    this.l1Duration = Duration.zero,
    this.l2Hit = false,
    this.l2Detail,
    this.l2Duration = Duration.zero,
    this.l3Hit = false,
    this.l3Detail,
    this.l3Duration = Duration.zero,
    this.slangHits,
    this.truncatedChars,
  });

  String get summary {
    final parts = <String>[];
    parts.add('L1:${l1Hit ? '命中' : '未命中'}(${l1Duration.inMilliseconds}ms)');
    parts.add('L2:${l2Hit ? '命中' : '未命中'}(${l2Duration.inMilliseconds}ms)');
    parts.add('L3:${l3Hit ? '命中' : '未命中'}(${l3Duration.inMilliseconds}ms)');
    if (slangHits != null && slangHits!.isNotEmpty) {
      parts.add('归一化:$slangHits');
    }
    if (truncatedChars != null && truncatedChars! > 0) {
      parts.add('截断:$truncatedChars字符');
    }
    return parts.join(' | ');
  }
}

class LayeredRecognizeResult {
  final List<ParsedItem> items;
  final RecognizeLayer layer;
  final LayeredDiagnosis diagnosis;

  const LayeredRecognizeResult({
    this.items = const [],
    this.layer = RecognizeLayer.empty,
    this.diagnosis = const LayeredDiagnosis(),
  });
}