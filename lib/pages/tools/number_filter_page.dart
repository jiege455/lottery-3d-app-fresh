import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';

class NumberFilterPage extends StatefulWidget {
  const NumberFilterPage({super.key});

  @override
  State<NumberFilterPage> createState() => _NumberFilterPageState();
}

class _NumberFilterPageState extends State<NumberFilterPage> {
  // 大底号码池
  List<String> _numberPool = [];
  final TextEditingController _poolController = TextEditingController();

  // 过滤条件
  final Set<String> _baiWei = {};
  final Set<String> _shiWei = {};
  final Set<String> _geWei = {};
  bool _baiWeiExclude = false;
  bool _shiWeiExclude = false;
  bool _geWeiExclude = false;

  int? _minSum;
  int? _maxSum;
  int? _minSumTail;
  int? _maxSumTail;
  int? _minSpan;
  int? _maxSpan;

  final Set<String> _formTypes = {};
  final Set<String> _killDigits = {};
  final Set<String> _danDigits = {};

  // 012路
  final Set<String> _baiWei012 = {};
  final Set<String> _shiWei012 = {};
  final Set<String> _geWei012 = {};

  // 大小
  final Set<String> _baiWeiSize = {};
  final Set<String> _shiWeiSize = {};
  final Set<String> _geWeiSize = {};

  // 奇偶
  final Set<String> _baiWeiOddEven = {};
  final Set<String> _shiWeiOddEven = {};
  final Set<String> _geWeiOddEven = {};

  // 质合
  final Set<String> _baiWeiPrime = {};
  final Set<String> _shiWeiPrime = {};
  final Set<String> _geWeiPrime = {};

  // 结果
  List<String> _results = [];
  int _currentStep = 0;
  bool _showResults = false;

  final List<String> _steps = ['大底设置', '位选过滤', '和值跨度', '形态012路', '大小奇偶', '质合筛选', '结果'];

  @override
  void initState() {
    super.initState();
    _generateFullPool();
  }

  @override
  void dispose() {
    _poolController.dispose();
    super.dispose();
  }

  void _generateFullPool() {
    _numberPool = List.generate(1000, (i) => i.toString().padLeft(3, '0'));
  }

  void _parseCustomPool() {
    final text = _poolController.text.trim();
    if (text.isEmpty) {
      _generateFullPool();
      return;
    }

    final numbers = text.split(RegExp(r'[\s,，]+')).where((s) => s.isNotEmpty).toList();
    final validNumbers = <String>[];

    for (final num in numbers) {
      if (RegExp(r'^[0-9]{3}$').hasMatch(num)) {
        validNumbers.add(num);
      }
    }

    if (validNumbers.isEmpty) {
      _generateFullPool();
    } else {
      _numberPool = validNumbers;
    }
  }

  void _applyFilter() {
    _parseCustomPool();
    var results = List<String>.from(_numberPool);

    // 位选过滤
    if (_baiWei.isNotEmpty) {
      results = results.where((num) {
        final match = _baiWei.contains(num[0]);
        return _baiWeiExclude ? !match : match;
      }).toList();
    }
    if (_shiWei.isNotEmpty) {
      results = results.where((num) {
        final match = _shiWei.contains(num[1]);
        return _shiWeiExclude ? !match : match;
      }).toList();
    }
    if (_geWei.isNotEmpty) {
      results = results.where((num) {
        final match = _geWei.contains(num[2]);
        return _geWeiExclude ? !match : match;
      }).toList();
    }

    // 和值
    if (_minSum != null) {
      results = results.where((num) {
        final sum = num.split('').map((d) => int.parse(d)).reduce((a, b) => a + b);
        return sum >= _minSum!;
      }).toList();
    }
    if (_maxSum != null) {
      results = results.where((num) {
        final sum = num.split('').map((d) => int.parse(d)).reduce((a, b) => a + b);
        return sum <= _maxSum!;
      }).toList();
    }

    // 和尾
    if (_minSumTail != null) {
      results = results.where((num) {
        final sum = num.split('').map((d) => int.parse(d)).reduce((a, b) => a + b);
        return sum % 10 >= _minSumTail!;
      }).toList();
    }
    if (_maxSumTail != null) {
      results = results.where((num) {
        final sum = num.split('').map((d) => int.parse(d)).reduce((a, b) => a + b);
        return sum % 10 <= _maxSumTail!;
      }).toList();
    }

    // 跨度
    if (_minSpan != null) {
      results = results.where((num) {
        final digits = num.split('').map((d) => int.parse(d)).toList()..sort();
        return digits.last - digits.first >= _minSpan!;
      }).toList();
    }
    if (_maxSpan != null) {
      results = results.where((num) {
        final digits = num.split('').map((d) => int.parse(d)).toList()..sort();
        return digits.last - digits.first <= _maxSpan!;
      }).toList();
    }

    // 形态
    if (_formTypes.isNotEmpty) {
      results = results.where((num) => _formTypes.contains(_getFormType(num))).toList();
    }

    // 杀码
    if (_killDigits.isNotEmpty) {
      results = results.where((num) {
        for (final d in num.split('')) {
          if (_killDigits.contains(d)) return false;
        }
        return true;
      }).toList();
    }

    // 胆码
    if (_danDigits.isNotEmpty) {
      results = results.where((num) {
        for (final d in num.split('')) {
          if (_danDigits.contains(d)) return true;
        }
        return false;
      }).toList();
    }

    // 012路
    results = _filter012(results, _baiWei012, 0);
    results = _filter012(results, _shiWei012, 1);
    results = _filter012(results, _geWei012, 2);

    // 大小
    results = _filterSize(results, _baiWeiSize, 0);
    results = _filterSize(results, _shiWeiSize, 1);
    results = _filterSize(results, _geWeiSize, 2);

    // 奇偶
    results = _filterOddEven(results, _baiWeiOddEven, 0);
    results = _filterOddEven(results, _shiWeiOddEven, 1);
    results = _filterOddEven(results, _geWeiOddEven, 2);

    // 质合
    results = _filterPrime(results, _baiWeiPrime, 0);
    results = _filterPrime(results, _shiWeiPrime, 1);
    results = _filterPrime(results, _geWeiPrime, 2);

    setState(() {
      _results = results;
      _showResults = true;
    });
  }

  List<String> _filter012(List<String> numbers, Set<String> selected, int position) {
    if (selected.isEmpty) return numbers;
    return numbers.where((num) {
      final digit = int.parse(num[position]);
      final road = (digit % 3).toString();
      return selected.contains(road);
    }).toList();
  }

  List<String> _filterSize(List<String> numbers, Set<String> selected, int position) {
    if (selected.isEmpty) return numbers;
    return numbers.where((num) {
      final digit = int.parse(num[position]);
      final size = digit >= 5 ? '大' : '小';
      return selected.contains(size);
    }).toList();
  }

  List<String> _filterOddEven(List<String> numbers, Set<String> selected, int position) {
    if (selected.isEmpty) return numbers;
    return numbers.where((num) {
      final digit = int.parse(num[position]);
      final oddEven = digit % 2 == 0 ? '偶' : '奇';
      return selected.contains(oddEven);
    }).toList();
  }

  List<String> _filterPrime(List<String> numbers, Set<String> selected, int position) {
    if (selected.isEmpty) return numbers;
    final primes = {2, 3, 5, 7};
    return numbers.where((num) {
      final digit = int.parse(num[position]);
      final prime = primes.contains(digit) ? '质' : '合';
      return selected.contains(prime);
    }).toList();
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
      _baiWeiExclude = false;
      _shiWeiExclude = false;
      _geWeiExclude = false;
      _minSum = null;
      _maxSum = null;
      _minSumTail = null;
      _maxSumTail = null;
      _minSpan = null;
      _maxSpan = null;
      _formTypes.clear();
      _killDigits.clear();
      _danDigits.clear();
      _baiWei012.clear();
      _shiWei012.clear();
      _geWei012.clear();
      _baiWeiSize.clear();
      _shiWeiSize.clear();
      _geWeiSize.clear();
      _baiWeiOddEven.clear();
      _shiWeiOddEven.clear();
      _geWeiOddEven.clear();
      _baiWeiPrime.clear();
      _shiWeiPrime.clear();
      _geWeiPrime.clear();
      _results.clear();
      _showResults = false;
      _currentStep = 0;
      _poolController.clear();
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
          _buildStepIndicator(),
          Expanded(
            child: _showResults ? _buildResultsView() : _buildStepContent(),
          ),
          _buildBottomButtons(),
        ],
      ),
    );
  }

  Widget _buildStepIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(_steps.length, (index) {
            final isActive = index == _currentStep;
            final isCompleted = index < _currentStep;
            return GestureDetector(
              onTap: () {
                if (index <= _currentStep + 1) {
                  setState(() => _currentStep = index);
                }
              },
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isActive ? AppColors.primary : isCompleted ? AppColors.success.withAlpha(30) : AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isActive ? AppColors.primary : isCompleted ? AppColors.success : AppColors.border,
                  ),
                ),
                child: Text(
                  '${index + 1}. ${_steps[index]}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                    color: isActive ? Colors.white : isCompleted ? AppColors.success : AppColors.textSecondary,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildPoolStep();
      case 1:
        return _buildPositionFilterStep();
      case 2:
        return _buildSumSpanStep();
      case 3:
        return _buildForm012Step();
      case 4:
        return _buildSizeOddEvenStep();
      case 5:
        return _buildPrimeStep();
      default:
        return _buildPoolStep();
    }
  }

  Widget _buildPoolStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('大底设置'),
          Text('输入您的号码池（每行一个号码，或逗号分隔）', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          TextField(
            controller: _poolController,
            maxLines: 8,
            decoration: InputDecoration(
              hintText: '例如：\n001, 002, 003\n123, 456, 789',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
              filled: true,
              fillColor: AppColors.card,
            ),
            keyboardType: TextInputType.multiline,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    _generateFullPool();
                    setState(() {});
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已加载全部1000注号码')),
                    );
                  },
                  icon: const Icon(Icons.select_all, size: 16),
                  label: const Text('使用全部号码', style: TextStyle(fontSize: 13)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    _poolController.clear();
                    setState(() {});
                  },
                  icon: const Icon(Icons.clear, size: 16),
                  label: const Text('清空', style: TextStyle(fontSize: 13)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('当前号码池：${_poolController.text.isEmpty ? '全部1000注' : '自定义'}', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildPositionFilterStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('位选过滤'),
          Text('选择号码，开启反选则排除这些号码', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          _buildPositionSelector('百位', _baiWei, _baiWeiExclude, (v) => setState(() => _baiWeiExclude = v)),
          const SizedBox(height: 16),
          _buildPositionSelector('十位', _shiWei, _shiWeiExclude, (v) => setState(() => _shiWeiExclude = v)),
          const SizedBox(height: 16),
          _buildPositionSelector('个位', _geWei, _geWeiExclude, (v) => setState(() => _geWeiExclude = v)),
        ],
      ),
    );
  }

  Widget _buildPositionSelector(String label, Set<String> selected, bool exclude, Function(bool) onExcludeChanged) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Row(
                children: [
                  Text('反选', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  Switch(
                    value: exclude,
                    onChanged: onExcludeChanged,
                    activeColor: AppColors.danger,
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      if (selected.length == 10) {
                        selected.clear();
                      } else {
                        selected.addAll(['0','1','2','3','4','5','6','7','8','9']);
                      }
                    }),
                    child: Text(selected.length == 10 ? '全清' : '全选', style: const TextStyle(fontSize: 11)),
                  ),
                ],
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
                    color: isSelected ? (exclude ? AppColors.danger : AppColors.primary) : AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isSelected ? (exclude ? AppColors.danger : AppColors.primary) : AppColors.border),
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

  Widget _buildSumSpanStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('和值范围'),
          _buildRangeSelector(
            min: 0, max: 27,
            currentMin: _minSum, currentMax: _maxSum,
            onMinChanged: (v) => setState(() => _minSum = v),
            onMaxChanged: (v) => setState(() => _maxSum = v),
          ),
          const SizedBox(height: 20),
          _buildSectionTitle('和尾范围'),
          _buildRangeSelector(
            min: 0, max: 9,
            currentMin: _minSumTail, currentMax: _maxSumTail,
            onMinChanged: (v) => setState(() => _minSumTail = v),
            onMaxChanged: (v) => setState(() => _maxSumTail = v),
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
          _buildSectionTitle('杀码（排除包含这些数字的号码）'),
          _buildDigitGrid(_killDigits, AppColors.danger),
          const SizedBox(height: 20),
          _buildSectionTitle('胆码（必须包含至少一个）'),
          _buildDigitGrid(_danDigits, AppColors.success),
        ],
      ),
    );
  }

  Widget _buildForm012Step() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('形态筛选'),
          _buildFormTypeSelector(),
          const SizedBox(height: 20),
          _buildSectionTitle('012路（除3余数）'),
          Text('0路: 0369, 1路: 147, 2路: 258', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          _build012Selector('百位012路', _baiWei012),
          const SizedBox(height: 12),
          _build012Selector('十位012路', _shiWei012),
          const SizedBox(height: 12),
          _build012Selector('个位012路', _geWei012),
        ],
      ),
    );
  }

  Widget _build012Selector(String label, Set<String> selected) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ['0', '1', '2'].map((road) {
              final isSelected = selected.contains(road);
              return GestureDetector(
                onTap: () => setState(() {
                  if (isSelected) {
                    selected.remove(road);
                  } else {
                    selected.add(road);
                  }
                }),
                child: Container(
                  width: 50,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
                  ),
                  child: Text('$road路', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : AppColors.textPrimary)),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSizeOddEvenStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('大小（5-9大，0-4小）'),
          _buildBinarySelector('百位大小', _baiWeiSize, {'大': '大', '小': '小'}),
          const SizedBox(height: 12),
          _buildBinarySelector('十位大小', _shiWeiSize, {'大': '大', '小': '小'}),
          const SizedBox(height: 12),
          _buildBinarySelector('个位大小', _geWeiSize, {'大': '大', '小': '小'}),
          const SizedBox(height: 20),
          _buildSectionTitle('奇偶'),
          _buildBinarySelector('百位奇偶', _baiWeiOddEven, {'奇': '奇', '偶': '偶'}),
          const SizedBox(height: 12),
          _buildBinarySelector('十位奇偶', _shiWeiOddEven, {'奇': '奇', '偶': '偶'}),
          const SizedBox(height: 12),
          _buildBinarySelector('个位奇偶', _geWeiOddEven, {'奇': '奇', '偶': '偶'}),
        ],
      ),
    );
  }

  Widget _buildPrimeStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionTitle('质合（质数: 2357）'),
          _buildBinarySelector('百位质合', _baiWeiPrime, {'质': '质', '合': '合'}),
          const SizedBox(height: 12),
          _buildBinarySelector('十位质合', _shiWeiPrime, {'质': '质', '合': '合'}),
          const SizedBox(height: 12),
          _buildBinarySelector('个位质合', _geWeiPrime, {'质': '质', '合': '合'}),
        ],
      ),
    );
  }

  Widget _buildBinarySelector(String label, Set<String> selected, Map<String, String> options) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: options.entries.map((entry) {
              final isSelected = selected.contains(entry.key);
              return GestureDetector(
                onTap: () => setState(() {
                  if (isSelected) {
                    selected.remove(entry.key);
                  } else {
                    selected.add(entry.key);
                  }
                }),
                child: Container(
                  width: 50,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
                  ),
                  child: Text(entry.value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : AppColors.textPrimary)),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.primary.withAlpha(20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('筛选结果', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: AppColors.primary.withAlpha(20), borderRadius: BorderRadius.circular(16)),
                    child: Text('共 ${_results.length} 注', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _results.isEmpty ? null : () {
                      Clipboard.setData(ClipboardData(text: _results.join(' ')));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已复制 ${_results.length} 个号码'), duration: const Duration(seconds: 1)),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    tooltip: '复制全部号码',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _results.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.filter_alt_off, size: 48, color: AppColors.textLight),
                      const SizedBox(height: 12),
                      Text('没有符合条件的号码', style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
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
      ],
    );
  }

  Widget _buildBottomButtons() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Row(
          children: [
            if (_currentStep > 0)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _currentStep--),
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: const Text('上一步', style: TextStyle(fontSize: 13)),
                ),
              ),
            if (_currentStep > 0) const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (_currentStep < _steps.length - 2) {
                    setState(() => _currentStep++);
                  } else {
                    _applyFilter();
                  }
                },
                icon: Icon(_currentStep < _steps.length - 2 ? Icons.arrow_forward : Icons.filter_list, size: 16),
                label: Text(_currentStep < _steps.length - 2 ? '下一步' : '开始筛选', style: const TextStyle(fontSize: 13)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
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
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<int?>(
            value: currentMin,
            hint: const Text('最小值'),
            items: [null, ...List.generate(max + 1, (i) => i)].map((v) => DropdownMenuItem(
              value: v,
              child: Text(v?.toString() ?? '不限'),
            )).toList(),
            onChanged: (v) => onMinChanged(v),
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('~', style: TextStyle(fontSize: 16)),
        ),
        Expanded(
          child: DropdownButtonFormField<int?>(
            value: currentMax,
            hint: const Text('最大值'),
            items: [null, ...List.generate(max + 1, (i) => i)].map((v) => DropdownMenuItem(
              value: v,
              child: Text(v?.toString() ?? '不限'),
            )).toList(),
            onChanged: (v) => onMaxChanged(v),
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDigitGrid(Set<String> selected, Color activeColor) {
    return Wrap(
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
              color: isSelected ? activeColor : AppColors.primaryLight,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: isSelected ? activeColor : AppColors.border),
            ),
            child: Text(digit, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : AppColors.textPrimary)),
          ),
        );
      }),
    );
  }

  Widget _buildFormTypeSelector() {
    final types = {'豹子': '三个数字相同', '组三': '两个数字相同', '组六': '三个数字都不同'};
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: types.entries.map((entry) {
        final isSelected = _formTypes.contains(entry.key);
        return FilterChip(
          label: Text('${entry.key} (${entry.value})'),
          selected: isSelected,
          onSelected: (selected) => setState(() {
            if (selected) {
              _formTypes.add(entry.key);
            } else {
              _formTypes.remove(entry.key);
            }
          }),
          selectedColor: AppColors.primary.withAlpha(30),
          checkmarkColor: AppColors.primary,
        );
      }).toList(),
    );
  }
}