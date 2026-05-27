import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class NumberFilterPage extends StatefulWidget {
  const NumberFilterPage({super.key});

  @override
  State<NumberFilterPage> createState() => _NumberFilterPageState();
}

class _NumberFilterPageState extends State<NumberFilterPage> {
  final Set<String> _baiWei = {};
  final Set<String> _shiWei = {};
  final Set<String> _geWei = {};

  int? _minSum;
  int? _maxSum;
  int? _minSpan;
  int? _maxSpan;

  final Set<String> _formTypes = {};
  final Set<String> _killDigits = {};
  final Set<String> _danDigits = {};

  List<String> _results = [];
  bool _showResults = false;

  void _generateNumbers() {
    if (_minSum != null && _maxSum != null && _minSum! > _maxSum!) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('和值最小值不能大于最大值')),
      );
      return;
    }
    if (_minSpan != null && _maxSpan != null && _minSpan! > _maxSpan!) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('跨度最小值不能大于最大值')),
      );
      return;
    }

    final results = <String>[];

    for (var i = 0; i <= 999; i++) {
      final numStr = i.toString().padLeft(3, '0');
      final digits = numStr.split('');

      if (_baiWei.isNotEmpty && !_baiWei.contains(digits[0])) continue;
      if (_shiWei.isNotEmpty && !_shiWei.contains(digits[1])) continue;
      if (_geWei.isNotEmpty && !_geWei.contains(digits[2])) continue;

      final sum = digits.map((d) => int.parse(d)).reduce((a, b) => a + b);
      if (_minSum != null && sum < _minSum!) continue;
      if (_maxSum != null && sum > _maxSum!) continue;

      final sorted = digits.map((d) => int.parse(d)).toList()..sort();
      final span = sorted.last - sorted.first;
      if (_minSpan != null && span < _minSpan!) continue;
      if (_maxSpan != null && span > _maxSpan!) continue;

      final formType = _getFormType(numStr);
      if (_formTypes.isNotEmpty && !_formTypes.contains(formType)) continue;

      if (_killDigits.isNotEmpty) {
        bool killed = false;
        for (final d in digits) {
          if (_killDigits.contains(d)) {
            killed = true;
            break;
          }
        }
        if (killed) continue;
      }

      if (_danDigits.isNotEmpty) {
        bool hasDan = false;
        for (final d in digits) {
          if (_danDigits.contains(d)) {
            hasDan = true;
            break;
          }
        }
        if (!hasDan) continue;
      }

      results.add(numStr);
    }

    setState(() {
      _results = results;
      _showResults = true;
    });
  }

  String _getFormType(String numbers) {
    if (numbers.length != 3) return '';
    final a = numbers[0], b = numbers[1], c = numbers[2];
    if (a == b && b == c) return '豹子';
    if (a == b || b == c || a == c) return '组三';
    return '组六';
  }

  void _resetFilters() {
    setState(() {
      _baiWei.clear();
      _shiWei.clear();
      _geWei.clear();
      _minSum = null;
      _maxSum = null;
      _minSpan = null;
      _maxSpan = null;
      _formTypes.clear();
      _killDigits.clear();
      _danDigits.clear();
      _results.clear();
      _showResults = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('大底筛选'),
        actions: [
          TextButton.icon(
            onPressed: _resetFilters,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('重置', style: TextStyle(fontSize: 13)),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionTitle('位选筛选'),
                  _buildDigitSelector('百位', _baiWei),
                  const SizedBox(height: 12),
                  _buildDigitSelector('十位', _shiWei),
                  const SizedBox(height: 12),
                  _buildDigitSelector('个位', _geWei),
                  const SizedBox(height: 20),

                  _buildSectionTitle('和值范围'),
                  _buildRangeSelector(
                    min: 0, max: 27,
                    currentMin: _minSum, currentMax: _maxSum,
                    onMinChanged: (v) => setState(() => _minSum = v),
                    onMaxChanged: (v) => setState(() => _maxSum = v),
                  ),
                  const SizedBox(height: 20),

                  _buildSectionTitle('跨度范围'),
                  _buildRangeSelector(
                    min: 0, max: 9,
                    currentMin: _minSpan, currentMax: _maxSpan,
                    onMinChanged: (v) => setState(() => _minSpan = v),
                    onMaxChanged: (v) => setState(() => _maxSpan = v),
                  ),
                  const SizedBox(height: 20),

                  _buildSectionTitle('形态筛选'),
                  _buildFormTypeSelector(),
                  const SizedBox(height: 20),

                  _buildSectionTitle('杀码'),
                  _buildDigitGrid(_killDigits, AppColors.danger),
                  const SizedBox(height: 20),

                  _buildSectionTitle('胆码'),
                  _buildDigitGrid(_danDigits, AppColors.success),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
          if (_showResults)
            _buildResultsPanel()
          else
            _buildGenerateButton(),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
    );
  }

  Widget _buildDigitSelector(String label, Set<String> selected) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              TextButton(
                onPressed: () => setState(() {
                  if (selected.length == 10) {
                    selected.clear();
                  } else {
                    selected.addAll(['0','1','2','3','4','5','6','7','8','9']);
                  }
                }),
                child: Text(selected.length == 10 ? '全清' : '全选', style: const TextStyle(fontSize: 11)),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(40, 24)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(10, (i) {
              final digit = i.toString();
              final isSelected = selected.contains(digit);
              return GestureDetector(
                onTap: () => setState(() {
                  if (isSelected) {
                    selected.remove(digit);
                  } else {
                    selected.add(digit);
                  }
                }),
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
                  ),
                  child: Text(digit, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : AppColors.textPrimary)),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildRangeSelector({
    required int min,
    required int max,
    required int? currentMin,
    required int? currentMax,
    required Function(int?) onMinChanged,
    required Function(int?) onMaxChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Row(
        children: [
          Expanded(
            child: DropdownButton<int?>(
              isExpanded: true,
              value: currentMin,
              hint: const Text('最小值', style: TextStyle(fontSize: 13)),
              items: [
                const DropdownMenuItem(value: null, child: Text('不限', style: TextStyle(fontSize: 13))),
                ...List.generate(max - min + 1, (i) => min + i).map((v) => DropdownMenuItem(
                  value: v,
                  child: Text(v.toString(), style: const TextStyle(fontSize: 13)),
                )),
              ],
              onChanged: (v) => onMinChanged(v),
            ),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('~', style: TextStyle(fontSize: 16, color: AppColors.textSecondary))),
          Expanded(
            child: DropdownButton<int?>(
              isExpanded: true,
              value: currentMax,
              hint: const Text('最大值', style: TextStyle(fontSize: 13)),
              items: [
                const DropdownMenuItem(value: null, child: Text('不限', style: TextStyle(fontSize: 13))),
                ...List.generate(max - min + 1, (i) => min + i).map((v) => DropdownMenuItem(
                  value: v,
                  child: Text(v.toString(), style: const TextStyle(fontSize: 13)),
                )),
              ],
              onChanged: (v) => onMaxChanged(v),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormTypeSelector() {
    final formTypes = ['豹子', '组三', '组六'];
    final colors = [AppColors.danger, AppColors.warning, AppColors.success];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: List.generate(3, (i) {
          final isSelected = _formTypes.contains(formTypes[i]);
          return GestureDetector(
            onTap: () => setState(() {
              if (isSelected) {
                _formTypes.remove(formTypes[i]);
              } else {
                _formTypes.add(formTypes[i]);
              }
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? colors[i] : colors[i].withAlpha(20),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isSelected ? colors[i] : colors[i].withAlpha(77)),
              ),
              child: Text(formTypes[i], style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isSelected ? Colors.white : colors[i])),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildDigitGrid(Set<String> selected, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: List.generate(10, (i) {
          final digit = i.toString();
          final isSelected = selected.contains(digit);
          return GestureDetector(
            onTap: () => setState(() {
              if (isSelected) {
                selected.remove(digit);
              } else {
                selected.add(digit);
              }
            }),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? color : color.withAlpha(20),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isSelected ? color : color.withAlpha(77)),
              ),
              child: Text(digit, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : color)),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildGenerateButton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: ElevatedButton.icon(
          onPressed: _generateNumbers,
          icon: const Icon(Icons.filter_list, size: 18),
          label: const Text('开始筛选', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
          ),
        ),
      ),
    );
  }

  Widget _buildResultsPanel() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('筛选结果', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.primary.withAlpha(20), borderRadius: BorderRadius.circular(16)),
                  child: Text('共 ${_results.length} 注', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_results.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('没有符合条件的号码', style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
                ),
              )
            else
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _results.map((num) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withAlpha(20),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.primary.withAlpha(77)),
                      ),
                      child: Text(num, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.primary, fontFamily: 'monospace')),
                    )).toList(),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _showResults = false),
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('返回修改', style: TextStyle(fontSize: 13)),
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.textSecondary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _generateNumbers,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('重新筛选', style: TextStyle(fontSize: 13)),
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
