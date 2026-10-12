import 'package:flutter/material.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/batch_parser.dart';
import '../../core/constants/play_types.dart';
import '../../services/check_service.dart';
import '../../providers/custom_parse_rule_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/bet_provider.dart';
import '../../models/bet_record.dart';
import '../../widgets/toast.dart';
import 'package:provider/provider.dart';

class OcrPreviewPage extends StatefulWidget {
  final String recognizedText;
  final String? imagePath;

  const OcrPreviewPage({super.key, required this.recognizedText, this.imagePath});

  @override
  State<OcrPreviewPage> createState() => _OcrPreviewPageState();
}

class _OcrPreviewPageState extends State<OcrPreviewPage> {
  late TextEditingController _textController;
  List<ParsedItem> _parsedItems = [];
  bool _isParsing = false;

  String _fmtMult(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    final s1 = v.toStringAsFixed(1);
    if (double.parse(s1) == v) return s1;
    return v.toStringAsFixed(2);
  }

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.recognizedText);
    _parseText();
  }

  void _removeItem(int index) {
    final item = _parsedItems[index];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除本条'),
        content: Text('确定删除 "${item.number}" (${item.playTypeName}) 吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _parsedItems.removeAt(index);
              });
              _rebuildTextFromItems();
            },
            child: const Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _rebuildTextFromItems() {
    final sb = StringBuffer();
    for (final item in _parsedItems) {
      if (sb.isNotEmpty) sb.write('\\n');
      sb.write(item.number);
      if (item.playTypeName.isNotEmpty) {
        sb.write(' ');
        sb.write(item.playTypeName);
      }
      if (item.multiplier != 1.0) {
        sb.write('x');
        sb.write(_fmtMult(item.multiplier));
      }
    }
    _textController.text = sb.toString();
  }

  /// 构建所有玩法的本金表（playTypeCode → 本金2或10）
  Map<String, double> _getBaseAmountMap() {
    final map = <String, double>{};
    for (final pt in PlayTypes.all) {
      map[pt.code] = pt.baseAmount;
    }
    return map;
  }

  void _parseText() {
    setState(() => _isParsing = true);

    final text = _textController.text;
    final customRules = context.read<CustomParseRuleProvider>().rules;

    // 同步赔率数据到BatchParser，用于赔率换算
    BatchParser.setOddsMap(
      oddsMap: CheckService.oddsMap,
      baseAmountMap: _getBaseAmountMap(),
      singleOddsPerYuan: 925.0,
    );

    final items = BatchParser.parse(
      text,
      defaultMultiplier: 1.0,
      customRules: customRules,
    );

    final settings = context.read<SettingsProvider>();
    final perBetAmount = settings.defaultMultiplier;

    for (final item in items) {
      item.baseAmount = settings.getPlayTypeAmount(item.playType);
      if (!item.isMultiplierCustomized) {
        item.multiplier = item.baseAmount > 0 ? perBetAmount / item.baseAmount : 1.0;
      }
    }

    setState(() {
      _parsedItems = items;
      _isParsing = false;
    });
  }

  void _copyToClipboard() {
    final text = _textController.text;
    Clipboard.setData(ClipboardData(text: text));
    ToastUtil.success(context, '已复制到剪贴板');
  }

  void _importToEntry() {
    if (_parsedItems.isEmpty) {
      ToastUtil.warning(context, '没有可导入的内容');
      return;
    }
    _showPlayTypeSelector();
  }

  void _showPlayTypeSelector() {
    final allTypes = PlayTypes.all;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('选择导入玩法', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('${_parsedItems.length}条记录，当前自动识别玩法', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.auto_awesome, size: 16),
                    label: const Text('保持自动识别'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _doImport(null);
                    },
                  ),
                  ...allTypes.map((pt) => ActionChip(
                    avatar: Icon(Icons.play_arrow, size: 14, color: pt.color),
                    label: Text(pt.name, style: TextStyle(fontSize: 12, color: pt.color)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _doImport(pt.code);
                    },
                  )),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  void _doImport(String? forcePlayType) async {
    if (forcePlayType != null) {
      final config = PlayTypes.getByCode(forcePlayType);
      if (config != null) {
        setState(() {
          for (final item in _parsedItems) {
            item.playType = config.code;
            item.playTypeName = config.name;
            item.color = config.color;
            item.baseAmount = config.baseAmount;
          }
        });
      }
    }
    _rebuildTextFromItems();
    // Directly add to bet provider
    final betProvider = context.read<BetProvider>();
    final batchId = DateTime.now().millisecondsSinceEpoch.toString();
    final bets = _parsedItems.map((item) => BetRecord(
      number: item.number,
      playType: item.playType,
      playTypeName: item.playTypeName,
      multiplier: item.multiplier,
      baseAmount: item.baseAmount,
      lotteryType: item.lotteryType,
      batchId: batchId,
    )).toList();
    await betProvider.addBetsBatch(bets);
    if (!mounted) return;
    ToastUtil.success(context, '已导入 ${bets.length} 条记录');
    Navigator.pop(context, true);
  }

  double get _totalAmount {
    double total = 0;
    for (final item in _parsedItems) {
      total += item.multiplier * item.baseAmount;
    }
    return total;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 600;
    return Scaffold(
      appBar: AppBar(
        title: const Text('识别结果'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: _buildImageSection()),
                        const VerticalDivider(width: 1),
                        Expanded(
                          flex: 3,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildEditableTextSection(),
                                const SizedBox(height: 12),
                                _buildParsedPreviewSection(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildImageSection(),
                          const SizedBox(height: 12),
                          _buildEditableTextSection(),
                          const SizedBox(height: 12),
                          _buildParsedPreviewSection(),
                        ],
                      ),
                    ),
            ),
            _buildBottomActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    if (widget.imagePath == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppStyles.radiusSm),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)],
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('原图', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: InteractiveViewer(
              maxScale: 4.0,
              child: Image.file(
                File(widget.imagePath!),
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 48),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditableTextSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppStyles.radiusSm),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('识别文本（可编辑）', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              TextButton.icon(
                onPressed: _parseText,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('重新解析', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _textController,
            maxLines: 8,
            minLines: 4,
            decoration: InputDecoration(
              hintText: '识别到的文本...',
              hintStyle: TextStyle(fontSize: 13, color: AppColors.textLight),
              filled: true,
              fillColor: AppColors.primaryLight.withAlpha(51),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppStyles.radiusXs),
                borderSide: BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppStyles.radiusXs),
                borderSide: BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppStyles.radiusXs),
                borderSide: BorderSide(color: AppColors.primary),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
            style: const TextStyle(fontSize: 13, height: 1.5),
            onChanged: (_) => _parseText(),
          ),
        ],
      ),
    );
  }

  Widget _buildParsedPreviewSection() {
    if (_isParsing) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_parsedItems.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(AppStyles.radiusSm),
        ),
        child: Column(
          children: [
            Icon(Icons.info_outline, size: 32, color: AppColors.textLight),
            const SizedBox(height: 8),
            Text('未解析到投注记录', style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text('请检查识别文本是否正确', style: TextStyle(fontSize: 12, color: AppColors.textLight)),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppStyles.radiusSm),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('解析预览 (${_parsedItems.length}条)', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text('合计: ${_totalAmount.toStringAsFixed(2)}元', style: TextStyle(fontSize: 13, color: AppColors.danger, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 4),
          Text('点击号码可删除', style: TextStyle(fontSize: 11, color: AppColors.textLight)),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const minItemWidth = 90.0;
              const spacing = 4.0;
              final crossCount = (constraints.maxWidth / minItemWidth).floor().clamp(2, 6);
              final itemWidth = (constraints.maxWidth - (crossCount - 1) * spacing) / crossCount;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: _parsedItems.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  return Container(
                    width: itemWidth,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withAlpha(77),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppColors.border.withAlpha(77)),
                    ),
                    child: GestureDetector(
                      onTap: () => _removeItem(index),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${index + 1}', style: const TextStyle(fontSize: 8, color: AppColors.textLight, fontWeight: FontWeight.w500)),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              item.number,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFamily: 'monospace'),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Text(item.playTypeName, style: TextStyle(fontSize: 7, color: item.color, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4, offset: const Offset(0, -2))],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _copyToClipboard,
                icon: const Icon(Icons.copy, size: 18),
                label: const Text('复制文本', style: TextStyle(fontSize: 14)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _parsedItems.isNotEmpty ? _importToEntry : null,
                icon: const Icon(Icons.input, size: 18),
                label: const Text('导入录入', style: TextStyle(fontSize: 14)),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
