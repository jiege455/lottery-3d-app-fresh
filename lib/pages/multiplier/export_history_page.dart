import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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
        title: const Text('确认清空'),
        content: const Text('确定要清空所有提取历史记录吗？此操作不可恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空', style: TextStyle(color: Colors.white)),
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
      case 'copy':
        return '复制';
      case 'txt':
        return 'TXT';
      case 'csv':
        return 'CSV';
      default:
        return mode;
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalMult = _records.fold<double>(0, (sum, r) => sum + r.exportMultiplier);
    final totalAmount = _records.fold<double>(0, (sum, r) => sum + r.amount);

    return Scaffold(
      appBar: AppBar(
        title: const Text('提取历史'),
        actions: [
          if (_records.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep, size: 20),
              tooltip: '清空历史',
              onPressed: _clearAll,
            ),
        ],
      ),
      body: Column(
        children: [
          // 统计卡片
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
                _buildStatItem('提取次数', '${_records.length}次'),
                _buildStatItem('合计倍数', '${_fmtMult(totalMult)}倍'),
                _buildStatItem('合计金额', '${totalAmount.toStringAsFixed(0)}元'),
              ],
            ),
          ),
          // 筛选栏
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip('全部', 0, _lotteryTypeFilter == 0),
                        const SizedBox(width: 6),
                        _buildFilterChip('福彩3D', 1, _lotteryTypeFilter == 1),
                        const SizedBox(width: 6),
                        _buildFilterChip('排列三', 2, _lotteryTypeFilter == 2),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildDateChip('开始', _startDate, true),
                const SizedBox(width: 4),
                const Text('~', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(width: 4),
                _buildDateChip('结束', _endDate, false),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 列表
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _records.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history, size: 48, color: Colors.grey[300]),
                            const SizedBox(height: 8),
                            Text('暂无提取记录', style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
                          ],
                        ),
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: (notification) {
                          if (notification is ScrollEndNotification) {
                            final metrics = notification.metrics;
                            if (metrics.pixels >= metrics.maxScrollExtent - 100) {
                              _loadMore();
                            }
                          }
                          return false;
                        },
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _records.length + (_hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index >= _records.length) {
                              return const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                              );
                            }
                            return _buildRecordCard(_records[index]);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primary)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }

  Widget _buildFilterChip(String label, int type, bool selected) {
    return GestureDetector(
      onTap: () {
        setState(() => _lotteryTypeFilter = type);
        _loadHistory();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.primary.withAlpha(20),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12, color: selected ? Colors.white : AppColors.primary, fontWeight: FontWeight.w500),
        ),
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_today, size: 12, color: hasDate ? AppColors.success : AppColors.textSecondary),
            const SizedBox(width: 4),
            Text(
              hasDate ? DateFormat('MM/dd').format(date!) : label,
              style: TextStyle(fontSize: 11, color: hasDate ? AppColors.success : AppColors.textSecondary),
            ),
            if (hasDate)
              GestureDetector(
                onTap: () {
                  setState(() {
                    if (isStart) {
                      _startDate = null;
                    } else {
                      _endDate = null;
                    }
                  });
                  _loadHistory();
                },
                child: const Icon(Icons.close, size: 12, color: AppColors.textSecondary),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordCard(ExportHistory record) {
    return Dismissible(
      key: Key('history_${record.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        color: AppColors.danger,
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      confirmDismiss: (_) async {
        if (record.id != null) {
          await _db.deleteExportHistory(record.id!);
        }
        _loadHistory();
        return false; // We handle removal via reload
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border.withAlpha(80)),
        ),
        child: Row(
          children: [
            // 时间
            SizedBox(
              width: 60,
              child: Column(
                children: [
                  Text(
                    DateFormat('MM/dd').format(record.createTime),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    DateFormat('HH:mm').format(record.createTime),
                    style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            // 号码
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.number,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    record.playTypeName,
                    style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            // 提取信息
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${_fmtMult(record.exportMultiplier)}倍',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.danger),
                ),
                Text(
                  '${record.amount.toStringAsFixed(0)}元',
                  style: TextStyle(fontSize: 10, color: AppColors.success),
                ),
              ],
            ),
            const SizedBox(width: 8),
            // 导出方式
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _exportModeLabel(record.exportMode),
                style: TextStyle(fontSize: 10, color: AppColors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
