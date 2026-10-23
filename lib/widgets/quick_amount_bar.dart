import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// 首页「每注金额」快捷按钮条：折叠态只显示一行（前3个金额Chip+「更多」），
/// 点击展开显示全部金额Chip（尾部「收起」）。金额多时首页始终紧凑。
/// 默认折叠、不持久化（每次进页面重新折叠）；点选Chip回调[onSelected]。
class QuickAmountBar extends StatefulWidget {
  final List<String> amounts;
  final ValueChanged<String> onSelected;

  const QuickAmountBar({
    super.key,
    required this.amounts,
    required this.onSelected,
  });

  @override
  State<QuickAmountBar> createState() => _QuickAmountBarState();
}

class _QuickAmountBarState extends State<QuickAmountBar> {
  /// 折叠态可见的金额Chip数（其余收进「更多」）
  static const int _collapsedCount = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final amounts = widget.amounts;
    if (amounts.length <= _collapsedCount) {
      // 金额不超过一行容量：无需折叠，全部平铺
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final m in amounts) _buildAmountChip(m)],
      );
    }

    if (!_expanded) {
      final visible = amounts.take(_collapsedCount).toList();
      final hidden = amounts.length - _collapsedCount;
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final m in visible) _buildAmountChip(m),
          _buildToggleChip('更多$hidden', Icons.expand_more, () => setState(() => _expanded = true)),
        ],
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final m in amounts) _buildAmountChip(m),
        _buildToggleChip('收起', Icons.expand_less, () => setState(() => _expanded = false)),
      ],
    );
  }

  Widget _buildAmountChip(String m) {
    return ActionChip(
      label: Text('${m}元'),
      labelStyle: const TextStyle(fontSize: 12),
      onPressed: () => widget.onSelected(m),
    );
  }

  Widget _buildToggleChip(String label, IconData icon, VoidCallback onTap) {
    return ActionChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          Icon(icon, size: 14),
        ],
      ),
      onPressed: onTap,
      backgroundColor: AppColors.primary.withAlpha(20),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}