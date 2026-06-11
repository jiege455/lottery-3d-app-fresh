import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../models/export_history.dart';
import '../../services/db_service.dart';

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
  static const int _pageSize = 50;
  int _currentLimit = 50;
  bool _hasMore = true;
  final Set<int> _expandedBatchKeys = {};

  List<_BatchGroup> _groupedRecords() {
    final groups = <int, _BatchGroup>{};
    for (final r in _records) {
      final key = r.createTime.millisecondsSinceEpoch ~/ 1000; // group by second
      groups.putIfAbsent(key, () => _BatchGroup(time: r.createTime, mode: r.exportMode, records: []));
      groups[key]!.records.add(r);
    }
    return groups.values.toList();
  }

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    _currentLimit = _pageSize;
    final records = await _db.getExportHistory(
      lotteryType: _lotteryTypeFilter > 0 ? _lotteryTypeFilter : null,
      startDate: _startDate,
      endDate: _endDate,
      limit: _currentLimit,
    );
    if (mounted) {
      setState(() {
        _records = records;
        _hasMore = records.length >= _currentLimit;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_hasMore || _isLoading) return;
    _currentLimit += _pageSize;
    final records = await _db.getExportHistory(
      lotteryType: _lotteryTypeFilter > 0 ? _lotteryTypeFilter : null,
      startDate: _startDate,
      endDate: _endDate,
      limit: _currentLimit,
    );
    if (mounted) {
      setState(() {
        _records = records;
        _hasMore = records.length >= _currentLimit;
      });
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('????'),
        content: const Text('???????????????????????'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('??')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('??', style: TextStyle(color: Colors.white)),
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
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  String _exportModeLabel(String mode) {
    switch (mode) {
      case 'copy': return '??';
      case 'txt': return 'TXT';
      case 'csv': return 'CSV';
      default: return mode;
    }
  }

  @override
  Widget build(BuildContext context) {
    final batches = _groupedRecords();
    final totalBatches = batches.length;
    final totalMult = _records.fold<double>(0, (s, r) => s + r.exportMultiplier);
    final totalAmount = _records.fold<double>(0, (s, r) => s + r.amount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('????'),
        actions: [
          if (_records.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep, size: 20),
              tooltip: '????',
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
                _buildStatItem('???', '$totalBatches?'),
                _buildStatItem('???', '${_records.length}?'),
                _buildStatItem('????', '${_fmtMult(totalMult)}?'),
                _buildStatItem('????', '${totalAmount.toStringAsFixed(0)}?'),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                  _buildFilterChip('??', 0, _lotteryTypeFilter == 0),
                  const SizedBox(width: 6),
                  _buildFilterChip('??3D', 1, _lotteryTypeFilter == 1),
                  const SizedBox(width: 6),
                  _buildFilterChip('???', 2, _lotteryTypeFilter == 2),
                ])),
              ),
              const SizedBox(width: 8),
              _buildDateChip('??', _startDate, true),
              const SizedBox(width: 4),
              const Text('~', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(width: 4),
              _buildDateChip('??', _endDate, false),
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
                        Text('??????', style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
                      ]))
                    : NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n is ScrollEndNotification && n.metrics.pixels >= n.metrics.maxScrollExtent - 100) _loadMore();
                          return false;
                        },
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: batches.length + (_hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index >= batches.length) {
                              return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
                            }
                            return _buildBatchCard(batches[index]);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  int _batchKey(_BatchGroup g) => g.time.millisecondsSinceEpoch ~/ 1000;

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
                Text('${batch.records.length}???', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                Text('?? ${_fmtMult(batchMult)}? / ${batchAmount.toStringAsFixed(0)}?', style: TextStyle(fontSize: 11, color: AppColors.danger)),
              ])),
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
                  Text('${_fmtMult(r.exportMultiplier)}?', style: const TextStyle(fontSize: 12, color: AppColors.danger, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 8),
                  Text('${r.amount.toStringAsFixed(0)}?', style: TextStyle(fontSize: 11, color: AppColors.success)),
                ]),
              )),
              const SizedBox(height: 4),
            ]),
          ),
      ]),
    );
  }


  void _copyBatch(_BatchGroup batch) {
    final groups = <String, Map<String, List<String>>>{};
    double totalMult = 0;
    double totalAmount = 0;
    for (final r in batch.records) {
      final m = _fmtMult(r.exportMultiplier);
      groups.putIfAbsent(r.playTypeName, () => {});
      groups[r.playTypeName]!.putIfAbsent(m, () => []).add(r.number);
      totalMult += r.exportMultiplier;
      totalAmount += r.amount;
    }
    final lines = <String>[];
    groups.forEach((playType, multMap) {
      multMap.forEach((multStr, numbers) {
        for (var i = 0; i < numbers.length; i += 5) {
          final end = (i + 5).clamp(0, numbers.length);
          lines.add('${numbers.sublist(i, end).join(" ")}  $playType  ${multStr}倍');
        }
      });
    });
    lines.add('');
    lines.add('合计：提取 ${_fmtMult(totalMult)} 倍  金额 ${totalAmount.toStringAsFixed(0)} 元');
    Clipboard.setData(ClipboardData(text: lines.join("\n")));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制 ${batch.records.length} 个号码'), duration: const Duration(seconds: 1)),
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
  final List<ExportHistory> records;
  _BatchGroup({required this.time, required this.mode, required this.records});
}
