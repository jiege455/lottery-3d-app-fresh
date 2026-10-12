import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/play_types.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/bet_record.dart';
import '../../../providers/bet_provider.dart';
import '../../../widgets/toast.dart';

class MultiplierManagePage extends StatefulWidget {
  final List<BetRecord> bets; // 传入该批次的所有投注记录
  final String batchId; // 批次ID

  const MultiplierManagePage({super.key, required this.bets, required this.batchId});

  @override
  State<MultiplierManagePage> createState() => _MultiplierManagePageState();
}

class _MultiplierManagePageState extends State<MultiplierManagePage> {
  // 内部维护的记录列表副本，导出成功后更新此列表以刷新UI，避免直接修改widget.bets
  late List<BetRecord> _displayBets;
  // 存储每条记录的本次导出倍数输入控制器，key为记录ID
  final Map<int, TextEditingController> _exportControllers = {};
  // 导出操作是否正在进行中，用于防止重复点击导致数据重复累加
  bool _isExporting = false;

  String _fmtMult(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    final s1 = value.toStringAsFixed(1);
    if (double.parse(s1) == value) return s1;
    return value.toStringAsFixed(2);
  }

  @override
  void initState() {
    super.initState();
    // 深拷贝传入的记录列表，创建本地独立副本
    _displayBets = List<BetRecord>.from(widget.bets);
    // 初始化每个控制器的默认值为该记录的剩余可用倍数
    for (final bet in _displayBets) {
      if (bet.id != null) {
        final remaining = bet.remainingMultiplier;
        _exportControllers[bet.id!] = TextEditingController(
          text: remaining > 0 ? remaining.toStringAsFixed(remaining == remaining.roundToDouble() ? 0 : 1) : '0',
        );
      }
    }
  }

  @override
  void dispose() {
    // 释放所有TextEditingController，防止内存泄漏
    for (final ctl in _exportControllers.values) {
      ctl.dispose();
    }
    super.dispose();
  }

  /// 获取某条记录的剩余可用倍数
  double _getRemaining(BetRecord bet) => bet.remainingMultiplier;

  /// 判断某条记录是否已完全导出（剩余倍数接近0）
  bool _isFullyExported(BetRecord bet) => bet.remainingMultiplier <= 0.001;

  /// 验证所有输入的导出倍数是否合法（空值视为不导出；非空值不能为负数，不能超过剩余倍数）
  bool _validateInputs() {
    for (final bet in _displayBets) {
      if (bet.id == null) continue;
      final ctl = _exportControllers[bet.id];
      if (ctl == null) continue;
      final text = ctl.text.trim();
      if (text.isEmpty) continue; // 输入框为空视为本次不导出该记录，跳过验证
      final value = double.tryParse(text);
      if (value == null || value < 0) {
        ToastUtil.warning(context, '号码 ${bet.number} 的导出倍数输入无效');
        return false;
      }
      if (value > _getRemaining(bet)) {
        ToastUtil.warning(context, '号码 ${bet.number} 的导出倍数不能超过剩余 ${_getRemaining(bet).toStringAsFixed(1)} 倍');
        return false;
      }
    }
    return true;
  }

  /// 构建导出文本内容（TXT格式）
  String _generateExportText(List<BetRecord> exportBets, Map<int, double> exportMultipliers) {
    final lines = <String>[];
    final now = DateTime.now();
    const lineLen = 80;
    final doubleLine = '═' * lineLen;
    final singleLine = '─' * lineLen;

    lines.addAll([
      doubleLine,
      '  福彩3D / 排列三  倍数导出',
      doubleLine,
      '',
      '  批次：${widget.batchId}',
      '  导出时间：${DateFormat('yyyy-MM-dd HH:mm:ss').format(now)}',
      '  导出记录数：${exportBets.length}',
      '',
      singleLine,
      '  ${_padLeft('序号', 6)} ${_padRight('号码', 16)} ${_padRight('玩法', 12)} ${_padLeft('总倍数', 8)} ${_padLeft('本次导出', 10)} ${_padLeft('剩余', 8)}',
      singleLine,
    ]);

    double totalExportAmount = 0; // 统计本次导出的总金额
    for (var i = 0; i < exportBets.length; i++) {
      final bet = exportBets[i];
      final exportMult = exportMultipliers[bet.id] ?? 0;
      final remaining = bet.multiplier - bet.exportedMultiplier - exportMult;
      final amount = exportMult * bet.baseAmount;
      totalExportAmount += amount;
      lines.add(
        '  ${_padLeft((i + 1).toString(), 6)} ${_padRight(bet.number, 16)} ${_padRight(bet.playTypeName, 12)} ${_padLeft(_fmtMult(bet.multiplier), 8)} ${_padLeft(_fmtMult(exportMult), 10)} ${_padLeft(_fmtMult(remaining), 8)}',
      );
    }

    lines.addAll([
      singleLine,
      '  合计：${exportBets.length} 条记录  本次导出金额：${totalExportAmount.toStringAsFixed(2)} 元',
      doubleLine,
    ]);
    return lines.join('\n');
  }

  /// 辅助方法：按显示宽度左填充空格，用于对齐文本
  String _padLeft(String text, int targetWidth) {
    int width = 0;
    for (final rune in text.runes) {
      if (_isWideChar(rune)) {
        width += 2;
      } else {
        width += 1;
      }
    }
    if (width >= targetWidth) return text;
    return ' ' * (targetWidth - width) + text;
  }

  /// 辅助方法：按显示宽度右填充空格，用于对齐文本
  String _padRight(String text, int targetWidth) {
    int width = 0;
    for (final rune in text.runes) {
      if (_isWideChar(rune)) {
        width += 2;
      } else {
        width += 1;
      }
    }
    if (width >= targetWidth) return text;
    return text + ' ' * (targetWidth - width);
  }

  /// 判断字符是否为中文字符（占两个英文字符宽度）
  bool _isWideChar(int rune) {
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3000 && rune <= 0x303F) ||
        (rune >= 0xFF00 && rune <= 0xFFEF) ||
        (rune >= 0xF900 && rune <= 0xFAFF) ||
        (rune >= 0x2E80 && rune <= 0x2EFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0xFE30 && rune <= 0xFE4F);
  }

  /// 执行导出操作：验证输入、生成文件、更新数据库、分享文件、刷新本地状态
  Future<void> _doExport() async {
    if (_isExporting) return; // 如果导出正在进行中，直接忽略本次点击，防止重复累加
    if (!_validateInputs()) return;

    setState(() => _isExporting = true); // 标记导出开始，禁用按钮

    // 收集本次实际要导出的记录（输入框非空且导出倍数 > 0 的才导出）
    final exportBets = <BetRecord>[];
    final exportMultipliers = <int, double>{};
    for (final bet in _displayBets) {
      if (bet.id == null) continue;
      final ctl = _exportControllers[bet.id];
      if (ctl == null) continue;
      final text = ctl.text.trim();
      if (text.isEmpty) continue; // 空输入视为不导出
      final value = double.tryParse(text) ?? 0;
      if (value > 0) {
        exportBets.add(bet);
        exportMultipliers[bet.id!] = value;
      }
    }

    if (exportBets.isEmpty) {
      setState(() => _isExporting = false);
      ToastUtil.warning(context, '请至少设置一条记录的导出倍数');
      return;
    }

    // 生成导出文本内容
    final exportText = _generateExportText(exportBets, exportMultipliers);

    try {
      // 先将导出文本写入临时文件
      final dir = await getTemporaryDirectory();
      final fileName = '倍数导出_${widget.batchId}_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.txt';
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(exportText);

      // 更新数据库：每条记录的已导出倍数累加本次导出值
      // 关键修复：使用 _displayBets 中当前对象的 exportedMultiplier 作为基准，
      // 因为 Provider 和本地列表可能持有不同的对象引用，避免使用过期数据
      final betProvider = Provider.of<BetProvider>(context, listen: false);
      for (final bet in exportBets) {
        if (bet.id == null) continue;
        final exportValue = exportMultipliers[bet.id]!;
        // 从本地 _displayBets 中找到最新状态的对象，确保累加基准是最新的
        final currentBet = _displayBets.firstWhere((b) => b.id == bet.id, orElse: () => bet);
        final newExported = currentBet.exportedMultiplier + exportValue;
        await betProvider.updateBetExportedMultiplier(bet.id!, newExported);
      }

      if (!mounted) return;

      // 调用系统分享组件分享文件
      await Share.shareXFiles([XFile(file.path, mimeType: 'text/plain')], text: '倍数导出');

      if (!mounted) return;

      // 导出成功后，更新本地状态，刷新页面显示最新的已导出和剩余倍数
      setState(() {
        for (var i = 0; i < _displayBets.length; i++) {
          final bet = _displayBets[i];
          if (bet.id == null) continue;
          final exportValue = exportMultipliers[bet.id];
          if (exportValue != null && exportValue > 0) {
            // 用 copyWith 创建新对象替换列表中的旧对象，触发UI重建
            _displayBets[i] = bet.copyWith(
              exportedMultiplier: bet.exportedMultiplier + exportValue,
            );
          }
        }
      });
      // 在 setState 外部安全地更新每个控制器的显示值为最新剩余倍数
      for (final bet in _displayBets) {
        if (bet.id == null) continue;
        final ctl = _exportControllers[bet.id];
        if (ctl == null) continue;
        final remaining = bet.remainingMultiplier;
        ctl.text = remaining > 0 ? remaining.toStringAsFixed(remaining == remaining.roundToDouble() ? 0 : 1) : '0';
      }

      ToastUtil.success(context, '成功导出 ${exportBets.length} 条记录');
    } catch (e) {
      if (mounted) {
        ToastUtil.error(context, '导出失败: $e');
      }
    } finally {
      // 无论成功或失败，都解除导出锁定，恢复按钮可点击状态
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalRecords = _displayBets.length;
    final totalMultiplier = _displayBets.fold<double>(0, (sum, b) => sum + b.multiplier);
    final totalRemaining = _displayBets.fold<double>(0, (sum, b) => sum + b.remainingMultiplier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('倍数管理 / 导出'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          // 顶部统计卡片：显示该批次的总记录数、总倍数、剩余倍数汇总
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withAlpha(26),
              borderRadius: BorderRadius.circular(AppStyles.radiusSm),
              border: Border.all(color: AppColors.primary.withAlpha(50)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem('总记录', '$totalRecords 条'),
                _buildStatItem('总倍数', _fmtMult(totalMultiplier)),
                _buildStatItem('剩余倍数', _fmtMult(totalRemaining)),
              ],
            ),
          ),
          // 列表头部说明行
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(flex: 3, child: Text('号码 / 玩法', style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 2, child: Text('总倍数', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 2, child: Text('已导出', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 2, child: Text('剩余', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                Expanded(flex: 3, child: Text('本次导出', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
              ],
            ),
          ),
          const Divider(height: 1),
          // 主列表：展示每条记录的详细信息
          Expanded(
            child: ListView.builder(
              itemCount: _displayBets.length,
              itemBuilder: (context, index) {
                final bet = _displayBets[index];
                final remaining = _getRemaining(bet);
                final isFullyExported = _isFullyExported(bet); // 使用带浮点容差的判断方法
                final ctl = bet.id != null ? _exportControllers[bet.id] : null;

                // 根据玩法类型获取对应颜色
                Color playColor = AppColors.primary;
                final pt = PlayTypes.all.firstWhere((p) => p.code == bet.playType, orElse: () => PlayTypes.all.first);
                final colorKey = PlayTypes.categoryColorKey[pt.category] ?? 'basic';
                playColor = AppColors.playTypeColors[colorKey] ?? AppColors.primary;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: AppColors.border.withAlpha(80))),
                    color: isFullyExported ? Colors.grey.withAlpha(20) : null, // 已完全导出的记录背景变浅灰
                  ),
                  child: Row(
                    children: [
                      // 号码和玩法信息列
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
                                color: isFullyExported ? AppColors.textSecondary : AppColors.textPrimary,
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
                      // 总倍数列
                      Expanded(
                        flex: 2,
                        child: Text(
                          _fmtMult(bet.multiplier),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                        ),
                      ),
                      // 已导出倍数列
                      Expanded(
                        flex: 2,
                        child: Text(
                          bet.exportedMultiplier.toStringAsFixed(1),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppColors.danger),
                        ),
                      ),
                      // 剩余倍数列
                      Expanded(
                        flex: 2,
                        child: Text(
                          remaining.toStringAsFixed(1),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: remaining > 0.001 ? AppColors.success : AppColors.textSecondary,
                          ),
                        ),
                      ),
                      // 本次导出倍数输入框列
                      Expanded(
                        flex: 3,
                        child: ctl != null && !isFullyExported
                            ? SizedBox(
                                height: 36,
                                child: TextField(
                                  controller: ctl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                  decoration: InputDecoration(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                    isDense: true,
                                    hintText: '倍数',
                                    hintStyle: TextStyle(fontSize: 12, color: AppColors.textLight),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(6),
                                      borderSide: BorderSide(color: AppColors.border),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(6),
                                      borderSide: BorderSide(color: AppColors.border),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(6),
                                      borderSide: BorderSide(color: AppColors.primary),
                                    ),
                                  ),
                                ),
                              )
                            : const Center(
                                child: Text('—', style: TextStyle(color: AppColors.textSecondary)),
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          // 底部操作栏：确认导出按钮
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 8, offset: const Offset(0, -2))],
            ),
            child: SafeArea(
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isExporting ? null : _doExport, // 导出过程中禁用按钮，防止重复点击
                  icon: _isExporting
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.upload_file, size: 20),
                  label: Text(_isExporting ? '导出中...' : '确认导出', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.primary.withAlpha(150),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建顶部统计卡片中的小统计项
  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primary)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }
}
