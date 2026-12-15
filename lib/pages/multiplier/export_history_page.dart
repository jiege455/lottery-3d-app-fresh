import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/export_history.dart';
import '../../providers/bet_provider.dart';
import '../../services/db_service.dart';
import '../../widgets/toast.dart';

class ExportHistoryPage extends StatefulWidget {
  const ExportHistoryPage({super.key});

  @override
  State<ExportHistoryPage> createState() => _ExportHistoryPageState();
}

class _ExportHistoryPageState extends State<ExportHistoryPage> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<ExportHistory> _records = [];
  bool _isLoading = true;
  int _lotteryTypeFilter = 0;
  DateTime? _startDate;
  DateTime? _endDate;
  static const int _maxLoadLimit = 10000; // 一次拉全量，保证号码搜索结果完整
  final TextEditingController _searchController = TextEditingController();
  String _searchKeyword = '';
  final Set<String> _expandedBatchKeys = {};

  /// 按号码关键词过滤后的记录（与彩种/日期筛选叠加生效）
  List<ExportHistory> get _filteredRecords {
    final kw = _searchKeyword.trim();
    if (kw.isEmpty) return _records;
    return _records.where((r) => r.number.contains(kw)).toList();
  }

  List<_BatchGroup> _groupedRecords(List<ExportHistory> records) {
    final groups = <String, _BatchGroup>{};
    for (final r in records) {
      // 新数据按批次 uid 分组（同一次提取共用）；旧数据没有 batch_uid，回退按秒分组
      final key = r.batchUid.isNotEmpty
          ? 'batch_${r.batchUid}'
          : 'legacy_${r.createTime.millisecondsSinceEpoch ~/ 1000}';
      groups.putIfAbsent(
        key,
        () => _BatchGroup(
          time: r.createTime,
          mode: r.exportMode,
          batchUid: r.batchUid,
          records: [],
        ),
      );
      groups[key]!.records.add(r);
    }
    final list = groups.values.toList();
    list.sort((a, b) => b.time.compareTo(a.time));
    return list;
  }

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    final records = await _db.getExportHistory(
      lotteryType: _lotteryTypeFilter > 0 ? _lotteryTypeFilter : null,
      startDate: _startDate,
      endDate: _endDate,
      limit: _maxLoadLimit,
    );
    if (mounted) {
      setState(() {
        _records = records;
        _isLoading = false;
      });
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认清除'),
        content: const Text('确定要清除所有提取历史记录吗？此操作不可撤销。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确定', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _db.clearExportHistory();
      _loadHistory();
    }
  }

  void _showDatePicker({required bool isStart}) async {
    final now = DateTime.now();
    final initialDate = isStart
        ? (_startDate ?? now.subtract(const Duration(days: 7)))
        : (_endDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
        }
      });
      _loadHistory();
    }
  }

  String _fmtMult(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    final s1 = v.toStringAsFixed(1);
    if (double.parse(s1) == v) return s1;
    return v.toStringAsFixed(2);
  }

  /// 金额精确到分：整数不显示小数，否则两位
  String _fmtAmount(double v) {
    if ((v - v.roundToDouble()).abs() < 0.005) {
      return v.round().toString();
    }
    return v.toStringAsFixed(2);
  }

  String _exportModeLabel(String mode) {
    switch (mode) {
      case 'copy': return '复制';
      case 'txt': return 'TXT';
      case 'csv': return 'CSV';
      default: return mode;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRecords;
    final batches = _groupedRecords(filtered);
    final totalBatches = batches.length;
    final totalMult = filtered.fold<double>(0, (s, r) => s + r.exportMultiplier);
    final totalAmount = filtered.fold<double>(0, (s, r) => s + r.amount);
    final hasKeyword = _searchKeyword.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('提取历史'),
        actions: [
          if (_records.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep, size: 20),
              tooltip: '清除全部',
              onPressed: _clearAll,
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 6, offset: const Offset(0, 2))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem('总批次', '$totalBatches批'),
                _buildStatItem('总记录', '${filtered.length}条'),
                _buildStatItem('总倍数', '${_fmtMult(totalMult)}倍'),
                _buildStatItem('总金额', '${_fmtAmount(totalAmount)}元'),
              ],
            ),
          ),
          _buildSearchBar(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                  _buildFilterChip('全部', 0, _lotteryTypeFilter == 0),
                  const SizedBox(width: 6),
                  _buildFilterChip('福彩3D', 1, _lotteryTypeFilter == 1),
                  const SizedBox(width: 6),
                  _buildFilterChip('排列三', 2, _lotteryTypeFilter == 2),
                ])),
              ),
              const SizedBox(width: 8),
              _buildDateChip('开始', _startDate, true),
              const SizedBox(width: 4),
              const Text('~', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(width: 4),
              _buildDateChip('结束', _endDate, false),
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : batches.isEmpty
                    ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.history, size: 48, color: Colors.grey[300]),
                        const SizedBox(height: 8),
                        Text(
                          hasKeyword ? '未找到号码「${_searchKeyword.trim()}」' : '暂无提取记录',
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
                        ),
                      ]))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: batches.length,
                        itemBuilder: (context, index) {
                          return _buildBatchCard(batches[index]);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  String _batchKey(_BatchGroup g) => g.batchUid.isNotEmpty
      ? 'batch_${g.batchUid}'
      : 'legacy_${g.time.millisecondsSinceEpoch ~/ 1000}';

  Widget _buildBatchCard(_BatchGroup batch) {
    final key = _batchKey(batch);
    final expanded = _expandedBatchKeys.contains(key);
    final batchMult = batch.records.fold<double>(0, (s, r) => s + r.exportMultiplier);
    final batchAmount = batch.records.fold<double>(0, (s, r) => s + r.amount);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border.withAlpha(80)),
      ),
      child: Column(children: [
        InkWell(
          onTap: () => setState(() {
            if (expanded) { _expandedBatchKeys.remove(key); } else { _expandedBatchKeys.add(key); }
          }),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              SizedBox(width: 70, child: Column(children: [
                Text(DateFormat('MM/dd').format(batch.time), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text(DateFormat('HH:mm').format(batch.time), style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
              ])),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${batch.records.length}个号码', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                Text('提 ${_fmtMult(batchMult)}倍 / ${_fmtAmount(batchAmount)}元', style: TextStyle(fontSize: 11, color: AppColors.danger)),
              ])),
              const SizedBox(width: 2),
              InkWell(
                onTap: () => _undoBatch(batch),
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withAlpha(16),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '撤回',
                    style: TextStyle(fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(icon: const Icon(Icons.copy, size: 16), padding: EdgeInsets.zero, constraints: const BoxConstraints(), tooltip: '复制', onPressed: () => _copyBatch(batch)),
              const SizedBox(width: 4),
              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: AppColors.primary.withAlpha(20), borderRadius: BorderRadius.circular(4)), child: Text(_exportModeLabel(batch.mode), style: TextStyle(fontSize: 10, color: AppColors.primary))),
              const SizedBox(width: 4),
              Icon(expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18, color: AppColors.textSecondary),
            ]),
          ),
        ),
        if (expanded)
          Container(
            color: AppColors.primary.withAlpha(8),
            child: Column(children: [
              const Divider(height: 1),
              ...batch.records.map((r) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(children: [
                  Expanded(flex: 2, child: Text(r.number, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1), decoration: BoxDecoration(color: AppColors.primary.withAlpha(15), borderRadius: BorderRadius.circular(3)), child: Text(r.playTypeName, style: TextStyle(fontSize: 9, color: AppColors.primary))),
                  const SizedBox(width: 8),
                  Text('${_fmtMult(r.exportMultiplier)}倍', style: const TextStyle(fontSize: 12, color: AppColors.danger, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 8),
                  Text('${_fmtAmount(r.amount)}元', style: TextStyle(fontSize: 11, color: AppColors.success)),
                ]),
              )),
              const SizedBox(height: 4),
            ]),
          ),
      ]),
    );
  }


  void _copyBatch(_BatchGroup batch) {
    final groups = <String, List<String>>{};
    final groupAmounts = <String, double>{};
    double totalAmount = 0;
    int totalCount = 0;
    for (final r in batch.records) {
      final key = '${r.lotteryType}_${r.exportMultiplier}';
      groups.putIfAbsent(key, () => []).add(r.number);
      groupAmounts[key] = (groupAmounts[key] ?? 0) + r.amount;
      totalAmount += r.amount;
      totalCount++;
    }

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
      final count = numbers.length;
      final prefix = lotteryType == 1 ? '福' : '体';

      for (var i = 0; i < numbers.length; i += 5) {
        final end = (i + 5).clamp(0, numbers.length);
        lines.add(numbers.sublist(i, end).join(' '));
      }
      lines.add('$prefix${multStr}倍×$count注  金额 ${_fmtAmount(groupAmounts[key]!)}');
      lines.add('');
    }

    lines.add('总合计：金额 ${_fmtAmount(totalAmount)} 元  共${totalCount}注');
    Clipboard.setData(ClipboardData(text: lines.join('\n')));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制 ${batch.records.length} 个号码'), duration: const Duration(seconds: 1)),
    );
  }

  /// 撤回整个提取批次：删除该批历史并把已提取倍数退回倍数总览。
  /// 旧版本数据（无 batch_uid / 无明细）无法自动退回倍数，只删除该批历史记录。
  Future<void> _undoBatch(_BatchGroup batch) async {
    final isLegacy = batch.batchUid.isEmpty;
    final batchMult = batch.records.fold<double>(0, (s, r) => s + r.exportMultiplier);
    final batchAmount = batch.records.fold<double>(0, (s, r) => s + r.amount);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('撤回该批次'),
        content: Text(
          isLegacy
              ? '该批次为旧版本数据，没有记录提取明细，无法自动把 ${_fmtMult(batchMult)} 倍退回倍数总览。\n\n'
                  '是否仅删除这批 ${batch.records.length} 个号码的提取记录？（倍数总览中的已提取倍数不会变化）'
              : '将删除这批 ${batch.records.length} 个号码的提取记录，并把 ${_fmtMult(batchMult)} 倍'
                  '（${_fmtAmount(batchAmount)}元）退回倍数总览，恢复为未提取前的剩余倍数。\n\n'
                  '已复制到剪贴板或已导出的 TXT/CSV 文件无法收回。',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isLegacy ? '仅删除记录' : '确认撤回', style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      if (isLegacy) {
        // 旧数据按秒分组，删除该秒内的全部旧批次历史行，不动投注记录
        await _db.deleteLegacyExportHistoryBySecond(batch.time);
        if (!mounted) return;
        setState(() {
          _expandedBatchKeys.remove(_batchKey(batch));
        });
        await _loadHistory();
        if (!mounted) return;
        ToastUtil.success(context, '已删除该批次记录（旧数据无法退回倍数）');
        return;
      }
      final result = await _db.undoExportBatch(batch.batchUid);
      if (!mounted) return;
      // 刷新倍数总览依赖的 Provider 内存数据（loadBets 内部会 notifyListeners）
      try {
        await Provider.of<BetProvider>(context, listen: false).loadBets();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _expandedBatchKeys.remove(_batchKey(batch));
      });
      await _loadHistory();
      if (!mounted) return;
      if (result.undone) {
        ToastUtil.success(context, '已撤回：退回 ${_fmtMult(result.restoredMultiplier)} 倍');
      } else {
        ToastUtil.warning(context, '该批次已撤回或不存在');
      }
    } catch (e) {
      if (mounted) ToastUtil.error(context, '撤回失败: $e');
    }
  }

  Widget _buildSearchBar() {
    final hasKeyword = _searchKeyword.trim().isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: hasKeyword ? AppColors.primary.withAlpha(120) : AppColors.border.withAlpha(80)),
      ),
      child: Row(children: [
        Icon(Icons.search, size: 18, color: hasKeyword ? AppColors.primary : AppColors.textSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: _searchController,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
              hintText: '搜索号码，如 853',
              hintStyle: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
            ),
            onChanged: (v) => setState(() => _searchKeyword = v),
          ),
        ),
        if (hasKeyword)
          GestureDetector(
            onTap: () {
              _searchController.clear();
              setState(() => _searchKeyword = '');
            },
            child: const Icon(Icons.cancel, size: 16, color: AppColors.textSecondary),
          ),
      ]),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(children: [
      Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.primary)),
      const SizedBox(height: 2),
      Text(label, style: TextStyle(fontSize: 9, color: AppColors.textSecondary)),
    ]);
  }

  Widget _buildFilterChip(String label, int type, bool selected) {
    return GestureDetector(
      onTap: () { setState(() => _lotteryTypeFilter = type); _loadHistory(); },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: selected ? AppColors.primary : AppColors.primary.withAlpha(20), borderRadius: BorderRadius.circular(12)),
        child: Text(label, style: TextStyle(fontSize: 12, color: selected ? Colors.white : AppColors.primary, fontWeight: FontWeight.w500)),
      ),
    );
  }

  Widget _buildDateChip(String label, DateTime? date, bool isStart) {
    final hasDate = date != null;
    return GestureDetector(
      onTap: () => _showDatePicker(isStart: isStart),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: hasDate ? AppColors.success.withAlpha(26) : AppColors.primary.withAlpha(15),
          borderRadius: BorderRadius.circular(12),
          border: hasDate ? Border.all(color: AppColors.success.withAlpha(100)) : null,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.calendar_today, size: 12, color: hasDate ? AppColors.success : AppColors.textSecondary),
          const SizedBox(width: 4),
          Text(hasDate ? DateFormat('MM/dd').format(date!) : label, style: TextStyle(fontSize: 11, color: hasDate ? AppColors.success : AppColors.textSecondary)),
          if (hasDate) GestureDetector(
            onTap: () { setState(() { if (isStart) { _startDate = null; } else { _endDate = null; } }); _loadHistory(); },
            child: const Icon(Icons.close, size: 12, color: AppColors.textSecondary),
          ),
        ]),
      ),
    );
  }
}

class _BatchGroup {
  final DateTime time;
  final String mode;
  final String batchUid;
  final List<ExportHistory> records;
  _BatchGroup({
    required this.time,
    required this.mode,
    this.batchUid = '',
    required this.records,
  });
}
