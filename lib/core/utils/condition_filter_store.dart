import 'package:shared_preferences/shared_preferences.dart';
import '../../models/bet_record.dart';

const Set<String> kDirectPlayCodes = {'single', 'baozi_single'};

class ParsedNumberResult {
  final List<String> validNumbers;
  final List<String> invalidTokens;

  const ParsedNumberResult({
    this.validNumbers = const [],
    this.invalidTokens = const [],
  });
}

class ConditionFilterState {
  final bool enabled;
  final Set<String> fuNumbers;
  final Set<String> tiNumbers;

  const ConditionFilterState({
    this.enabled = false,
    this.fuNumbers = const {},
    this.tiNumbers = const {},
  });
}

class CondExportCandidates {
  final List<BetRecord> candidates;
  final Map<int, List<int>> mergedIdMap;
  final int totalCount;

  const CondExportCandidates({
    this.candidates = const [],
    this.mergedIdMap = const {},
    this.totalCount = 0,
  });
}

ParsedNumberResult parseNumberInput(String rawText) {
  if (rawText.trim().isEmpty) {
    return const ParsedNumberResult();
  }
  final tokens = rawText
      .split(RegExp(r'[,，、;；\s]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) {
    return const ParsedNumberResult();
  }
  final valid = <String>[];
  final invalid = <String>[];
  for (final token in tokens) {
    if (RegExp(r'^\d{3}$').hasMatch(token)) {
      if (!valid.contains(token)) {
        valid.add(token);
      }
    } else {
      invalid.add(token);
    }
  }
  return ParsedNumberResult(validNumbers: valid, invalidTokens: invalid);
}

bool isConditionHit({
  required String playType,
  required String number,
  required int lotteryType,
  required Set<String> fuNumbers,
  required Set<String> tiNumbers,
}) {
  if (!kDirectPlayCodes.contains(playType)) return false;
  if (lotteryType == 1) return fuNumbers.contains(number);
  if (lotteryType == 2) return tiNumbers.contains(number);
  return false;
}

CondExportCandidates buildExportCandidates({
  required List<BetRecord> allBets,
  required List<BetRecord> filteredBets,
  required Map<int, List<int>> displayMergedIdMap,
  required Set<int> selectedIds,
  required Set<String> fuNumbers,
  required Set<String> tiNumbers,
  required bool sortDesc,
  int lotteryTypeFilter = 0,
}) {
  final byKey = <String, List<BetRecord>>{};
  for (final bet in allBets) {
    if (bet.id == null) continue;
    if (bet.remainingMultiplier <= 0.001) continue;
    if (lotteryTypeFilter > 0 && bet.lotteryType != lotteryTypeFilter) {
      continue;
    }
    if (!isConditionHit(
      playType: bet.playType,
      number: bet.number,
      lotteryType: bet.lotteryType,
      fuNumbers: fuNumbers,
      tiNumbers: tiNumbers,
    )) {
      continue;
    }
    final key = '${bet.number}_${bet.playType}_${bet.lotteryType}';
    byKey.putIfAbsent(key, () => []).add(bet);
  }

  final candidates = <BetRecord>[];
  final mergedIdMap = <int, List<int>>{};
  for (final group in byKey.values) {
    if (group.length == 1) {
      final bet = group.first;
      candidates.add(bet);
      mergedIdMap[bet.id!] = [bet.id!];
    } else {
      double sumMultiplier = 0;
      double sumExported = 0;
      final ids = <int>[];
      for (final bet in group) {
        sumMultiplier += bet.multiplier;
        sumExported += bet.exportedMultiplier;
        ids.add(bet.id!);
      }
      final representative = group.first.copyWith(
        multiplier: sumMultiplier,
        exportedMultiplier: sumExported,
      );
      candidates.add(representative);
      mergedIdMap[representative.id!] = ids;
    }
  }

  for (final bet in filteredBets) {
    if (bet.id == null) continue;
    if (!selectedIds.contains(bet.id)) continue;
    if (kDirectPlayCodes.contains(bet.playType)) continue;
    candidates.add(bet);
    final originalIds = displayMergedIdMap[bet.id];
    if (originalIds != null && originalIds.length > 1) {
      mergedIdMap[bet.id!] = originalIds;
    }
  }

  candidates.sort((a, b) =>
      sortDesc ? b.remainingMultiplier.compareTo(a.remainingMultiplier) : a.remainingMultiplier.compareTo(b.remainingMultiplier));

  return CondExportCandidates(
    candidates: candidates,
    mergedIdMap: mergedIdMap,
    totalCount: candidates.length,
  );
}

class CondFilterStore {
  static const String _keyEnabled = 'multiplier_condition_filter_enabled';
  static const String _keyNumbersFu = 'multiplier_condition_filter_numbers_fu';
  static const String _keyNumbersTi = 'multiplier_condition_filter_numbers_ti';

  static Future<ConditionFilterState> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(_keyEnabled) ?? false;
      final fu = prefs.getStringList(_keyNumbersFu) ?? const [];
      final ti = prefs.getStringList(_keyNumbersTi) ?? const [];
      return ConditionFilterState(
        enabled: enabled,
        fuNumbers: fu.toSet(),
        tiNumbers: ti.toSet(),
      );
    } catch (_) {
      return const ConditionFilterState();
    }
  }

  static Future<bool> saveEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setBool(_keyEnabled, enabled);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> saveNumbers({
    required int lotteryType,
    required Set<String> numbers,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = numbers.toList()..sort();
      if (lotteryType == 1) {
        return await prefs.setStringList(_keyNumbersFu, list);
      }
      if (lotteryType == 2) {
        return await prefs.setStringList(_keyNumbersTi, list);
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}
enum InvalidTokenReason { digitLength, nonDigitChars }

class InvalidItem {
  final String token;
  final InvalidTokenReason reason;

  const InvalidItem({required this.token, required this.reason});
}

class NumberPreviewResult {
  final List<String> netNewNumbers;
  final List<InvalidItem> invalidItems;
  final List<String> existingDuplicates;
  final List<String> inInputDuplicates;
  final int totalCountAfterSave;

  const NumberPreviewResult({
    this.netNewNumbers = const [],
    this.invalidItems = const [],
    this.existingDuplicates = const [],
    this.inInputDuplicates = const [],
    this.totalCountAfterSave = 0,
  });
}

NumberPreviewResult buildNumberPreview({
  required String rawText,
  required Set<String> existingNumbers,
}) {
  final parsed = parseNumberInput(rawText);

  final netNew = <String>[];
  final existingDups = <String>[];
  for (final token in parsed.validNumbers) {
    if (existingNumbers.contains(token)) {
      existingDups.add(token);
    } else {
      netNew.add(token);
    }
  }

  final invalidItems = <InvalidItem>[];
  for (final token in parsed.invalidTokens) {
    final reason = RegExp(r'^\d+$').hasMatch(token)
        ? InvalidTokenReason.digitLength
        : InvalidTokenReason.nonDigitChars;
    invalidItems.add(InvalidItem(token: token, reason: reason));
  }

  final inInputDups = <String>[];
  final seen = <String>{};
  final tokens = rawText
      .split(RegExp(r'[,，、;；\s]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  for (final token in tokens) {
    if (!RegExp(r'^\d{3}$').hasMatch(token)) continue;
    if (seen.contains(token)) {
      inInputDups.add(token);
    } else {
      seen.add(token);
    }
  }

  return NumberPreviewResult(
    netNewNumbers: netNew,
    invalidItems: invalidItems,
    existingDuplicates: existingDups,
    inInputDuplicates: inInputDups,
    totalCountAfterSave: existingNumbers.length + netNew.length,
  );
}

String invalidReasonLabel(InvalidTokenReason reason) {
  switch (reason) {
    case InvalidTokenReason.digitLength:
      return '位数不符';
    case InvalidTokenReason.nonDigitChars:
      return '含非数字字符';
  }
}