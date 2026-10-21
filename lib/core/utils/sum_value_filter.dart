/// 倍数总览·和值显示筛选纯函数（决策 D1-C）
///
/// 和值 = 3 位号码各位数字之和（'358'→16、'000'→0、'999'→27，取值域 0~27）。
/// 供 multiplier_overview_page 的 `_matchSumValue` 一行委托与单元测试直测消费。
/// 零 Flutter 依赖、零状态、零副作用，仅 dart:core 能力。
library;

/// 计算 3 位纯数字号码的各位数字之和。
///
/// 前置条件：无（内部自校验）。非 3 位纯数字输入（空串、'5'、'1234'、'1:234'、
/// '百位,5' 等全部非法形态）返回 -1 作为防御标记，不抛异常。
/// 调用方须先做三码豁免判定（见 [matchSumValue]），不得将 -1 参与业务判定。
///
/// 示例：`sumOfDigits('358') == 16`、`sumOfDigits('000') == 0`、
/// `sumOfDigits('999') == 27`、`sumOfDigits('012') == 3`、`sumOfDigits('5') == -1`。
///
/// 性能：O(3) codeUnit 逐位累加，无字符串 split / 无 int.parse / 无 RegExp 对象分配。
int sumOfDigits(String number) {
  if (number.length != 3) return -1;
  var sum = 0;
  for (final c in number.codeUnits) {
    if (c < 48 || c > 57) return -1;
    sum += c - 48;
  }
  return sum;
}

/// 和值筛选匹配判定（OR 关系，对齐页面胆码/形态筛选的先例语义）。
///
/// 三段式判定：
/// - 段 1 空集合守卫：[selectedSumValues] 为空 → 返回 true（不过滤）；
/// - 段 2 非三码豁免：号码非 3 位纯数字（独胆/定位/双飞/转圈等）→ 返回 true
///   （原样保留，不参与和值过滤）；
/// - 段 3 OR 谓词：三码号码的各位数字之和 ∈ [selectedSumValues] → 返回 true
///   （任一命中即通过）。
///
/// 豹子号正常参与（'000'→0 可命中 `{0}`，与形态筛选排除豹子是有意差异）。
/// 超域元素无害（如集合含 99 永不命中，函数自身不校验取值域）。
/// 全选 0~27 全部 28 个值对全体三码号码等价于不过滤。
/// 纯函数：不修改入参集合。
///
/// 示例：`matchSumValue('358', {16}) == true`、`matchSumValue('359', {16}) == false`、
/// `matchSumValue('5', {16}) == true`（非三码豁免）、`matchSumValue('358', {}) == true`。
bool matchSumValue(String number, Set<int> selectedSumValues) {
  if (selectedSumValues.isEmpty) return true;
  if (number.length != 3) return true;
  final sum = sumOfDigits(number);
  if (sum < 0) return true;
  return selectedSumValues.contains(sum);
}