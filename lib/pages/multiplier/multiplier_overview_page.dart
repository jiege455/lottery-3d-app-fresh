import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/play_types.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/condition_filter_store.dart';
import '../../core/utils/sum_value_filter.dart';
import '../../models/bet_record.dart';
import '../../providers/bet_provider.dart';
import '../../widgets/toast.dart';
import '../../models/export_history.dart';
import '../../services/db_service.dart';
import 'export_history_page.dart';

/// 倍数总览页面：跨批次显示所有号码的倍数状态，支持筛选、排序、批量勾选和提取
/// 核心逻辑：用户设置"留下多少倍"，系统自动计算每条记录要提取多少倍 = 剩余 - 留下
class MultiplierOverviewPage extends StatefulWidget {
  const MultiplierOverviewPage({super.key});

  @override
  State<MultiplierOverviewPage> createState() => _MultiplierOverviewPageState();
}

class _MultiplierOverviewPageState extends State<MultiplierOverviewPage> {
  // 所有号码记录列表（从Provider获取）
  List<BetRecord> _allBets = [];
  // 筛选后的记录列表
  List<BetRecord> _filteredBets = [];
  // 用户勾选的记录ID集合
  final Set<int> _selectedIds = {};
  // 最小剩余倍数筛选值输入控制器
  final _minCtrl = TextEditingController();
  // 最大剩余倍数筛选值输入控制器
  final _maxCtrl = TextEditingController();
  // 统一设置留下倍数的输入控制器
  final _batchKeepCtrl = TextEditingController();
  // 号码搜索输入控制器
  final _searchCtrl = TextEditingController();
  // 当前排序方式：true=从高到低，false=从低到高
  bool _sortDesc = true;
  // 导出操作是否正在进行中
  bool _isExporting = false;
  // 合并映射：merged记录ID → 原始记录ID列表（同号码+同玩法合并）
  final Map<int, List<int>> _mergedIdMap = {};
  // 用户统一设置的留下倍数（默认0=全部提取）
  double _batchKeepMultiplier = 0;
  // 当前彩种筛选：0=全部, 1=福彩3D, 2=排列三
  int _lotteryTypeFilter = 0;
  // 已选胆码集合（0-9，最多3个），OR关系过滤
  final Set<int> _selectedDanCodes = {};
  // 形态筛选：'all'=不限, 'group3'=组三, 'group6'=组六
  String _formFilter = 'all';
  // 已选和值集合（0-27，无上限，OR关系过滤），内存态非持久化
  final Set<int> _selectedSumValues = {};
  // 条件框开关：开启时导出直选记录由条件框名单筛选（替代勾选）
  bool _condFilterEnabled = false;
  // 条件框福彩名单（3位号码字符串）
  final Set<String> _condFuNumbers = {};
  // 条件框体彩名单（3位号码字符串）
  final Set<String> _condTiNumbers = {};
  // 筛选区折叠状态（折叠时筛选条件照常生效，仅收起UI；持久化）
  bool _filterCollapsed = false;
  static const String _keyFilterCollapsed = 'multiplier_filter_collapsed';

  /// 折叠/展开切换（持久化；折叠时筛选条件照常生效）
  void _toggleFilterCollapsed() {
    setState(() => _filterCollapsed = !_filterCollapsed);
    SharedPreferences.getInstance()
        .then((p) => p.setBool(_keyFilterCollapsed, _filterCollapsed))
        .catchError((_) => false);
  }

  /// 筛选卡标题栏：点击整行折叠/展开；折叠时显示生效筛选摘要
  Widget _buildFilterHeader() {
    final active = _activeFilterSummary();
    final summary = active.isEmpty ? '未设置' : active.join(' · ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleFilterCollapsed,
      child: Row(
        children: [
          const Text('筛选', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(width: 6),
          if (active.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.primary.withAlpha(26),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('${active.length}',
                  style: const TextStyle(fontSize: 10, color: AppColors.primary, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '· $summary',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ),
          Icon(_filterCollapsed ? Icons.expand_more : Icons.expand_less,
              size: 20, color: AppColors.textSecondary),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    // 延迟到下一帧从Provider加载数据，确保context可用
    // 强制加载所有彩种数据，避免其他页面按彩种过滤后导致数据不完整
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = Provider.of<BetProvider>(context, listen: false);
      await provider.loadBets(); // 强制加载所有彩种
      if (mounted) _loadData();
      final condState = await CondFilterStore.load();
      bool? collapsed;
      try {
        final prefs = await SharedPreferences.getInstance();
        collapsed = prefs.getBool(_keyFilterCollapsed);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _condFilterEnabled = condState.enabled;
        if (collapsed != null) _filterCollapsed = collapsed;
        _condFuNumbers
          ..clear()
          ..addAll(condState.fuNumbers);
        _condTiNumbers
          ..clear()
          ..addAll(condState.tiNumbers);
      });
    });
  }

  @override
  void dispose() {
    // 释放所有TextEditingController，防止内存泄漏
    _minCtrl.dispose();
    _maxCtrl.dispose();
    _batchKeepCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 判断号码是否为3位纯数字（如"024"、"246"）
  /// 非三码号码（如独胆"5"、定位"百位,5"、"1:234"）返回false
  bool _isThreeDigitNumber(String number) {
    if (number.length != 3) return false;
    return number.codeUnits.every((c) => c >= 48 && c <= 57); // '0'-'9'
  }

  /// 胆码过滤（OR关系）：号码含任一已选胆码即通过
  /// - 胆码为空 → 不过滤（返回true）
  /// - 非三码号码 → 不参与过滤（返回true，原样保留）
  bool _matchDanCodes(String number) {
    if (_selectedDanCodes.isEmpty) return true;
    if (!_isThreeDigitNumber(number)) return true;
    // 号码任一字符 ∈ 已选胆码 → 通过
    for (final ch in number.codeUnits) {
      final digit = ch - 48; // '0'→0, '9'→9
      if (_selectedDanCodes.contains(digit)) return true;
    }
    return false;
  }

  /// 形态过滤：组三/组六
  /// - 'all' → 不过滤（返回true）
  /// - 非三码号码 → 不参与过滤（返回true，原样保留）
  /// - 豹子（三同号）→ 排除（返回false）
  /// - group3：恰好两位相同
  /// - group6：三位互不相同
  bool _matchForm(String number) {
    if (_formFilter == 'all') return true;
    if (!_isThreeDigitNumber(number)) return true;
    final d0 = number.codeUnitAt(0) - 48;
    final d1 = number.codeUnitAt(1) - 48;
    final d2 = number.codeUnitAt(2) - 48;
    // 豹子（三同号）排除
    if (d0 == d1 && d1 == d2) return false;
    if (_formFilter == 'group6') {
      // 组六：三位互不相同
      return d0 != d1 && d1 != d2 && d0 != d2;
    }
    // group3：恰好两位相同（已排除豹子，故两位相同即组三）
    return d0 == d1 || d1 == d2 || d0 == d2;
  }

  /// 和值过滤（OR关系）：号码各位数字之和 ∈ 已选和值集合即通过
  /// - 和值集合为空 → 不过滤（返回true）
  /// - 非三码号码 → 不参与过滤（返回true，原样保留）
  /// 豹子号正常参与（000→0），无选中上限
  bool _matchSumValue(String number) => matchSumValue(number, _selectedSumValues);

  /// 从Provider加载所有投注记录，并应用默认筛选和排序
  void _loadData() {
    final provider = Provider.of<BetProvider>(context, listen: false);
    setState(() {
      _allBets = List<BetRecord>.from(provider.bets);
    });
    // 在setState外部调用_applyFilterAndSort，避免setState嵌套
    _applyFilterAndSort();
  }

  /// 应用筛选条件和排序规则到_allBets，生成_filteredBets
  void _applyFilterAndSort() {
    var list = List<BetRecord>.from(_allBets);

    // 应用彩种筛选
    if (_lotteryTypeFilter > 0) {
      list = list.where((b) => b.lotteryType == _lotteryTypeFilter).toList();
    }

    // 应用和值过滤（OR关系，仅作用于3位纯数字号码，豹子正常参与）
    if (_selectedSumValues.isNotEmpty) {
      list = list.where((b) => _matchSumValue(b.number)).toList();
    }

    // 应用胆码过滤（OR关系，仅作用于3位纯数字号码）
    if (_selectedDanCodes.isNotEmpty) {
      list = list.where((b) => _matchDanCodes(b.number)).toList();
    }

    // 应用形态过滤（组三/组六，仅作用于3位纯数字号码，排除豹子）
    if (_formFilter != 'all') {
      list = list.where((b) => _matchForm(b.number)).toList();
    }

    // 应用号码搜索筛选
    final searchText = _searchCtrl.text.trim();
    if (searchText.isNotEmpty) {
      list = list.where((b) => b.number.contains(searchText)).toList();
    }

    // 应用最小剩余倍数筛选
    final minText = _minCtrl.text.trim();
    if (minText.isNotEmpty) {
      final minVal = double.tryParse(minText);
      if (minVal != null) {
        list = list.where((b) => b.remainingMultiplier >= minVal).toList();
      }
    }

    // 应用最大剩余倍数筛选
    final maxText = _maxCtrl.text.trim();
    if (maxText.isNotEmpty) {
      final maxVal = double.tryParse(maxText);
      if (maxVal != null) {
        list = list.where((b) => b.remainingMultiplier <= maxVal).toList();
      }
    }

    // 按剩余倍数排序
    list.sort((a, b) {
      final cmp = a.remainingMultiplier.compareTo(b.remainingMultiplier);
      return _sortDesc ? -cmp : cmp;
    });

    // 合并同号码+同玩法+同彩种的记录
    _mergedIdMap.clear();
    final mergedList = <BetRecord>[];
    final seen = <String, int>{}; // key → mergedList index
    for (final bet in list) {
      if (bet.id == null) {
        mergedList.add(bet);
        continue;
      }
      final key = '${bet.number}_${bet.playType}_${bet.lotteryType}';
      if (seen.containsKey(key)) {
        final idx = seen[key]!;
        final existing = mergedList[idx];
        mergedList[idx] = existing.copyWith(
          multiplier: existing.multiplier + bet.multiplier,
          exportedMultiplier: existing.exportedMultiplier + bet.exportedMultiplier,
        );
        _mergedIdMap[existing.id!]!.add(bet.id!);
      } else {
        seen[key] = mergedList.length;
        mergedList.add(bet);
        _mergedIdMap[bet.id!] = [bet.id!];
      }
    }
    list = mergedList;

    setState(() {
      _filteredBets = list;
      // 清除已被筛选掉的记录的勾选状态
      _selectedIds.removeWhere((id) => !_filteredBets.any((b) => b.id == id));
    });
  }

  /// 快捷筛选按钮：高倍数（剩余>10）
  void _filterHigh() {
    _minCtrl.text = '10';
    _maxCtrl.clear();
    _applyFilterAndSort();
  }

  /// 快捷筛选按钮：低倍数（剩余≤5）
  void _filterLow() {
    _minCtrl.clear();
    _maxCtrl.text = '5';
    _applyFilterAndSort();
  }

  /// 快捷筛选按钮：清除所有筛选条件
  void _clearFilter() {
    _minCtrl.clear();
    _maxCtrl.clear();
    _searchCtrl.clear();
    _selectedDanCodes.clear();
    _selectedSumValues.clear();
    setState(() {
      _lotteryTypeFilter = 0;
      _formFilter = 'all';
    });
    _applyFilterAndSort();
  }

  /// 收集当前生效的筛选维度摘要（空态提示用；排序不算筛选）
  List<String> _activeFilterSummary() {
    final items = <String>[];
    if (_lotteryTypeFilter == 1) items.add('彩种:福彩3D');
    if (_lotteryTypeFilter == 2) items.add('彩种:排列三');
    if (_selectedSumValues.isNotEmpty) {
      final sums = _selectedSumValues.toList()..sort();
      items.add('和值已选${_selectedSumValues.length}个($sums)');
    }
    if (_selectedDanCodes.isNotEmpty) {
      final dans = _selectedDanCodes.toList()..sort();
      items.add('胆码已选${_selectedDanCodes.length}个($dans)');
    }
    if (_formFilter != 'all') {
      items.add('形态:${_formFilter == 'group3' ? '组三' : '组六'}');
    }
    final search = _searchCtrl.text.trim();
    if (search.isNotEmpty) items.add('搜索「$search」');
    final minT = _minCtrl.text.trim();
    final maxT = _maxCtrl.text.trim();
    if (minT.isNotEmpty || maxT.isNotEmpty) items.add('剩余范围:$minT~$maxT');
    return items;
  }

  /// 空态：显示生效筛选摘要与一键清除（筛选残留可感知可恢复；
  /// 极端字体/窄列表区下内容超限时内部滚动而非溢出）
  Widget _buildEmptyState() {
    final active = _activeFilterSummary();
    final hasData = _allBets.isNotEmpty;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('没有符合条件的记录',
                style: TextStyle(color: AppColors.textSecondary)),
            if (active.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '当前生效筛选：${active.join(' · ')}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: AppColors.warning),
              ),
              if (hasData) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _clearFilter,
                  icon: const Icon(Icons.filter_alt_off, size: 16),
                  label: const Text('一键清除筛选', style: TextStyle(fontSize: 13)),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// 判断某条记录是否已完全导出（剩余倍数接近0）
  bool _isFullyExported(BetRecord bet) => bet.remainingMultiplier <= 0.001;

  /// 计算本次提取倍数 = (剩余 - 设置留下) floor 到 0.5 档（最小为0）
  double _calcExportMultiplier(BetRecord bet) {
  final raw = (bet.remainingMultiplier - _batchKeepMultiplier).clamp(0.0, bet.remainingMultiplier);
  return (raw * 2.0).floorToDouble() / 2.0;
  }

  /// 格式化倍数显示：整数显示整数，1位小数显示1位，2位小数显示2位
  String _fmtMult(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    final s1 = value.toStringAsFixed(1);
    if (double.parse(s1) == value) return s1;
    return value.toStringAsFixed(2);
  }

  /// 玩法名称转简称
  String _playTypeAbbr(String playTypeName) {
    if (playTypeName.startsWith('直选')) return '直';
    if (playTypeName.startsWith('组三') || playTypeName.startsWith('组六')) return '组';
    if (playTypeName.startsWith('独胆')) return '独';
    if (playTypeName.contains('定位')) return '定';
    if (playTypeName.startsWith('双飞')) return '飞';
    if (playTypeName.startsWith('跨度')) return '跨';
    if (playTypeName.startsWith('和数')) return '和';
    if (playTypeName.startsWith('大小')) return '大';
    if (playTypeName.startsWith('复式')) return '复';
    if (playTypeName.startsWith('转圈')) return '转';
    if (playTypeName.startsWith('沾边')) return '沾';
    if (playTypeName.startsWith('胆拖')) return '胆';
    return playTypeName.isNotEmpty ? playTypeName[0] : '?';
  }

  /// 按号码+玩法+彩种合并相同条目，倍数累加
  List<Map<String, dynamic>> _mergeByNumberKey(
      List<BetRecord> exportBets, Map<int, double> exportMultipliers) {
    final mergeMap = <String, Map<String, dynamic>>{};
    for (final bet in exportBets) {
      final mult = exportMultipliers[bet.id] ?? 0;
      if (mult <= 0.001) continue;
      final key = '${bet.number}_${bet.playType}_${bet.lotteryType}';
      final existing = mergeMap[key];
      if (existing != null) {
        existing['mergedMult'] = (existing['mergedMult'] as double) + mult;
      } else {
        mergeMap[key] = {
          'number': bet.number,
          'playTypeName': bet.playTypeName,
          'lotteryType': bet.lotteryType,
          'baseAmount': bet.baseAmount,
          'mergedMult': mult,
        };
      }
    }
    return mergeMap.values.toList();
  }

  /// 构建导出文本内容（按彩种+倍数分组，号码行加福/体前缀）
  /// 末尾自动追加总合计行
  String _buildExportText(List<BetRecord> exportBets, Map<int, double> exportMultipliers) {
    // 合并相同号码的倍数（同彩种+同玩法+同号码）
    final mergedEntries = _mergeByNumberKey(exportBets, exportMultipliers);

    // 按 (lotteryType, multValue) 分组
    final groups = <String, List<String>>{};
    final groupAmounts = <String, double>{};
    final groupPlayAbbrs = <String, Set<String>>{};
    double totalAmount = 0;
    for (final entry in mergedEntries) {
      final mult = entry['mergedMult'] as double;
      final lotteryType = entry['lotteryType'] as int;
      final number = entry['number'] as String;
      final baseAmount = entry['baseAmount'] as double;
      final playTypeName = entry['playTypeName'] as String;
      final key = '${lotteryType}_$mult';
      groups.putIfAbsent(key, () => []).add(number);
      groupAmounts[key] = (groupAmounts[key] ?? 0) + mult * baseAmount;
      groupPlayAbbrs.putIfAbsent(key, () => <String>{}).add(_playTypeAbbr(playTypeName));
      totalAmount += mult * baseAmount;
    }

    // 排序：福彩优先，倍数从高到低
    final sortedKeys = groups.keys.toList()
      ..sort((a, b) {
        final typeA = int.parse(a.split('_')[0]);
        final typeB = int.parse(b.split('_')[0]);
        if (typeA != typeB) return typeA.compareTo(typeB);
        final multA = double.parse(a.split('_')[1]);
        final multB = double.parse(b.split('_')[1]);
        return multB.compareTo(multA);
      });

    final lines = <String>[];
    for (final key in sortedKeys) {
      final parts = key.split('_');
      final lotteryType = int.parse(parts[0]);
      final mult = double.parse(parts[1]);
      final numbers = groups[key]!;
      final multStr = _fmtMult(mult);
      final prefix = lotteryType == 1 ? '福' : '体';
      final playAbbrs = groupPlayAbbrs[key]!.join();

      for (var i = 0; i < numbers.length; i += 5) {
        final end = (i + 5).clamp(0, numbers.length);
        lines.add(numbers.sublist(i, end).join(' '));
      }
      lines.add('$prefix$multStr倍$playAbbrs  共 ${groupAmounts[key]!.toStringAsFixed(0)}米');
      lines.add('');
    }

    lines.add('总合计： ${totalAmount.toStringAsFixed(0)} 米');

    return lines.join('\n');
  }

  /// 构建CSV格式导出内容
  /// 末尾自动追加合计行
  String _buildExportCsv(List<BetRecord> exportBets, Map<int, double> exportMultipliers) {
    // 合并相同号码的倍数（同彩种+同玩法+同号码）
    final mergedEntries = _mergeByNumberKey(exportBets, exportMultipliers);

    // 表头4列：号码、玩法、提取倍数、金额
    final lines = <String>['号码,玩法,提取倍数,金额'];
    double totalMult = 0;
    double totalAmount = 0;
    for (final entry in mergedEntries) {
      final mult = entry['mergedMult'] as double;
      if (mult > 0.001) {
        final baseAmount = entry['baseAmount'] as double;
        final amount = mult * baseAmount;
        lines.add('${entry['number']},${entry['playTypeName']},${_fmtMult(mult)},${amount.toStringAsFixed(2)}');
        totalMult += mult;
        totalAmount += amount;
      }
    }
    lines.add('合计,,${_fmtMult(totalMult)},${totalAmount.toStringAsFixed(2)}');
    return lines.join('\n');
  }

  /// 条件框名单管理弹窗（D4-A底部弹窗）：福/体Chip切换 + 名单展示 + 批量录入 + 一键清空
  void _showCondFilterDialog() {
    int currentSide = 1;
    final inputCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final numbers = currentSide == 1 ? _condFuNumbers : _condTiNumbers;
            final sideName = currentSide == 1 ? '福彩3D' : '排列三';
            final inputText = inputCtrl.text;
            final preview = inputText.trim().isEmpty
                ? null
                : buildNumberPreview(rawText: inputText, existingNumbers: numbers);
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('条件框名单（$sideName · ${numbers.length}个）',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          ActionChip(
                            label: Text('福彩3D',
                                style: TextStyle(fontSize: 12, color: currentSide == 1 ? Colors.white : AppColors.textPrimary)),
                            onPressed: () => setDialogState(() => currentSide = 1),
                            backgroundColor: currentSide == 1 ? AppColors.primary : AppColors.primary.withAlpha(20),
                            side: BorderSide.none,
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            label: Text('排列三',
                                style: TextStyle(fontSize: 12, color: currentSide == 2 ? Colors.white : AppColors.textPrimary)),
                            onPressed: () => setDialogState(() => currentSide = 2),
                            backgroundColor: currentSide == 2 ? AppColors.primary : AppColors.primary.withAlpha(20),
                            side: BorderSide.none,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text('开关开启时导出：名单内直选自动参与（按留下倍数），名单外直选完全不动',
                          style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                      const SizedBox(height: 8),
                      if (numbers.isEmpty)
                        const Text('（名单为空）', style: TextStyle(fontSize: 11, color: AppColors.textSecondary))
                      else
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final n in numbers)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withAlpha(20),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(n, style: const TextStyle(fontSize: 11, color: AppColors.primary)),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: inputCtrl,
                        minLines: 3,
                        maxLines: 8,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          hintText: '123 456,789 支持空格/逗号/换行',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (preview != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 200),
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (preview.netNewNumbers.isEmpty &&
                                    preview.invalidItems.isEmpty &&
                                    preview.existingDuplicates.isEmpty &&
                                    preview.inInputDuplicates.isEmpty)
                                  const Text('未识别到有效号码',
                                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary))
                                else ...[
                                  Text(
                                      preview.netNewNumbers.isEmpty
                                          ? '无新增号码'
                                          : '净新增 ${preview.netNewNumbers.length} 个',
                                      style: const TextStyle(
                                          fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600)),
                                  if (preview.netNewNumbers.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        for (final n in preview.netNewNumbers)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary.withAlpha(20),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(n,
                                                style: const TextStyle(
                                                    fontSize: 11, color: AppColors.primary)),
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (preview.invalidItems.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text('无效 ${preview.invalidItems.length} 项',
                                        style: const TextStyle(
                                            fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        for (final item in preview.invalidItems)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.danger.withAlpha(20),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text('${item.token} · ${invalidReasonLabel(item.reason)}',
                                                style: const TextStyle(
                                                    fontSize: 11, color: AppColors.danger)),
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (preview.existingDuplicates.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text('已在名单中 ${preview.existingDuplicates.length} 个',
                                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        for (final n in preview.existingDuplicates)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.textSecondary.withAlpha(20),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(n,
                                                style: const TextStyle(
                                                    fontSize: 11, color: AppColors.textSecondary)),
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (preview.inInputDuplicates.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text('本次输入重复 ${preview.inInputDuplicates.length} 处',
                                        style: const TextStyle(
                                            fontSize: 11, color: AppColors.warning, fontWeight: FontWeight.w600)),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        for (final n in preview.inInputDuplicates)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppColors.warning.withAlpha(20),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(n,
                                                style: const TextStyle(
                                                    fontSize: 11, color: AppColors.warning)),
                                          ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Text(
                                      '保存后总数：${numbers.length} + ${preview.netNewNumbers.length} = ${preview.totalCountAfterSave} 个',
                                      style: const TextStyle(
                                          fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600)),
                                ],
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          TextButton(
                            onPressed: numbers.isEmpty
                                ? null
                                : () {
                                    showDialog(
                                      context: ctx,
                                      builder: (confirmCtx) => AlertDialog(
                                        title: const Text('清空名单'),
                                        content: Text('确定清空$sideName条件框名单（共${numbers.length}个号码）？'),
                                        actions: [
                                          TextButton(onPressed: () => Navigator.pop(confirmCtx), child: const Text('取消')),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
                                            onPressed: () async {
                                              Navigator.pop(confirmCtx);
                                              await _clearCondNumbers(currentSide);
                                              if (ctx.mounted) setDialogState(() {});
                                              if (mounted) ToastUtil.success(context, '已清空${currentSide == 1 ? '福彩' : '体彩'}名单');
                                            },
                                            child: const Text('确认清空', style: TextStyle(color: Colors.white)),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                            child: Text('一键清空',
                                style: TextStyle(fontSize: 12, color: numbers.isEmpty ? AppColors.textSecondary : AppColors.danger)),
                          ),
                          const Spacer(),
                          ElevatedButton(
                            onPressed: (preview != null && preview.netNewNumbers.isNotEmpty)
                                ? () async {
                                    final ok =
                                        await _saveCondNumbers(currentSide, preview.netNewNumbers);
                                    if (ctx.mounted) {
                                      setDialogState(() {
                                        if (ok) inputCtrl.clear();
                                      });
                                    }
                                  }
                                : null,
                            child: const Text('确认保存'),
                          ),
                          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() => inputCtrl.dispose());
  }


  /// 条件框开关切换：持久化 + 空名单提醒（E1）
  Future<void> _setCondFilterEnabled(bool value) async {
    setState(() => _condFilterEnabled = value);
    final ok = await CondFilterStore.saveEnabled(value);
    if (!mounted) return;
    if (!ok) {
      ToastUtil.warning(context, '开关状态保存失败');
      return;
    }
    if (value && _condFuNumbers.isEmpty && _condTiNumbers.isEmpty) {
      ToastUtil.warning(context, '条件框名单为空，导出时直选记录将不被筛选');
    }
  }

  /// 条件框确认保存：净新增列表并集落盘（Q4 全部保存必经预览；成功返回 true）
  Future<bool> _saveCondNumbers(int lotteryType, List<String> newNumbers) async {
    if (newNumbers.isEmpty) return false;
    final target = lotteryType == 1 ? _condFuNumbers : _condTiNumbers;
    setState(() {
      target.addAll(newNumbers);
    });
    final ok = await CondFilterStore.saveNumbers(
      lotteryType: lotteryType,
      numbers: target,
    );
    if (!mounted) return false;
    if (!ok) {
      ToastUtil.warning(context, '名单保存失败，请重试');
      return false;
    }
    ToastUtil.success(context, '已保存 ${newNumbers.length} 个号码');
    return true;
  }

  /// 清空条件框单侧名单（另一侧不动）
  Future<void> _clearCondNumbers(int lotteryType) async {
    final target = lotteryType == 1 ? _condFuNumbers : _condTiNumbers;
    setState(() {
      target.clear();
    });
    await CondFilterStore.saveNumbers(lotteryType: lotteryType, numbers: target);
  }

  /// 开关开启时的导出计数（Q4口径：筛中且有剩余的直选合并条数+勾选非直选合并条数）
  int _condExportCount() {
    if (!_condFilterEnabled) return _selectedIds.length;
    return buildExportCandidates(
      allBets: _allBets,
      filteredBets: _filteredBets,
      displayMergedIdMap: _mergedIdMap,
      selectedIds: _selectedIds,
      fuNumbers: _condFuNumbers,
      tiNumbers: _condTiNumbers,
      sortDesc: _sortDesc,
      lotteryTypeFilter: _lotteryTypeFilter,
    ).totalCount;
  }

  /// 开关开启时非直选条目是否已全选（全选按钮文案判定）
  bool _isCondAllSelected() {
    final selectable = _filteredBets
        .where((b) => !_isFullyExported(b) && b.id != null)
        .where((b) => !kDirectPlayCodes.contains(b.playType));
    if (selectable.isEmpty) return false;
    return selectable.every((b) => _selectedIds.contains(b.id));
  }

  /// 显示导出选项底部弹窗（复制、TXT、CSV）
  void _showExportOptions() {
    if (_condFilterEnabled) {
      if (_condExportCount() == 0) {
        ToastUtil.warning(context, '无可导出记录：条件框未筛中直选且未勾选其他玩法');
        return;
      }
    } else if (_selectedIds.isEmpty) {
      ToastUtil.warning(context, '请至少勾选一条记录');
      return;
    }

    // 收集勾选记录并计算每条的本提取倍数（基于"留下倍数"设置）
    // 合并记录：总提取 = 总剩余 - 留，按比例整数化分配给各原记录
    final List<BetRecord> candidateBets;
    final bool Function(BetRecord) isIncluded;
    final Map<int, List<int>> mergedIdLookup;
    if (_condFilterEnabled) {
      final built = buildExportCandidates(
        allBets: _allBets,
        filteredBets: _filteredBets,
        displayMergedIdMap: _mergedIdMap,
        selectedIds: _selectedIds,
        fuNumbers: _condFuNumbers,
        tiNumbers: _condTiNumbers,
        sortDesc: _sortDesc,
        lotteryTypeFilter: _lotteryTypeFilter,
      );
      candidateBets = built.candidates;
      isIncluded = (_) => true;
      mergedIdLookup = built.mergedIdMap;
    } else {
      candidateBets = _filteredBets;
      isIncluded = (b) => _selectedIds.contains(b.id);
      mergedIdLookup = _mergedIdMap;
    }
    final exportBets = <BetRecord>[];
    final exportMultipliers = <int, double>{};
    for (final bet in candidateBets) {
      if (bet.id == null) continue;
      if (!isIncluded(bet)) continue;

      final originalIds = mergedIdLookup[bet.id];
      if (originalIds == null || originalIds.length <= 1) {
        // 单个记录，直接使用
        exportBets.add(bet);
        final exportMult = _calcExportMultiplier(bet);
        exportMultipliers[bet.id!] = exportMult;
      } else {
        // 合并记录：总剩余 - 留 = 总提取，按 0.5 步长分配
        final totalRemaining = bet.remainingMultiplier;
        final totalExport = ((totalRemaining - _batchKeepMultiplier).clamp(0.0, totalRemaining) as double);
        if (totalExport <= 0.001) continue;

        final origBets = <BetRecord>[];
        var stepSum = 0.0;
        for (final origId in originalIds) {
          final origBet = _allBets.firstWhere((b) => b.id == origId, orElse: () => bet);
          final ideal = totalExport * origBet.remainingMultiplier / totalRemaining;
          // floor 到最近 0.5 档：0 / 0.5 / 1.0 / 1.5 ...
          final step = ((ideal * 2.0).floorToDouble() / 2.0).clamp(0.0, origBet.remainingMultiplier);
          exportMultipliers[origId] = step;
          origBets.add(origBet);
          stepSum += step;
        }

        // 余数按 0.5 档补到还有容量的记录（不亏不赚）
        var leftover = totalExport - stepSum;
        if (leftover >= 0.49) {
          // 有剩余容量的记录按剩余从大到小排
          origBets.sort((a, b) => (b.remainingMultiplier - (exportMultipliers[b.id] ?? 0))
              .compareTo(a.remainingMultiplier - (exportMultipliers[a.id] ?? 0)));
          for (final origBet in origBets) {
            if (leftover < 0.49) break;
            final current = exportMultipliers[origBet.id]!;
            if (current + 0.5 <= origBet.remainingMultiplier + 0.001) {
              exportMultipliers[origBet.id!] = current + 0.5;
              leftover -= 0.5;
            }
          }
        }

        for (final origBet in origBets) {
          exportBets.add(origBet);
        }
      }
    }

    // 检查是否有实际可提取的记录（提取倍数>0）
    final hasExportable = exportMultipliers.values.any((v) => v > 0.001);
    if (!hasExportable) {
      ToastUtil.warning(context, '勾选的记录剩余不足，无法提取（请调小留下倍数）');
      return;
    }

    // 弹出底部选项菜单
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('选择提取方式', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.content_copy, color: AppColors.primary),
                  title: const Text('复制到剪贴板'),
                  subtitle: const Text('合并相同倍数号码，直接复制粘贴'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _doExport(exportBets, exportMultipliers, ExportMode.copy);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.text_snippet, color: AppColors.primary),
                  title: const Text('导出 TXT 文件'),
                  subtitle: const Text('合并相同倍数号码'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _doExport(exportBets, exportMultipliers, ExportMode.txt);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.table_chart, color: AppColors.primary),
                  title: const Text('导出 CSV 文件'),
                  subtitle: const Text('逗号分隔，适合Excel'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _doExport(exportBets, exportMultipliers, ExportMode.csv);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 执行导出操作
  Future<void> _doExport(List<BetRecord> exportBets, Map<int, double> exportMultipliers, ExportMode mode) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      late final String content;
      late final String fileName;
      late final String mimeType;

      switch (mode) {
        case ExportMode.copy:
        case ExportMode.txt:
          content = _buildExportText(exportBets, exportMultipliers);
          fileName = '倍数提取_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.txt';
          mimeType = 'text/plain';
          break;
        case ExportMode.csv:
          content = _buildExportCsv(exportBets, exportMultipliers);
          fileName = '倍数提取_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv';
          mimeType = 'text/csv';
          break;
      }

      // 复制到剪贴板模式：直接复制文本，然后更新数据库
      if (mode == ExportMode.copy) {
        await Clipboard.setData(ClipboardData(text: content));
        // 更新数据库：每条记录的已导出倍数累加本次提取值
        await _updateExportedMultipliers(exportBets, exportMultipliers);
        await _saveExportHistory(exportBets, exportMultipliers, 'copy');
        if (mounted) {
          ToastUtil.success(context, '已复制到剪贴板');
          _clearExportState();
        }
        setState(() => _isExporting = false);
        return;
      }

      // 文件导出模式：保存到本地文档目录
      final dir = await getApplicationDocumentsDirectory();
      final exportDir = Directory('${dir.path}/exports');
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }
      final file = File('${exportDir.path}/$fileName');
      await file.writeAsString(content);

      // 提供系统分享选项
      await Share.shareXFiles([XFile(file.path, mimeType: mimeType)], text: '倍数提取');

      // 分享完成后更新数据库已导出倍数
      await _updateExportedMultipliers(exportBets, exportMultipliers);
      await _saveExportHistory(exportBets, exportMultipliers, mode.name);
      if (mounted) {
        ToastUtil.success(context, '已保存至 exports/$fileName');
        _clearExportState();
      }
    } catch (e) {
      if (mounted) ToastUtil.error(context, '导出失败: $e');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  /// 显示统一设置留下倍数的底部弹窗
  void _showBatchKeepDialog() {
    _batchKeepCtrl.text = _batchKeepMultiplier > 0 ? _fmtMult(_batchKeepMultiplier) : '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SafeArea(
            child: Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('统一设置留下倍数', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('设置后，所有记录统一留下指定倍数，其余全部提取', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _batchKeepCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      hintText: '输入要留下的倍数（0=全部提取）',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _applyBatchKeep();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('应用'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 应用统一留下倍数设置
  void _applyBatchKeep() {
    final valueText = _batchKeepCtrl.text.trim();
    if (valueText.isEmpty) {
      _batchKeepMultiplier = 0;
      setState(() {});
      ToastUtil.success(context, '已重置为全部提取');
      return;
    }
    final value = double.tryParse(valueText);
    if (value == null || value < 0) {
      ToastUtil.warning(context, '请输入有效的倍数（≥0）');
      return;
    }
    setState(() {
      _batchKeepMultiplier = value;
    });
    ToastUtil.success(context, '已设置统一留下 $valueText 倍');
  }

  /// 更新数据库中已导出倍数，并刷新页面数据
  /// 关键：从Provider获取最新状态，避免使用旧对象导致数据覆盖
  Future<void> _updateExportedMultipliers(List<BetRecord> exportBets, Map<int, double> exportMultipliers) async {
    final betProvider = Provider.of<BetProvider>(context, listen: false);
    for (final bet in exportBets) {
      if (bet.id == null) continue;
      final exportValue = exportMultipliers[bet.id] ?? 0;
      // 从Provider获取该记录的最新状态，确保累加基准是最新的
      final currentBet = betProvider.bets.firstWhere(
        (b) => b.id == bet.id,
        orElse: () => bet,
      );
      // 本次实际提取值不能超过当前剩余倍数
      final actualExport = (exportValue.clamp(0.0, currentBet.remainingMultiplier) as double);
      if (actualExport > 0.001) {
        final newExported = currentBet.exportedMultiplier + actualExport;
        await betProvider.updateBetExportedMultiplier(bet.id!, newExported);
      }
    }
    _loadData(); // 刷新页面数据以反映最新状态
  }

  /// 保存提取历史记录到数据库

  Future<void> _saveExportHistory(List<BetRecord> exportBets, Map<int, double> exportMultipliers, String mode) async {
    final records = <ExportHistory>[];
    for (final bet in exportBets) {
      if (bet.id == null) continue;
      final exportMult = exportMultipliers[bet.id] ?? 0;
      if (exportMult <= 0.001) continue;
      records.add(ExportHistory(
        number: bet.number,
        playType: bet.playType,
        playTypeName: bet.playTypeName,
        lotteryType: bet.lotteryType,
        exportMultiplier: exportMult,
        amount: exportMult * bet.baseAmount,
        baseAmount: bet.baseAmount,
        batchId: bet.batchId,
        exportMode: mode,
      ));
    }
    if (records.isNotEmpty) {
      await DatabaseHelper.instance.insertExportHistoryBatch(records);
    }
  }
  /// 清空导出相关状态（勾选、留下倍数设置重置为0）
  void _clearExportState() {
    setState(() {
      _selectedIds.clear();
      _batchKeepMultiplier = 0;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 检测Provider数据是否有变化，有变化则刷新页面
    // 通过比较记录总数和所有记录的已导出倍数之和来检测，确保任意记录变化都能被发现
    final provider = Provider.of<BetProvider>(context);
    if (_allBets.isEmpty || provider.bets.isEmpty) return;

    // 快速检测1：记录总数变化
    if (_allBets.length != provider.bets.length) {
      _loadData();
      return;
    }

    // 快速检测2：所有记录的已导出倍数之和是否变化
    final localTotal = _allBets.fold<double>(0, (sum, b) => sum + b.exportedMultiplier);
    final providerTotal = provider.bets.fold<double>(0, (sum, b) => sum + b.exportedMultiplier);
    if ((localTotal - providerTotal).abs() > 0.001) {
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('倍数总览'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        actions: [
          // 提取历史入口
          IconButton(
            icon: const Icon(Icons.history, size: 20),
            tooltip: '提取历史',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ExportHistoryPage()),
              );
            },
          ),
          // 顶部操作按钮：全选/取消全选
          TextButton(
            onPressed: () {
              setState(() {
                // 收集所有可选记录的原始ID（包括合并记录的底层ID）
                final allSelectableIds = <int>{};
                for (final b in _filteredBets) {
                  if (_isFullyExported(b) || b.id == null) continue;
                  if (_condFilterEnabled && kDirectPlayCodes.contains(b.playType)) continue;
                  final ids = _mergedIdMap[b.id!] ?? [b.id!];
                  if (ids != null) allSelectableIds.addAll(ids.toSet());
                }
                // 判断是否全选：通过比较代表性ID的选中数
                final selectedRepIds = _filteredBets
                    .where((b) => b.id != null && _selectedIds.contains(b.id))
                    .where((b) => !(_condFilterEnabled && kDirectPlayCodes.contains(b.playType)))
                    .length;
                final totalRepIds = _filteredBets
                    .where((b) => !_isFullyExported(b) && b.id != null)
                    .where((b) => !(_condFilterEnabled && kDirectPlayCodes.contains(b.playType)))
                    .length;
                if (selectedRepIds == totalRepIds) {
                  _selectedIds.clear();
                } else {
                  _selectedIds.addAll(allSelectableIds);
                }
              });
            },
            child: Text(
              _condFilterEnabled
                  ? (_isCondAllSelected() ? '取消全选' : '全选(非直选)')
                  : (_selectedIds.length == _filteredBets.where((b) => !_isFullyExported(b) && b.id != null).length ? '取消全选' : '全选'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // 筛选区+条件框可滚动容器：大字体/小屏设备上筛选区内部滚动，
          // 保证下方号码列表始终有可见可滑空间（正常字体下尺寸与原布局一致）
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.65,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 筛选区域卡片
                  Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppStyles.radiusSm),
              border: Border.all(color: AppColors.border.withAlpha(100)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 折叠标题栏（常显：点击折叠/展开；折叠时显示生效筛选摘要）
                _buildFilterHeader(),
                if (!_filterCollapsed) ...[
                  const SizedBox(height: 8),
                // 彩种筛选切换按钮（Wrap换行：大字体下不溢出裁剪）
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildLotteryChip('福彩3D', 1),
                    _buildLotteryChip('排列三', 2),
                    _buildLotteryChip('全部', 0),
                  ],
                ),
                // 胆码+形态筛选（仅在福彩3D或排列三分类下显示）
                if (_lotteryTypeFilter == 1 || _lotteryTypeFilter == 2) ...[
                  const SizedBox(height: 10),
                  // 和值筛选行（位于胆码行上方）
                  _buildSumValueRow(),
                  const SizedBox(height: 8),
                  // 胆码选择行
                  _buildDanCodeRow(),
                  const SizedBox(height: 8),
                  // 形态单选行
                  _buildFormFilterRow(),
                ],
                const SizedBox(height: 10),
                // 号码搜索框
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: '搜索号码',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  onChanged: (_) => _applyFilterAndSort(),
                ),
                const SizedBox(height: 10),
                // 快捷筛选按钮行 + 范围输入（Wrap换行：大字体下长文字Chip不溢出裁剪）
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _buildQuickChip('高倍数(>10)', _filterHigh),
                    _buildQuickChip('低倍数(≤5)', _filterLow),
                    _buildQuickChip('清除', _clearFilter),
                    // 排序切换按钮
                    IconButton(
                      onPressed: () {
                        setState(() => _sortDesc = !_sortDesc);
                        _applyFilterAndSort();
                      },
                      icon: Icon(_sortDesc ? Icons.arrow_downward : Icons.arrow_upward, size: 18),
                      tooltip: _sortDesc ? '从高到低' : '从低到高',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // 自定义范围输入行
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _minCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: '最小剩余',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        onChanged: (_) => _applyFilterAndSort(),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('~', style: TextStyle(fontSize: 16)),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _maxCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: '最大剩余',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        onChanged: (_) => _applyFilterAndSort(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('共 ${_filteredBets.length} 条', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
                ],
              ],
            ),
          ),
          // 条件框入口卡片：开关+福/体计数+管理入口（折叠时与筛选摘要行共两行，保持可操作）
          Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _condFilterEnabled ? AppColors.primary.withAlpha(10) : Colors.white,
              borderRadius: BorderRadius.circular(AppStyles.radiusSm),
              border: Border.all(
                color: _condFilterEnabled ? AppColors.primary : AppColors.border.withAlpha(100),
                width: _condFilterEnabled ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.filter_alt, size: 16, color: _condFilterEnabled ? AppColors.primary : AppColors.textSecondary),
                const SizedBox(width: 6),
                Text('条件框', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _condFilterEnabled ? AppColors.primary : AppColors.textPrimary)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '福 ${_condFuNumbers.length} / 体 ${_condTiNumbers.length}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                ),
                TextButton(
                  onPressed: _showCondFilterDialog,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('管理名单', style: TextStyle(fontSize: 12, color: AppColors.primary)),
                ),
                Switch(
                  value: _condFilterEnabled,
                  onChanged: _setCondFilterEnabled,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ],
            ),
          ),
                ],
              ),
            ),
          ),
          // 主网格列表（一行3列）
          Expanded(
            child: _filteredBets.isEmpty
                ? _buildEmptyState()
                : GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4, // 一行3列
                      childAspectRatio: 1.5, // 卡片更矮，一屏显示更多
                      crossAxisSpacing: 4,
                      mainAxisSpacing: 4,
                    ),
                    itemCount: _filteredBets.length,
                    itemBuilder: (context, index) {
                      final bet = _filteredBets[index];
                      final isDirect = kDirectPlayCodes.contains(bet.playType);
                      final condHit = _condFilterEnabled &&
                          isDirect &&
                          isConditionHit(
                            playType: bet.playType,
                            number: bet.number,
                            lotteryType: bet.lotteryType,
                            fuNumbers: _condFuNumbers,
                            tiNumbers: _condTiNumbers,
                          );
                      final isSelected = bet.id != null &&
                          _selectedIds.contains(bet.id) &&
                          !(_condFilterEnabled && isDirect);
                      final fullyExported = _isFullyExported(bet);
                      final exportMult = _condFilterEnabled && isDirect
                          ? (condHit ? _calcExportMultiplier(bet) : 0.0)
                          : (bet.id != null && _selectedIds.contains(bet.id) ? _calcExportMultiplier(bet) : 0.0);

                      // 根据玩法类型获取对应颜色
                      Color playColor = AppColors.primary;
                      final pt = PlayTypes.all.firstWhere((p) => p.code == bet.playType, orElse: () => PlayTypes.all.first);
                      final colorKey = PlayTypes.categoryColorKey[pt.category] ?? 'basic';
                      playColor = AppColors.playTypeColors[colorKey] ?? AppColors.primary;

                      return GestureDetector(
                        onTap: fullyExported || bet.id == null || (_condFilterEnabled && isDirect)
                            ? null // 已完全导出、ID为空、或条件框开启时直选卡片禁用勾选
                            : () {
                                setState(() {
                                  final mergedIds = _mergedIdMap[bet.id!] ?? [bet.id!];
                                  if (mergedIds == null || mergedIds.length <= 1) {
                                    if (isSelected) {
                                      _selectedIds.remove(bet.id);
                                    } else {
                                      _selectedIds.add(bet.id!);
                                    }
                                  } else {
                                    // 合并记录：同时切换所有底层ID
                                    if (isSelected) {
                                      _selectedIds.removeAll(mergedIds.toSet());
                                    } else {
                                      _selectedIds.addAll(mergedIds.toSet());
                                    }
                                  }
                                });
                              },
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: fullyExported
                                ? Colors.grey.withAlpha(20)
                                : (condHit
                                    ? AppColors.warning.withAlpha(26)
                                    : (isSelected ? AppColors.primary.withAlpha(20) : Colors.white)),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: condHit
                                  ? AppColors.warning
                                  : (isSelected ? AppColors.primary : AppColors.border.withAlpha(100)),
                              width: condHit ? 1.5 : (isSelected ? 2 : 1),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 顶部：勾选状态 + 号码 + 彩种标签
                              Row(
                                children: [
                                  Icon(
                                    condHit
                                        ? Icons.check_circle
                                        : (isSelected ? Icons.check_circle : Icons.radio_button_unchecked),
                                    size: 10,
                                    color: fullyExported
                                        ? Colors.grey
                                        : (condHit
                                            ? AppColors.warning
                                            : (isSelected ? AppColors.primary : Colors.grey)),
                                  ),
                                  const SizedBox(width: 2),
                                  Expanded(
                                    child: Text(
                                      bet.number,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: fullyExported ? AppColors.textSecondary : AppColors.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  // 彩种标签（右上角）
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: bet.lotteryType == 1 ? AppColors.danger : AppColors.primary,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text(
                                      bet.lotteryType == 1 ? '福' : '体',
                                      style: const TextStyle(fontSize: 7, color: Colors.white, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                              // 玩法标签
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                                decoration: BoxDecoration(
                                  color: playColor.withAlpha(26),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  bet.playTypeName,
                                  style: TextStyle(fontSize: 8, color: playColor, fontWeight: FontWeight.w500),
                                ),
                              ),
                              // 倍数信息紧凑排列
                              Text(
                                '总${_fmtMult(bet.multiplier)} 剩${_fmtMult(bet.remainingMultiplier)}',
                                style: TextStyle(fontSize: 9, color: AppColors.textSecondary, height: 1.0),
                              ),
                              // 本次提取（红色标注，计算值）
                              if (exportMult > 0.001)
                                Text(
                                  '提${_fmtMult(exportMult)}倍',
                                  style: const TextStyle(fontSize: 8, color: AppColors.danger, fontWeight: FontWeight.bold, height: 1.0),
                                )
                              else
                                const Text(
                                  '—',
                                  style: TextStyle(fontSize: 8, color: Colors.grey, height: 1.0),
                                ),
                              // 金额显示（提取倍数 × 每注金额）
                              if (exportMult > 0.001)
                                Text(
                                  '金${(exportMult * bet.baseAmount).toStringAsFixed(0)}元',
                                  style: const TextStyle(fontSize: 8, color: AppColors.success, fontWeight: FontWeight.w500, height: 1.0),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          // 底部操作栏
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 8, offset: const Offset(0, -2))],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  // 统一设置留下倍数按钮
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _showBatchKeepDialog,
                      icon: const Icon(Icons.edit, size: 18),
                      label: Text(_batchKeepMultiplier > 0 ? '留下${_fmtMult(_batchKeepMultiplier)}倍' : '设置留下倍数'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 提取按钮（原导出按钮）：开关开时R8放宽（零勾选+筛中直选可导出）+Q4计数
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isExporting || (_condFilterEnabled ? _condExportCount() == 0 : _selectedIds.isEmpty)
                          ? null
                          : _showExportOptions,
                      icon: _isExporting
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.upload_file, size: 18),
                      label: Text(_isExporting ? '提取中...' : '提取(${_condFilterEnabled ? _condExportCount() : _selectedIds.length})'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppColors.primary.withAlpha(150),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建彩种筛选Chip按钮
  Widget _buildLotteryChip(String label, int type) {
    final isSelected = _lotteryTypeFilter == type;
    return ActionChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : AppColors.textPrimary)),
      onPressed: () {
        setState(() {
          _lotteryTypeFilter = type;
          // 切换到"全部"(0)时自动重置胆码和形态
          if (type == 0) {
            _selectedDanCodes.clear();
            _formFilter = 'all';
            _selectedSumValues.clear();
          }
        });
        _applyFilterAndSort();
      },
      backgroundColor: isSelected ? AppColors.primary : AppColors.primary.withAlpha(20),
      side: BorderSide.none,
    );
  }

  /// 构建快捷筛选Chip按钮
  Widget _buildQuickChip(String label, VoidCallback onTap) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
      backgroundColor: AppColors.primary.withAlpha(20),
      side: BorderSide.none,
    );
  }

  /// 构建胆码选择行（0-9多选，最多3个，OR关系过滤）
  Widget _buildDanCodeRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('胆码:', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(width: 6),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (int i = 0; i <= 9; i++) ...[
                      _buildDanChip(i),
                      if (i < 9) const SizedBox(width: 4),
                    ],
                    const SizedBox(width: 8),
                    if (_selectedDanCodes.isNotEmpty)
                      ActionChip(
                        label: const Text('清除', style: TextStyle(fontSize: 11)),
                        onPressed: () {
                          setState(_selectedDanCodes.clear);
                          _applyFilterAndSort();
                        },
                        backgroundColor: Colors.grey.withAlpha(40),
                        side: BorderSide.none,
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_selectedDanCodes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '已选: ${_selectedDanCodes.toList()..sort()} (${_selectedDanCodes.length}/3，含任一即筛选)',
              style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }

  /// 构建单个胆码Chip
  Widget _buildDanChip(int digit) {
    final isSelected = _selectedDanCodes.contains(digit);
    return ActionChip(
      label: Text(
        '$digit',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isSelected ? Colors.white : AppColors.textPrimary,
        ),
      ),
      onPressed: () {
        if (isSelected) {
          // 取消选择
          setState(() => _selectedDanCodes.remove(digit));
          _applyFilterAndSort();
        } else {
          // 添加选择，最多3个
          if (_selectedDanCodes.length >= 3) {
            ToastUtil.warning(context, '最多选择3个胆码');
            return;
          }
          setState(() => _selectedDanCodes.add(digit));
          _applyFilterAndSort();
        }
      },
      backgroundColor: isSelected ? AppColors.primary : AppColors.primary.withAlpha(20),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 2),
    );
  }

  /// 构建形态单选行（不限/组三/组六，排除豹子）
  Widget _buildFormFilterRow() {
    return Row(
      children: [
        const Text('形态:', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(width: 6),
        _buildFormChip('不限', 'all'),
        const SizedBox(width: 6),
        _buildFormChip('组三', 'group3'),
        const SizedBox(width: 6),
        _buildFormChip('组六', 'group6'),
      ],
    );
  }

  /// 构建单个形态Chip
  Widget _buildFormChip(String label, String value) {
    final isSelected = _formFilter == value;
    return ActionChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: isSelected ? Colors.white : AppColors.textPrimary,
        ),
      ),
      onPressed: () {
        setState(() => _formFilter = value);
        _applyFilterAndSort();
      },
      backgroundColor: isSelected ? AppColors.primary : AppColors.primary.withAlpha(20),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }

  /// 构建和值筛选行：0-13 / 14-27 两排横向滚动 Chip（多选OR），尾部清除按钮
  Widget _buildSumValueRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('和值:', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(width: 6),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        for (int v = 0; v <= 13; v++) ...[
                          _buildSumChip(v),
                          if (v < 13) const SizedBox(width: 4),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (int v = 14; v <= 27; v++) ...[
                          _buildSumChip(v),
                          if (v < 27) const SizedBox(width: 4),
                        ],
                        if (_selectedSumValues.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          ActionChip(
                            label: const Text('清除', style: TextStyle(fontSize: 11)),
                            onPressed: () {
                              setState(_selectedSumValues.clear);
                              _applyFilterAndSort();
                            },
                            backgroundColor: Colors.grey.withAlpha(40),
                            side: BorderSide.none,
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_selectedSumValues.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '已选: ${_selectedSumValues.length}/28（任一命中即显示）',
              style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }

  /// 构建单个和值Chip（视觉规格对齐胆码Chip）
  Widget _buildSumChip(int value) {
    final isSelected = _selectedSumValues.contains(value);
    return ActionChip(
      label: Text(
        '$value',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isSelected ? Colors.white : AppColors.textPrimary,
        ),
      ),
      onPressed: () {
        setState(() {
          if (isSelected) {
            _selectedSumValues.remove(value);
          } else {
            _selectedSumValues.add(value);
          }
        });
        _applyFilterAndSort();
      },
      backgroundColor: isSelected ? AppColors.primary : AppColors.primary.withAlpha(20),
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 2),
    );
  }
}

/// 导出模式枚举：复制到剪贴板、TXT文件、CSV文件
enum ExportMode { copy, txt, csv }
