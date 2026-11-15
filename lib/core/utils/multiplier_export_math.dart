/// 倍数提取的纯计算逻辑。
///
/// 全部按 0.01 分整数运算，避免 0.45 + 0.45 这类浮点尾巴导致预览与实际不一致。
/// 页面（倍数总览）与测试共同调用这里，确保测试验证的是真实实现而不是副本。
library;

/// 转成 0.01 分整数；非有限值（Infinity/NaN）按 0 处理，避免 round() 抛异常。
int multiplierToCents(double value) {
  if (!value.isFinite) return 0;
  return (value * 100).round();
}

/// (剩余 - 留下) 向下取整到 0.5 档，结果不小于 0、不大于剩余。
double floorToHalfStep(double remaining, double keep) {
  final remainCents = multiplierToCents(remaining);
  if (remainCents <= 0) return 0.0;
  final keepCents = multiplierToCents(keep);
  var rawCents = remainCents - keepCents;
  if (rawCents < 0) rawCents = 0;
  if (rawCents > remainCents) rawCents = remainCents;
  return (rawCents ~/ 50) * 50 / 100.0;
}

/// 合并卡按合计剩余算整档，再从大到小把这一档拆给各原始记录。
///
/// 每条扣减不超过自身剩余，返回 {原始记录id: 本次提取倍数}。
/// 合计不足 0.5 档时返回空 Map（卡片无法提取）。
/// 剩余相同时按 id 升序兜底，保证每次运行分配结果可复现。
Map<int, double> allocateMergedExport({
  required Map<int, double> remainingById,
  double keep = 0,
}) {
  final result = <int, double>{};
  var totalCents = 0;
  for (final remaining in remainingById.values) {
    totalCents += multiplierToCents(remaining);
  }
  final keepCents = multiplierToCents(keep);
  var exportCents = totalCents - keepCents;
  if (exportCents < 0) exportCents = 0;
  if (exportCents > totalCents) exportCents = totalCents;
  exportCents = (exportCents ~/ 50) * 50;
  if (exportCents <= 0) return result;

  final ordered = remainingById.entries.toList()
    ..sort((a, b) {
      final cmp = b.value.compareTo(a.value);
      return cmp != 0 ? cmp : a.key.compareTo(b.key);
    });
  var remainCents = exportCents;
  for (final entry in ordered) {
    if (remainCents <= 0) break;
    final capacityCents = multiplierToCents(entry.value);
    if (capacityCents <= 0) continue;
    final takeCents = capacityCents < remainCents ? capacityCents : remainCents;
    result[entry.key] = takeCents / 100.0;
    remainCents -= takeCents;
  }
  return result;
}