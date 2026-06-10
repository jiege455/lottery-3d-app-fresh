import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/play_types.dart';
import '../../core/theme/app_theme.dart';
import '../../models/bet_record.dart';
import '../../providers/bet_provider.dart';
import '../../widgets/toast.dart';

/// 倍数总览页面：跨批次显示所有号码的倍数状态，支持筛选、排序、批量勾选和导出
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
  // 统一设置导出倍数的输入控制器
  final _batchExportCtrl = TextEditingController();
  // 当前排序方式：true=从高到低，false=从低到高
  bool _sortDesc = true;
  // 是否只显示有剩余倍数的记录
  bool _onlyRemaining = false;
  // 导出操作是否正在进行中
  bool _isExporting = false;
  // 用户自定义的导出倍数（key=记录ID，value=自定义导出倍数），未设置则默认导出全部剩余
  final Map<int, double> _customExportMultipliers = {};

  @override
  void initState() {
    super.initState();
    // 延迟到下一帧从Provider加载数据，确保context可用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    // 释放所有TextEditingController，防止内存泄漏
    _minCtrl.dispose();
    _maxCtrl.dispose();
    _batchExportCtrl.dispose();
    super.dispose();
  }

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

    // 如果开启"只显示有剩余"，过滤掉剩余倍数为0的记录
    if (_onlyRemaining) {
      list = list.where((b) => b.remainingMultiplier > 0.001).toList();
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
    setState(() => _onlyRemaining = false);
    _applyFilterAndSort();
  }

  /// 判断某条记录是否已完全导出（剩余倍数接近0）
  bool _isFullyExported(BetRecord bet) => bet.remainingMultiplier <= 0.001;

  /// 构建导出文本内容（出票格式：每行多条横向排列）
  String _buildExportText(List<BetRecord> exportBets, Map<int, double> exportMultipliers, int perLine) {
    final lines = <String>[];
    final sb = StringBuffer();
    for (var i = 0; i < exportBets.length; i++) {
      final bet = exportBets[i];
      final mult = exportMultipliers[bet.id] ?? 0;
      // 每条记录格式：号码 玩法 X倍
      sb.write('${bet.number} ${bet.playTypeName} ${mult.toStringAsFixed(0)}倍');
      // 每条之间用4个空格分隔
      if ((i + 1) % perLine == 0 || i == exportBets.length - 1) {
        lines.add(sb.toString());
        sb.clear();
      } else {
        sb.write('    ');
      }
    }
    return lines.join('\n');
  }

  /// 构建CSV格式导出内容
  String _buildExportCsv(List<BetRecord> exportBets, Map<int, double> exportMultipliers) {
    final lines = <String>['号码,玩法,导出倍数'];
    for (final bet in exportBets) {
      final mult = exportMultipliers[bet.id] ?? 0;
      lines.add('${bet.number},${bet.playTypeName},${mult.toStringAsFixed(1)}');
    }
    return lines.join('\n');
  }

  /// 显示导出选项底部弹窗（复制、TXT、CSV）
  void _showExportOptions() {
    if (_selectedIds.isEmpty) {
      ToastUtil.warning(context, '请至少勾选一条记录');
      return;
    }

    // 收集勾选记录及其导出倍数
    // 优先使用用户通过"统一设置倍数"设置的自定义值（限制不超过剩余倍数），未设置则默认导出全部剩余倍数
    final exportBets = <BetRecord>[];
    final exportMultipliers = <int, double>{};
    for (final bet in _filteredBets) {
      if (bet.id == null) continue;
      if (!_selectedIds.contains(bet.id)) continue;
      exportBets.add(bet);
      final custom = _customExportMultipliers[bet.id];
      if (custom != null) {
        // 自定义导出倍数不能超过该记录的剩余可用倍数，确保导出文本和实际扣减一致
        exportMultipliers[bet.id!] = custom.clamp(0, bet.remainingMultiplier);
      } else {
        exportMultipliers[bet.id!] = bet.remainingMultiplier;
      }
    }

    if (exportBets.isEmpty) {
      ToastUtil.warning(context, '勾选的记录中没有可导出的');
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
                const Text('选择导出方式', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.content_copy, color: AppColors.primary),
                  title: const Text('复制到剪贴板'),
                  subtitle: const Text('每行3条，直接复制粘贴'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _doExport(exportBets, exportMultipliers, ExportMode.copy, perLine: 3);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.text_snippet, color: AppColors.primary),
                  title: const Text('导出 TXT 文件'),
                  subtitle: const Text('可选择每行排几条'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showTxtExportDialog(exportBets, exportMultipliers);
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

  /// 显示TXT导出选项对话框（选择每行排几条）
  void _showTxtExportDialog(List<BetRecord> exportBets, Map<int, double> exportMultipliers) {
    int selectedPerLine = 3;
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx2, setDlgState) {
            return AlertDialog(
              title: const Text('TXT导出设置'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('每行排几条记录？'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [3, 4, 5].map((n) {
                      return ChoiceChip(
                        label: Text('$n 条'),
                        selected: selectedPerLine == n,
                        onSelected: (_) => setDlgState(() => selectedPerLine = n),
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx2), child: const Text('取消')),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx2);
                    _doExport(exportBets, exportMultipliers, ExportMode.txt, perLine: selectedPerLine);
                  },
                  child: const Text('确认导出'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// 执行导出操作
  Future<void> _doExport(List<BetRecord> exportBets, Map<int, double> exportMultipliers, ExportMode mode, {int perLine = 3}) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      late final String content;
      late final String fileName;
      late final String mimeType;

      switch (mode) {
        case ExportMode.copy:
        case ExportMode.txt:
          content = _buildExportText(exportBets, exportMultipliers, perLine);
          fileName = '倍数导出_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.txt';
          mimeType = 'text/plain';
          break;
        case ExportMode.csv:
          content = _buildExportCsv(exportBets, exportMultipliers);
          fileName = '倍数导出_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv';
          mimeType = 'text/csv';
          break;
      }

      // 复制到剪贴板模式：直接复制文本，然后更新数据库
      if (mode == ExportMode.copy) {
        await Clipboard.setData(ClipboardData(text: content));
        // 更新数据库：每条记录的已导出倍数累加本次导出值
        await _updateExportedMultipliers(exportBets, exportMultipliers);
        if (mounted) {
          ToastUtil.success(context, '已复制到剪贴板');
          _clearExportState();
        }
        setState(() => _isExporting = false);
        return;
      }

      // 文件导出模式：先写入临时文件
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(content);

      // 调用系统分享组件分享文件
      await Share.shareXFiles([XFile(file.path, mimeType: mimeType)], text: '倍数导出');

      // 分享完成后更新数据库已导出倍数
      await _updateExportedMultipliers(exportBets, exportMultipliers);
      if (mounted) {
        ToastUtil.success(context, '导出成功');
        _clearExportState();
      }
    } catch (e) {
      if (mounted) ToastUtil.error(context, '导出失败: $e');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  /// 显示统一设置导出倍数的底部弹窗
  void _showBatchExportDialog() {
    if (_selectedIds.isEmpty) {
      ToastUtil.warning(context, '请至少勾选一条记录');
      return;
    }
    _batchExportCtrl.clear();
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
                  const Text('统一设置导出倍数', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('已勾选 ${_selectedIds.length} 条记录', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _batchExportCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      hintText: '输入统一导出倍数（默认导出全部剩余）',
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
                        _applyBatchExport();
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

  /// 应用统一导出倍数到所有勾选记录，写入 _customExportMultipliers
  void _applyBatchExport() {
    final valueText = _batchExportCtrl.text.trim();
    if (valueText.isEmpty) {
      ToastUtil.warning(context, '请输入倍数');
      return;
    }
    final value = double.tryParse(valueText);
    if (value == null || value <= 0) {
      ToastUtil.warning(context, '请输入有效的正数倍数');
      return;
    }
    setState(() {
      for (final id in _selectedIds) {
        _customExportMultipliers[id] = value;
      }
    });
    ToastUtil.success(context, '已设置 ${_selectedIds.length} 条记录统一导出 $valueText 倍');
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
      // 本次实际导出值不能超过当前剩余倍数
      final actualExport = exportValue.clamp(0, currentBet.remainingMultiplier);
      if (actualExport > 0.001) {
        final newExported = currentBet.exportedMultiplier + actualExport;
        await betProvider.updateBetExportedMultiplier(bet.id!, newExported);
      }
    }
    _loadData(); // 刷新页面数据以反映最新状态
  }

  /// 清空导出相关状态（勾选、自定义倍数）
  void _clearExportState() {
    setState(() {
      _selectedIds.clear();
      _customExportMultipliers.clear();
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
          // 顶部操作按钮：全选/取消全选
          TextButton(
            onPressed: () {
              setState(() {
                final selectable = _filteredBets.where((b) => !_isFullyExported(b) && b.id != null).toList();
                if (_selectedIds.length == selectable.length) {
                  _selectedIds.clear();
                } else {
                  _selectedIds.addAll(selectable.map((b) => b.id!).toSet());
                }
              });
            },
            child: Text(
              _selectedIds.length == _filteredBets.where((b) => !_isFullyExported(b) && b.id != null).length ? '取消全选' : '全选',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: Column(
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
                // 快捷筛选按钮行
                Row(
                  children: [
                    _buildQuickChip('高倍数(>10)', _filterHigh),
                    const SizedBox(width: 8),
                    _buildQuickChip('低倍数(≤5)', _filterLow),
                    const SizedBox(width: 8),
                    _buildQuickChip('清除筛选', _clearFilter),
                  ],
                ),
                const SizedBox(height: 10),
                // 自定义范围输入行
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _minCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: '最小剩余倍数',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                          hintText: '最大剩余倍数',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        onChanged: (_) => _applyFilterAndSort(),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                // 只显示有剩余的开关
                Row(
                  children: [
                    Checkbox(
                      value: _onlyRemaining,
                      onChanged: (v) {
                        setState(() => _onlyRemaining = v ?? false);
                        _applyFilterAndSort();
                      },
                    ),
                    const Text('只显示有剩余倍数的', style: TextStyle(fontSize: 12)),
                    const Spacer(),
                    Text('共 ${_filteredBets.length} 条', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ],
            ),
          ),
          // 列表头部
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.grey.withAlpha(20),
            child: Row(
              children: [
                const SizedBox(width: 40), // 勾选框占位
                Expanded(flex: 3, child: Text('号码 / 玩法', style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 2, child: Text('总倍数', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 2, child: Text('已导出', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 2, child: Text('剩余', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 2, child: Text('批次', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
              ],
            ),
          ),
          const Divider(height: 1),
          // 主列表
          Expanded(
            child: _filteredBets.isEmpty
                ? const Center(child: Text('没有符合条件的记录', style: TextStyle(color: AppColors.textSecondary)))
                : ListView.builder(
                    itemCount: _filteredBets.length,
                    itemBuilder: (context, index) {
                      final bet = _filteredBets[index];
                      final isSelected = bet.id != null && _selectedIds.contains(bet.id);
                      final fullyExported = _isFullyExported(bet);
                      final remaining = bet.remainingMultiplier;

                      // 根据玩法类型获取对应颜色
                      Color playColor = AppColors.primary;
                      final pt = PlayTypes.all.firstWhere((p) => p.code == bet.playType, orElse: () => PlayTypes.all.first);
                      final colorKey = PlayTypes.categoryColorKey[pt.category] ?? 'basic';
                      playColor = AppColors.playTypeColors[colorKey] ?? AppColors.primary;

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: AppColors.border.withAlpha(60))),
                          color: fullyExported ? Colors.grey.withAlpha(15) : (isSelected ? AppColors.primary.withAlpha(20) : null),
                        ),
                        child: Row(
                          children: [
                            // 勾选框
                            SizedBox(
                              width: 40,
                              child: Checkbox(
                                value: isSelected,
                                onChanged: fullyExported || bet.id == null
                                    ? null // 已完全导出或ID为空的记录不可勾选
                                    : (v) {
                                        setState(() {
                                          if (v == true) {
                                            _selectedIds.add(bet.id!);
                                          } else {
                                            _selectedIds.remove(bet.id);
                                            // 取消勾选时同时清除该记录的自定义导出倍数，避免残留
                                            _customExportMultipliers.remove(bet.id);
                                          }
                                        });
                                      },
                              ),
                            ),
                            // 号码和玩法
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    bet.number,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: fullyExported ? AppColors.textSecondary : AppColors.textPrimary,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: playColor.withAlpha(26),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      bet.playTypeName,
                                      style: TextStyle(fontSize: 10, color: playColor, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // 总倍数
                            Expanded(
                              flex: 2,
                              child: Text(
                                bet.multiplier.toStringAsFixed(1),
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: fullyExported ? AppColors.textSecondary : AppColors.textPrimary),
                              ),
                            ),
                            // 已导出
                            Expanded(
                              flex: 2,
                              child: Text(
                                bet.exportedMultiplier.toStringAsFixed(1),
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: AppColors.danger),
                              ),
                            ),
                            // 剩余
                            Expanded(
                              flex: 2,
                              child: Text(
                                remaining.toStringAsFixed(1),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: fullyExported ? AppColors.textSecondary : AppColors.success,
                                ),
                              ),
                            ),
                            // 批次
                            Expanded(
                              flex: 2,
                              child: Text(
                                bet.batchId.length > 6 ? '${bet.batchId.substring(0, 6)}...' : bet.batchId,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                              ),
                            ),
                          ],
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
                  // 统一设置导出倍数按钮
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _selectedIds.isEmpty ? null : _showBatchExportDialog,
                      icon: const Icon(Icons.edit, size: 18),
                      label: const Text('统一设置倍数'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // 导出按钮
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isExporting || _selectedIds.isEmpty ? null : _showExportOptions,
                      icon: _isExporting
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.upload_file, size: 18),
                      label: Text(_isExporting ? '导出中...' : '导出(${_selectedIds.length})'),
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

  /// 构建快捷筛选Chip按钮
  Widget _buildQuickChip(String label, VoidCallback onTap) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
      backgroundColor: AppColors.primary.withAlpha(20),
      side: BorderSide.none,
    );
  }
}

/// 导出模式枚举：复制到剪贴板、TXT文件、CSV文件
enum ExportMode { copy, txt, csv }
