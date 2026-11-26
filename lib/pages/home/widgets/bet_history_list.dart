import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/constants/play_types.dart';
import '../../../core/utils/batch_parser.dart';
import '../../../core/utils/play_type_expander.dart';
import '../../../services/check_service.dart';
import '../../../models/bet_record.dart';
import '../../../providers/bet_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/db_service.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/toast.dart';
import '../../../widgets/advanced_search_dialog.dart';
import 'multiplier_manage_page.dart';

class BetHistoryList extends StatefulWidget {
  const BetHistoryList({super.key});

  @override
  State<BetHistoryList> createState() => _BetHistoryListState();
}

class _BetHistoryListState extends State<BetHistoryList> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _displayBatchCount = 10;
  bool _isSearchMode = false;
  List<BetRecord> _searchResults = [];
  int _searchTotalCount = 0;
  bool _isSearching = false;
  final Set<int> _selectedIds = {};
  bool _isSelectMode = false;
  final Set<String> _expandedBatches = {};
  static const int _collapsedItemCount = 6;
  int? _lastLotteryType;
  DateTime _selectedDate = DateTime.now();
  bool _showAllDates = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _lastLotteryType = Provider.of<SettingsProvider>(context, listen: false).defaultLotteryType;
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _checkLotteryTypeReset() {
    final currentType = Provider.of<SettingsProvider>(context, listen: false).defaultLotteryType;
    if (_lastLotteryType != null && _lastLotteryType != currentType) {
      _displayBatchCount = 10;
      _expandedBatches.clear();
    }
    _lastLotteryType = currentType;
  }

  List<BetRecord> _getDisplayBets() {
    if (_isSearchMode) return _searchResults;
    final lotteryType = Provider.of<SettingsProvider>(context).defaultLotteryType;
    final bets = Provider.of<BetProvider>(context).bets.where((b) => b.lotteryType == lotteryType).toList();
    
    // 按日期筛选
    final filteredByDate = _showAllDates 
        ? bets 
        : bets.where((b) => _isSameDay(b.createTime, _selectedDate)).toList();
    
    if (_searchQuery.isEmpty) return filteredByDate;
    final query = _searchQuery.toLowerCase();
    return filteredByDate.where((b) =>
      b.number.toLowerCase().contains(query) ||
      b.playTypeName.toLowerCase().contains(query) ||
      b.playType.toLowerCase().contains(query) ||
      b.batchId.toLowerCase().contains(query)
    ).toList();
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _getDateLabel(DateTime date) {
    final now = DateTime.now();
    if (_isSameDay(date, now)) return '今天';
    if (_isSameDay(date, now.subtract(const Duration(days: 1)))) return '昨天';
    return DateFormat('MM月dd日').format(date);
  }

  Map<String, List<BetRecord>> _getGroupedBets(List<BetRecord> bets) {
    final grouped = <String, List<BetRecord>>{};
    for (final bet in bets) {
      grouped.putIfAbsent(bet.batchId, () => []).add(bet);
    }
    return grouped;
  }

  void _deleteBet(int id) async {
    await Provider.of<BetProvider>(context, listen: false).deleteBet(id);
    _selectedIds.remove(id);
    if (!mounted) return;
    ToastUtil.success(context, '已删除');
  }

  void _confirmDelete(BetRecord bet) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('确认删除'),
      content: Text('确定要删除 ${bet.number}(${bet.playTypeName})这条记录吗？'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () { Navigator.pop(ctx); if (bet.id != null) _deleteBet(bet.id!); },
          child: const Text('删除', style: TextStyle(color: Colors.white)),
        ),
      ],
    ));
  }

  void _showEditDialog(BetRecord bet) {
    final multiplierCtl = TextEditingController(text: (bet.multiplier * bet.baseAmount).toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑投注'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('号码: ${bet.number}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('玩法: ${bet.playTypeName}', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: multiplierCtl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: '每注金额(元)',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () async {
              final newAmount = double.tryParse(multiplierCtl.text);
              if (newAmount == null || newAmount <= 0) {
                ToastUtil.warning(context, '请输入有效金额');
                return;
              }
              Navigator.pop(ctx);
              final newMultiplier = bet.baseAmount > 0 ? newAmount / bet.baseAmount : 1.0;
              final updated = bet.copyWith(multiplier: newMultiplier);
              await Provider.of<BetProvider>(context, listen: false).updateBet(updated);
              if (mounted) ToastUtil.success(context, '已更新');
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _showBatchEditDialog(String batchId, List<BetRecord> bets) {
    final batchMultiplierCtl = TextEditingController();
    final editControllers = <int, TextEditingController>{};
    for (final bet in bets) {
      if (bet.id != null) {
        editControllers[bet.id!] = TextEditingController(text: (bet.multiplier * bet.baseAmount).toString());
      }
    }
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('编辑批次 (${bets.length}注)'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight.withAlpha(51),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.edit_note, size: 16, color: AppColors.primary),
                      const SizedBox(width: 8),
                      const Text('批量修改金额', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                      const Spacer(),
                      SizedBox(
                        width: 80,
                        height: 32,
                        child: TextField(
                          controller: batchMultiplierCtl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                            border: OutlineInputBorder(),
                            hintText: '金额',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        onPressed: () {
                          final newMult = double.tryParse(batchMultiplierCtl.text);
                          if (newMult == null || newMult <= 0) return;
                          setDialogState(() {
                            for (final ctl in editControllers.values) {
                              ctl.text = newMult.toString();
                            }
                          });
                        },
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4)),
                        child: const Text('应用', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: bets.map((bet) {
                        if (bet.id == null) return const SizedBox.shrink();
                        final ctl = editControllers[bet.id]!;
                        Color playColor = AppColors.primary;
                        final pt = PlayTypes.all.firstWhere((p) => p.code == bet.playType, orElse: () => PlayTypes.all.first);
                        final colorKey = PlayTypes.categoryColorKey[pt.category] ?? 'basic';
                        playColor = AppColors.playTypeColors[colorKey] ?? AppColors.primary;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: playColor.withAlpha(26), borderRadius: BorderRadius.circular(4)),
                                child: Text(bet.number, style: TextStyle(fontSize: 12, color: playColor, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(color: playColor.withAlpha(15), borderRadius: BorderRadius.circular(3)),
                                child: Text(bet.playTypeName, style: TextStyle(fontSize: 9, color: playColor)),
                              ),
                              const Spacer(),
                              SizedBox(
                                width: 60,
                                height: 28,
                                child: TextField(
                                  controller: ctl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                                    border: OutlineInputBorder(),
                                    suffixText: '倍',
                                    suffixStyle: TextStyle(fontSize: 9),
                                  ),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            ElevatedButton(
              onPressed: () async {
                final updatedBets = <BetRecord>[];
                for (final bet in bets) {
                  if (bet.id == null) continue;
                  final ctl = editControllers[bet.id];
                  if (ctl == null) continue;
                  final newAmount = double.tryParse(ctl.text);
                  if (newAmount == null || newAmount <= 0) continue;
                  final newMultiplier = bet.baseAmount > 0 ? newAmount / bet.baseAmount : 1.0;
                  updatedBets.add(bet.copyWith(multiplier: newMultiplier));
                }
                if (updatedBets.isEmpty) {
                  ToastUtil.warning(context, '请输入有效金额');
                  return;
                }
                Navigator.pop(ctx);
                await Provider.of<BetProvider>(context, listen: false).updateBetsBatch(updatedBets);
                if (mounted) ToastUtil.success(context, '已更新${updatedBets.length}条记录');
              },
              child: const Text('保存全部'),
            ),
          ],
        ),
      ),
    ).then((_) {
      for (final ctl in editControllers.values) {
        ctl.dispose();
      }
      batchMultiplierCtl.dispose();
    });
  }

  Future<void> _doAdvancedSearch(Map<String, dynamic> params) async {
    setState(() => _isSearching = true);
    try {
      final lotteryType = Provider.of<SettingsProvider>(context, listen: false).defaultLotteryType;
      final results = await Provider.of<BetProvider>(context, listen: false).searchBets(
        lotteryType: lotteryType,
        keyword: params['keyword'] as String?,
        playType: params['playType'] as String?,
        minAmount: params['minAmount'] as double?,
        maxAmount: params['maxAmount'] as double?,
        startDate: params['startDate'] as DateTime?,
        endDate: params['endDate'] as DateTime?,
        page: 1,
        pageSize: 200,
      );
      final count = await Provider.of<BetProvider>(context, listen: false).getSearchBetsCount(
        lotteryType: lotteryType,
        keyword: params['keyword'] as String?,
        playType: params['playType'] as String?,
        minAmount: params['minAmount'] as double?,
        maxAmount: params['maxAmount'] as double?,
        startDate: params['startDate'] as DateTime?,
        endDate: params['endDate'] as DateTime?,
      );
      if (mounted) {
        setState(() {
          _isSearchMode = true;
          _searchResults = results;
          _searchTotalCount = count;
          _isSearching = false;
          _displayBatchCount = 10;
          _expandedBatches.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSearching = false);
        ToastUtil.error(context, '搜索失败: $e');
      }
    }
  }

  void _exitSearchMode() {
    setState(() {
      _isSearchMode = false;
      _searchResults = [];
      _searchTotalCount = 0;
      _selectedIds.clear();
      _isSelectMode = false;
      _displayBatchCount = 10;
      _expandedBatches.clear();
    });
  }

  void _deleteSelected() async {
    if (_selectedIds.isEmpty) return;
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('批量删除'),
      content: Text('确定要删除选中的 ${_selectedIds.length} 条记录吗？'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () async {
            Navigator.pop(ctx);
            await Provider.of<BetProvider>(context, listen: false).deleteBetsByIds(_selectedIds.toList());
            _selectedIds.clear();
            setState(() => _isSelectMode = false);
            if (!mounted) return;
            ToastUtil.success(context, '已批量删除');
          },
          child: const Text('删除', style: TextStyle(color: Colors.white)),
        ),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final displayBets = _getDisplayBets();
    _checkLotteryTypeReset();
    final groupedBets = _getGroupedBets(displayBets);
    final batchIds = groupedBets.keys.toList()..sort((a, b) {
      final aBets = groupedBets[a]!;
      final bBets = groupedBets[b]!;
      return bBets.first.createTime.compareTo(aBets.first.createTime);
    });
    final displayBatches = batchIds.take(_displayBatchCount).toList();
    final totalBets = displayBets;
    final totalAmount = totalBets.fold<double>(0, (sum, b) => sum + b.multiplier * b.baseAmount);
    final hasMoreBatches = displayBatches.length < batchIds.length;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm), boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            if (_isSelectMode)
              Checkbox(
                value: _selectedIds.length == totalBets.length && totalBets.isNotEmpty,
                onChanged: (v) {
                  setState(() {
                    if (v == true) {
                      _selectedIds.clear();
                      for (final b in totalBets) {
                        if (b.id != null) _selectedIds.add(b.id!);
                      }
                    } else {
                      _selectedIds.clear();
                    }
                  });
                },
              ),
            Text(_isSearchMode ? '搜索结果' : '投注记录', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            if (!_isSearchMode) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => _showDatePicker(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withAlpha(26),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.primary.withAlpha(50)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.calendar_today, size: 12, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        _showAllDates ? '全部' : _getDateLabel(_selectedDate),
                        style: TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.arrow_drop_down, size: 14, color: AppColors.primary),
                    ],
                  ),
                ),
              ),
            ],
          ]),
          Row(children: [
            if (_isSearchMode)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text('$_searchTotalCount条', style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600)),
              ),
            if (!_isSearchMode) ...[
              Text('${totalBets.length}注', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(width: 8),
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: AppColors.danger.withAlpha(26), borderRadius: BorderRadius.circular(10)), child: Text('${totalAmount.toStringAsFixed(2)}元', style: TextStyle(fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w600))),
            ],
            const SizedBox(width: 4),
            if (_isSelectMode && _selectedIds.isNotEmpty)
              IconButton(
                onPressed: _deleteSelected,
                icon: Icon(Icons.delete, size: 20, color: AppColors.danger),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            IconButton(
              onPressed: () => setState(() => _isSelectMode = !_isSelectMode),
              icon: Icon(_isSelectMode ? Icons.check_circle : Icons.checklist, size: 20, color: _isSelectMode ? AppColors.primary : AppColors.textSecondary),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
          ]),
        ]),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() { _searchQuery = v; _displayBatchCount = 10; _expandedBatches.clear(); }),
                decoration: InputDecoration(
                  hintText: '搜索号码/玩法/批次...',
                  prefixIcon: Icon(Icons.search, size: 18, color: AppColors.textLight),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () { _searchController.clear(); setState(() { _searchQuery = ''; _displayBatchCount = 10; _expandedBatches.clear(); }); },
                          icon: Icon(Icons.clear, size: 16, color: AppColors.textLight),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AdvancedSearchDialog(
                    lotteryType: Provider.of<SettingsProvider>(context, listen: false).defaultLotteryType,
                    onSearch: _doAdvancedSearch,
                  ),
                );
              },
              icon: Icon(Icons.tune, color: AppColors.primary),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primaryLight,
                padding: const EdgeInsets.all(10),
              ),
            ),
          ],
        ),
        if (_isSearchMode)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Icon(Icons.filter_alt, size: 14, color: AppColors.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '高级搜索结果: $_searchTotalCount 条',
                    style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w500),
                  ),
                ),
                TextButton(
                  onPressed: _exitSearchMode,
                  child: const Text('退出搜索', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        if (_isSearching)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
        else if (totalBets.isEmpty)
          EmptyState(message: _isSearchMode ? '没有搜索到结果' : '暂无投注记录', icon: Icons.receipt_long_outlined)
        else
          ...displayBatches.map((batchId) {
            final bets = groupedBets[batchId]!;
            final batchAmount = bets.fold<double>(0, (sum, b) => sum + b.multiplier * b.baseAmount);
            return _buildBatchItem(batchId, bets, batchAmount);
          }),
        if (!_isSearching && hasMoreBatches) Center(child: Padding(padding: const EdgeInsets.only(top: 8), child: TextButton.icon(onPressed: () => setState(() => _displayBatchCount += 10), icon: const Icon(Icons.expand_more, size: 16), label: Text('加载更多 (${batchIds.length - displayBatches.length}个批次)')))),
      ]),
    );
  }

  Widget _buildBatchItem(String batchId, List<BetRecord> bets, double batchAmount) {
    final firstBet = bets.first;
    final batchTime = firstBet.createTime;
    final isExpanded = _expandedBatches.contains(batchId);
    final playTypeSet = <String>{};
    final playTypeNameMap = <String, String>{};
    for (final bet in bets) {
      if (playTypeSet.add(bet.playType)) {
        playTypeNameMap[bet.playType] = bet.playTypeName;
      }
    }
    final displayBets = (isExpanded || bets.length <= _collapsedItemCount)
        ? bets
        : bets.sublist(0, _collapsedItemCount);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppStyles.radiusSm),
        border: Border.all(color: AppColors.border.withAlpha(128)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.receipt_long, size: 16, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '批次：${batchId.substring(0, batchId.length > 10 ? 10 : batchId.length)}...',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // 「已转直选」标记：批次号带 conv- 前缀说明由组选批次转换而来
                    if (batchId.startsWith('conv-'))
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.success.withAlpha(26),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '已转直选',
                          style: TextStyle(fontSize: 10, color: AppColors.success, fontWeight: FontWeight.w600),
                        ),
                      ),
                    Text(DateFormat('MM-dd HH:mm').format(batchTime), style: TextStyle(fontSize: 10, color: AppColors.textLight)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: playTypeSet.map((code) {
              Color tagColor = AppColors.primary;
              final pt = PlayTypes.all.firstWhere((p) => p.code == code, orElse: () => PlayTypes.all.first);
              final colorKey = PlayTypes.categoryColorKey[pt.category] ?? 'basic';
              tagColor = AppColors.playTypeColors[colorKey] ?? AppColors.primary;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: tagColor.withAlpha(26),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  playTypeNameMap[code] ?? code,
                  style: TextStyle(fontSize: 10, color: tagColor, fontWeight: FontWeight.w600),
                ),
              );
            }).toList(),
          ),
          const Divider(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final chipWidth = 90.0;
              final crossCount = (constraints.maxWidth / chipWidth).floor().clamp(3, 6);
              final actualWidth = (constraints.maxWidth - (crossCount - 1) * 4) / crossCount;
              return Wrap(
                spacing: 4,
                runSpacing: 4,
                children: displayBets.map((bet) {
                  Color playColor = AppColors.primary;
                  final pt = PlayTypes.all.firstWhere((p) => p.code == bet.playType, orElse: () => PlayTypes.all.first);
                  final colorKey = PlayTypes.categoryColorKey[pt.category] ?? 'basic';
                  playColor = AppColors.playTypeColors[colorKey] ?? AppColors.primary;
                  final isSelected = _isSelectMode && bet.id != null && _selectedIds.contains(bet.id);
                  return GestureDetector(
                    onLongPress: () => _showEditDialog(bet),
                    onTap: _isSelectMode && bet.id != null
                        ? () => setState(() {
                              if (_selectedIds.contains(bet.id)) {
                                _selectedIds.remove(bet.id);
                              } else {
                                _selectedIds.add(bet.id!);
                              }
                            })
                        : null,
                    child: Container(
                      width: actualWidth,
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                      decoration: BoxDecoration(
                        color: isSelected ? playColor.withAlpha(77) : playColor.withAlpha(26),
                        borderRadius: BorderRadius.circular(4),
                        border: isSelected ? Border.all(color: playColor, width: 1.5) : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isSelectMode)
                            Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: Icon(
                                isSelected ? Icons.check_box : Icons.check_box_outline_blank,
                                size: 12,
                                color: playColor,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              '${bet.number} ${(bet.multiplier * bet.baseAmount).toStringAsFixed(2)}元',
                              style: TextStyle(fontSize: 10, color: playColor, fontWeight: FontWeight.w500, fontFamily: 'monospace'),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          if (bets.length > _collapsedItemCount) ...[
            const SizedBox(height: 6),
            GestureDetector(
              onTap: () => setState(() {
                if (isExpanded) {
                  _expandedBatches.remove(batchId);
                } else {
                  _expandedBatches.add(batchId);
                }
              }),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withAlpha(51),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      isExpanded ? '收起' : '展开全部 (${bets.length}条)',
                      style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      size: 14,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Wrap(
                  children: [
                    TextButton(
                      onPressed: () => _confirmDeleteBatch(batchId, bets),
                      child: Text('删除批次', style: TextStyle(fontSize: 11, color: AppColors.danger)),
                    ),
                    TextButton(
                      onPressed: () => _showBatchEditDialog(batchId, bets),
                      child: Text('编辑', style: TextStyle(fontSize: 11, color: AppColors.primary)),
                    ),
                    // "改福/改体"按钮：根据当前批次彩票类型显示不同文字
                    TextButton(
                      // 点击时确认更改整个批次的彩票类型
                      onPressed: () => _confirmChangeBatchLotteryType(bets),
                      // 福彩3D显示"改体"，排列三显示"改福"
                      child: Text(
                        firstBet.lotteryType == 1 ? '改体' : '改福',
                        style: TextStyle(fontSize: 11, color: AppColors.warning), // 使用警告色区分
                      ),
                    ),
                    // "转直选"按钮：批次内存在可转的组选类记录时显示
                    if (bets.any(_canConvertBet))
                      TextButton(
                        onPressed: () => _confirmConvertBatchToSingle(batchId, bets),
                        child: Text('转直选', style: TextStyle(fontSize: 11, color: AppColors.success)),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  Text('${bets.length}注', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  const SizedBox(width: 8),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: AppColors.danger.withAlpha(26), borderRadius: BorderRadius.circular(10)), child: Text('${batchAmount.toStringAsFixed(2)}元', style: TextStyle(fontSize: 11, color: AppColors.danger, fontWeight: FontWeight.w600))),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 判断记录是否可转为直选（非直选且转换器支持）
  bool _canConvertBet(BetRecord bet) {
    return bet.playType != 'single' && PlayTypeExpander.shouldConvert(bet.playType);
  }

  /// 构建赔率换算所需的本金表（与录入页口径一致）
  Map<String, double> _getBaseAmountMapForConvert() {
    final map = <String, double>{};
    for (final pt in PlayTypes.all) {
      map[pt.code] = pt.baseAmount;
    }
    return map;
  }

  /// 整批次转直选：批次内组选类记录删旧插新，直选记录保持不变
  /// 转换后批次号加 conv- 前缀，列表据此显示「已转直选」标记
  /// [batchId] 批次ID [bets] 批次内所有投注记录
  void _confirmConvertBatchToSingle(String batchId, List<BetRecord> bets) {
    final convertBets = bets.where(_canConvertBet).toList();
    if (convertBets.isEmpty) return;

    // 整批拦截：已校验或已兑付的记录不允许转，防止状态错乱
    final hasBlocked = convertBets.any((b) => b.checkedIssue.isNotEmpty || b.paidStatus);
    if (hasBlocked) {
      ToastUtil.warning(context, '批次内有已校验/已兑付记录，不能转直选');
      return;
    }

    // 同步赔率与本金表（与录入页自动转直选完全同一套换算口径）
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    BatchParser.setOddsMap(
      oddsMap: CheckService.oddsMap,
      baseAmountMap: _getBaseAmountMapForConvert(),
      singleOddsPerYuan: 925.0,
    );
    final singleBaseAmount = settings.getPlayTypeAmount('single');
    final newBatchId = 'conv-$batchId';

    // 内存预演转换：逐条转换以保留各源记录的创建时间，并收集逐条明细供确认弹窗展示
    final newBets = <BetRecord>[];
    final detailRows = <Widget>[];
    for (final bet in convertBets) {
      final converted = PlayTypeExpander.convertItems([
        ParsedItem(
          number: bet.number,
          playType: bet.playType,
          playTypeName: bet.playTypeName,
          multiplier: bet.multiplier,
          color: PlayTypes.getByCode(bet.playType)?.color ?? AppColors.primary,
          baseAmount: bet.baseAmount,
          lotteryType: bet.lotteryType,
        ),
      ], singleBaseAmount: singleBaseAmount);
      // 若存在无法展开为直选的记录（如4码以上双飞组六），整批取消
      if (converted.any((it) => it.playType != 'single')) {
        ToastUtil.warning(context, '${bet.number}(${bet.playTypeName})无法展开为直选，已取消转换');
        return;
      }
      final srcAmount = bet.multiplier * bet.baseAmount;
      final convertedAmount = converted.fold<double>(0, (sum, it) => sum + it.multiplier * it.baseAmount);
      detailRows.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${bet.playTypeName} ${bet.number}  ${srcAmount.toStringAsFixed(2)}元',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 2),
            Text(
              '  → ${converted.length}条直选  合计${convertedAmount.toStringAsFixed(2)}元',
              style: const TextStyle(fontSize: 12, color: AppColors.success),
            ),
          ],
        ),
      ));
      for (final it in converted) {
        newBets.add(BetRecord(
          number: it.number,
          playType: 'single',
          playTypeName: '直选',
          lotteryType: it.lotteryType,
          multiplier: it.multiplier,
          baseAmount: it.baseAmount,
          batchId: newBatchId,
          createTime: bet.createTime,
        ));
      }
    }

    final unchangedCount = bets.length - convertBets.length;
    final unchangedAmount = bets
        .where((b) => !_canConvertBet(b))
        .fold<double>(0, (sum, b) => sum + b.multiplier * b.baseAmount);
    final oldAmount = bets.fold<double>(0, (sum, b) => sum + b.multiplier * b.baseAmount);
    final newAmount = newBets.fold<double>(0, (sum, b) => sum + b.multiplier * b.baseAmount) + unchangedAmount;
    final detailHeight = (detailRows.length * 46.0 + 8).clamp(0.0, 200.0).toDouble();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('确认转直选（${convertBets.length}条 → ${newBets.length}条）'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: detailHeight,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: detailRows,
                  ),
                ),
              ),
              const Divider(height: 16),
              if (unchangedCount > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '直选记录 $unchangedCount 条保持不动（${unchangedAmount.toStringAsFixed(2)}元）',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ),
              Text(
                '合计：${oldAmount.toStringAsFixed(2)}元 → ${newAmount.toStringAsFixed(2)}元',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.danger),
              ),
              const SizedBox(height: 4),
              const Text(
                '金额按中奖金额守恒换算，中了赔的钱不变，所以合计变小',
                style: TextStyle(fontSize: 11, color: AppColors.textLight),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final ids = convertBets.where((b) => b.id != null).map((b) => b.id!).toList();
              if (ids.isNotEmpty) {
                await Provider.of<BetProvider>(context, listen: false).deleteBetsByIds(ids);
              }
              if (newBets.isNotEmpty) {
                await Provider.of<BetProvider>(context, listen: false).addBetsBatch(newBets);
              }
              if (!mounted) return;
              ToastUtil.success(context, '已转换${convertBets.length}条 → ${newBets.length}条直选');
            },
            child: const Text('确认转换'),
          ),
        ],
      ),
    );
  }

  /// 显示确认更改整批彩票类型的弹窗
  /// [bets] 需要更改的批次内所有投注记录
  void _confirmChangeBatchLotteryType(List<BetRecord> bets) {
    if (bets.isEmpty) return; // 空列表直接返回
    // 当前彩票类型
    final currentType = bets.first.lotteryType;
    // 目标彩票类型：福改体(1→2)，体改福(2→1)
    final newLotteryType = currentType == 1 ? 2 : 1;
    // 来源类型名称
    final sourceName = currentType == 1 ? '福彩3D' : '排列三';
    // 目标类型名称
    final targetName = newLotteryType == 1 ? '福彩3D' : '排列三';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认更改彩票类型'), // 弹窗标题
        content: Text('确定将此批次 ${bets.length} 条记录从$sourceName改为$targetName吗？'), // 弹窗内容
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx), // 取消按钮：关闭弹窗
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx); // 关闭确认弹窗
              // 遍历批次中所有记录，逐条更新彩票类型
              for (final bet in bets) {
                if (bet.id != null) {
                  // 调用BetProvider更新该记录的彩票类型
                  await Provider.of<BetProvider>(context, listen: false)
                      .updateBetLotteryType(bet.id!, newLotteryType);
                }
              }
              if (mounted) {
                ToastUtil.success(context, '已将${bets.length}条记录改为$targetName'); // 提示成功
              }
            },
            child: const Text('确认更改'), // 确认按钮
          ),
        ],
      ),
    );
  }

  /// 显示确认更改单条记录彩票类型的弹窗
  /// [bet] 需要更改的投注记录
  /// [newLotteryType] 目标彩票类型（1=福彩3D, 2=排列三）
  void _confirmChangeLotteryType(BetRecord bet, int newLotteryType) {
    // 目标类型的名称，用于弹窗显示
    final targetName = newLotteryType == 1 ? '福彩3D' : '排列三';
    // 来源类型的名称，用于弹窗显示
    final sourceName = bet.lotteryType == 1 ? '福彩3D' : '排列三';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认更改彩票类型'), // 弹窗标题
        content: Text('确定将 ${bet.number}(${bet.playTypeName}) 从$sourceName改为$targetName吗？'), // 弹窗内容
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx), // 取消按钮：关闭弹窗
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx); // 关闭确认弹窗
              if (bet.id != null) {
                // 调用BetProvider更新该记录的彩票类型
                await Provider.of<BetProvider>(context, listen: false)
                    .updateBetLotteryType(bet.id!, newLotteryType);
                if (mounted) {
                  ToastUtil.success(context, '已改为$targetName'); // 提示成功
                }
              }
            },
            child: const Text('确认更改'), // 确认按钮
          ),
        ],
      ),
    );
  }

  void _confirmDeleteBatch(String batchId, List<BetRecord> bets) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text('确认删除批次'),
      content: Text('确定要删除这个批次的 ${bets.length} 条记录吗？'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () async {
            Navigator.pop(ctx);
            await DatabaseHelper.instance.deleteBetsByBatchId(batchId);
            _expandedBatches.remove(batchId);
            await Provider.of<BetProvider>(context, listen: false).loadBets();
            if (!mounted) return;
            ToastUtil.success(context, '已删除批次');
          },
          child: const Text('删除', style: TextStyle(color: Colors.white)),
        ),
      ],
    ));
  }

  void _showDatePicker() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('选择日期', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.today, color: AppColors.primary),
              title: const Text('今天'),
              trailing: _isSameDay(_selectedDate, DateTime.now()) && !_showAllDates
                  ? Icon(Icons.check, color: AppColors.primary)
                  : null,
              onTap: () {
                setState(() {
                  _selectedDate = DateTime.now();
                  _showAllDates = false;
                  _displayBatchCount = 10;
                  _expandedBatches.clear();
                });
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: Icon(Icons.calendar_view_day, color: AppColors.primary),
              title: const Text('昨天'),
              trailing: _isSameDay(_selectedDate, DateTime.now().subtract(const Duration(days: 1))) && !_showAllDates
                  ? Icon(Icons.check, color: AppColors.primary)
                  : null,
              onTap: () {
                setState(() {
                  _selectedDate = DateTime.now().subtract(const Duration(days: 1));
                  _showAllDates = false;
                  _displayBatchCount = 10;
                  _expandedBatches.clear();
                });
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: Icon(Icons.date_range, color: AppColors.primary),
              title: const Text('全部日期'),
              trailing: _showAllDates
                  ? Icon(Icons.check, color: AppColors.primary)
                  : null,
              onTap: () {
                setState(() {
                  _showAllDates = true;
                  _displayBatchCount = 10;
                  _expandedBatches.clear();
                });
                Navigator.pop(ctx);
              },
            ),
            const Divider(),
            // 显示最近7天的日期
            ...List.generate(7, (index) {
              final date = DateTime.now().subtract(Duration(days: index + 2));
              return ListTile(
                leading: Icon(Icons.calendar_today, size: 20, color: AppColors.textSecondary),
                title: Text(DateFormat('MM月dd日').format(date)),
                trailing: _isSameDay(_selectedDate, date) && !_showAllDates
                    ? Icon(Icons.check, color: AppColors.primary)
                    : null,
                onTap: () {
                  setState(() {
                    _selectedDate = date;
                    _showAllDates = false;
                    _displayBatchCount = 10;
                    _expandedBatches.clear();
                  });
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }
}
