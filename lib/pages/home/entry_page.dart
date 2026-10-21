import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../../core/theme/app_theme.dart';
import '../../core/utils/batch_parser.dart';
import '../../core/utils/play_type_expander.dart';
import '../../models/bet_record.dart';
import '../../providers/bet_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/custom_parse_rule_provider.dart';
import 'widgets/play_type_chips.dart';
import 'widgets/rule_hint_box.dart';
import 'widgets/batch_input.dart';
import 'widgets/preview_list.dart';
import 'widgets/bet_history_list.dart';
import '../../widgets/toast.dart';
import '../../core/constants/play_types.dart';
import '../../services/check_service.dart';
import '../custom_rule/custom_rule_manage_page.dart';
import '../../services/ai/ai_recognize_coordinator.dart';
import '../../services/ai/ai_recognize_models.dart';
import '../../providers/ai_config_provider.dart';
import '../manage/widgets/ai_settings_page.dart';

class EntryPage extends StatefulWidget {
  const EntryPage({super.key});

  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  String _selectedPlayType = 'auto';
  TextEditingController _inputController = TextEditingController();
  TextEditingController _multiplierController = TextEditingController(text: '2');
  List<ParsedItem> _parsedItems = [];
  Timer? _debounce;
  bool _saveToBoth = false;
  bool _saveSingleGroupBoth = false;
  bool _syncedMultiplier = false;
  final AiRecognizeCoordinator _aiCoordinator = AiRecognizeCoordinator();

  @override
  void initState() {
    super.initState();
    _multiplierController.addListener(_onMultiplierChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _initData();
    });
  }

  void _initData() {
    try {
      Provider.of<SettingsProvider>(context, listen: false).loadSettings();
      Provider.of<CustomParseRuleProvider>(context, listen: false).loadRules();
    } catch (e) {
      print('EntryPage._initData error: $e');
    }
  }

  void _onMultiplierChanged() {
    if (!mounted) return;
    final amount = double.tryParse(_multiplierController.text);
    if (amount != null && amount > 0) {
      try {
        final settings = Provider.of<SettingsProvider>(context, listen: false);
        settings.updateMultiplier(amount);
        setState(() {
          if (_parsedItems.isNotEmpty) {
            for (final item in _parsedItems) {
              if (!item.isMultiplierCustomized) {
                item.baseAmount = settings.getPlayTypeAmount(item.playType);
                item.multiplier = item.baseAmount > 0 ? amount / item.baseAmount : 1.0;
              }
            }
          }
        });
      } catch (_) {}
    }
  }

  /// 构建所有玩法的本金表（playTypeCode → 本金2或10）
  Map<String, double> _getBaseAmountMap() {
    final map = <String, double>{};
    for (final pt in PlayTypes.all) {
      map[pt.code] = pt.baseAmount;
    }
    return map;
  }

  void _onInputChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final perBetAmount = double.tryParse(_multiplierController.text) ?? 2.0;
      final customRules = Provider.of<CustomParseRuleProvider>(context, listen: false).rules;
      // 同步赔率数据到BatchParser，用于赔率换算
      BatchParser.setOddsMap(
        oddsMap: CheckService.oddsMap,
        baseAmountMap: _getBaseAmountMap(),
        singleOddsPerYuan: 925.0,
      );
      setState(() {
        _parsedItems = BatchParser.parse(value, forcePlayType: _selectedPlayType == 'auto' ? null : _selectedPlayType, defaultMultiplier: 1.0, customRules: customRules);
        for (final item in _parsedItems) {
          item.baseAmount = settings.getPlayTypeAmount(item.playType);
          if (!item.isMultiplierCustomized && (item.multiplier - 1.0).abs() < 0.001) {
            item.multiplier = item.baseAmount > 0 ? perBetAmount / item.baseAmount : 1.0;
          } else if (!item.isMultiplierCustomized) {
            item.isMultiplierCustomized = true;
          }
        }
        // 自动转直选（在金额计算完成后）
        if (settings.autoConvertToSingle) {
          final singleBaseAmount = settings.getPlayTypeAmount('single');
          _parsedItems = PlayTypeExpander.convertItems(_parsedItems, singleBaseAmount: singleBaseAmount);
        }
      });
      // AI兜底：规则解析结果为空且已配置AI时自动触发
      if (_parsedItems.isEmpty && value.trim().isNotEmpty) {
        _tryAutoFallback(value);
      }
    });
  }

  Future<void> _tryAutoFallback(String input) async {
    try {
      final aiConfig = Provider.of<AiConfigProvider>(context, listen: false);
      if (!aiConfig.isEnabled || !aiConfig.hasApiKey || _aiCoordinator.isProcessing) return;

      final settings = Provider.of<SettingsProvider>(context, listen: false);
      final result = await _aiCoordinator.recognize(
        input: input,
        apiKey: aiConfig.apiKeyForRequest!,
        trigger: AiTriggerType.autoFallback,
        model: aiConfig.model,
        forcePlayType: _selectedPlayType == 'auto' ? null : _selectedPlayType,
        timeoutSeconds: aiConfig.timeoutSeconds,
        lotteryType: settings.defaultLotteryType,
      );

      if (!mounted || result.isEmpty) return;

      final perBetAmount = double.tryParse(_multiplierController.text) ?? 2.0;
      setState(() {
        _parsedItems = result;
        for (final item in _parsedItems) {
          item.baseAmount = settings.getPlayTypeAmount(item.playType);
          if (!item.isMultiplierCustomized && (item.multiplier - 1.0).abs() < 0.001) {
            item.multiplier = item.baseAmount > 0 ? perBetAmount / item.baseAmount : 1.0;
          }
        }
        if (settings.autoConvertToSingle) {
          final singleBaseAmount = settings.getPlayTypeAmount('single');
          _parsedItems = PlayTypeExpander.convertItems(_parsedItems, singleBaseAmount: singleBaseAmount);
        }
      });
    } catch (e) {
      print('AI auto fallback error: $e');
    }
  }

  Future<void> _onAiRecognize() async {
    final input = _inputController.text.trim();
    if (input.isEmpty) return;

    final aiConfig = Provider.of<AiConfigProvider>(context, listen: false);
    if (!aiConfig.hasApiKey) {
      showDialog(context: context, builder: (ctx) => AlertDialog(
        title: const Text('需要配置AI'),
        content: const Text('请先配置DeepSeek API Key后才能使用AI识别功能'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => const AiSettingsPage())); },
            child: const Text('去设置'),
          ),
        ],
      ));
      return;
    }
    if (!aiConfig.isEnabled) {
      ToastUtil.warning(context, 'AI识别未启用，请在管理页设置中开启');
      return;
    }
    if (_aiCoordinator.isProcessing) return;

    setState(() {});

    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final result = await _aiCoordinator.recognize(
      input: input,
      apiKey: aiConfig.apiKeyForRequest!,
      trigger: AiTriggerType.manual,
      model: aiConfig.model,
      forcePlayType: _selectedPlayType == 'auto' ? null : _selectedPlayType,
      timeoutSeconds: aiConfig.timeoutSeconds,
      lotteryType: settings.defaultLotteryType,
    );

    if (!mounted) return;

    if (result.isEmpty) {
      setState(() {});
      if (_aiCoordinator.lastErrorMsg != null) {
        ToastUtil.warning(context, _aiCoordinator.lastErrorMsg!);
      }
      return;
    }

    final perBetAmount = double.tryParse(_multiplierController.text) ?? 2.0;
    setState(() {
      _parsedItems = result;
      for (final item in _parsedItems) {
        item.baseAmount = settings.getPlayTypeAmount(item.playType);
        if (!item.isMultiplierCustomized && (item.multiplier - 1.0).abs() < 0.001) {
          item.multiplier = item.baseAmount > 0 ? perBetAmount / item.baseAmount : 1.0;
        }
      }
      if (settings.autoConvertToSingle) {
        final singleBaseAmount = settings.getPlayTypeAmount('single');
        _parsedItems = PlayTypeExpander.convertItems(_parsedItems, singleBaseAmount: singleBaseAmount);
      }
    });
    ToastUtil.success(context, 'AI识别成功，识别到${result.length}条');
    if (_aiCoordinator.lastFilterInfo != null) {
      ToastUtil.warning(context, _aiCoordinator.lastFilterInfo!);
    }
  }

  /// 长按AI识别：跳过L1本地规则与L2用户习惯层，强制走L3 AI重新识别
  /// （成功后覆盖旧习惯映射；与点按的差异仅：recognizeForceAi入口、manualForce
  /// 触发日志、busy检查通过后的强制告知Toast）
  Future<void> _onAiForceRecognize() async {
    final input = _inputController.text.trim();
    if (input.isEmpty) return;

    final aiConfig = Provider.of<AiConfigProvider>(context, listen: false);
    if (!aiConfig.hasApiKey) {
      showDialog(context: context, builder: (ctx) => AlertDialog(
        title: const Text('需要配置AI'),
        content: const Text('请先配置DeepSeek API Key后才能使用AI识别功能'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => const AiSettingsPage())); },
            child: const Text('去设置'),
          ),
        ],
      ));
      return;
    }
    if (!aiConfig.isEnabled) {
      ToastUtil.warning(context, 'AI识别未启用，请在管理页设置中开启');
      return;
    }
    if (_aiCoordinator.isProcessing) return;

    ToastUtil.warning(context, '已强制AI识别，忽略用户习惯');

    setState(() {});

    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final result = await _aiCoordinator.recognizeForceAi(
      input: input,
      apiKey: aiConfig.apiKeyForRequest!,
      trigger: AiTriggerType.manualForce,
      model: aiConfig.model,
      forcePlayType: _selectedPlayType == 'auto' ? null : _selectedPlayType,
      timeoutSeconds: aiConfig.timeoutSeconds,
      lotteryType: settings.defaultLotteryType,
    );

    if (!mounted) return;

    if (result.isEmpty) {
      setState(() {});
      if (_aiCoordinator.lastErrorMsg != null) {
        ToastUtil.warning(context, _aiCoordinator.lastErrorMsg!);
      }
      return;
    }

    final perBetAmount = double.tryParse(_multiplierController.text) ?? 2.0;
    setState(() {
      _parsedItems = result;
      for (final item in _parsedItems) {
        item.baseAmount = settings.getPlayTypeAmount(item.playType);
        if (!item.isMultiplierCustomized && (item.multiplier - 1.0).abs() < 0.001) {
          item.multiplier = item.baseAmount > 0 ? perBetAmount / item.baseAmount : 1.0;
        }
      }
      if (settings.autoConvertToSingle) {
        final singleBaseAmount = settings.getPlayTypeAmount('single');
        _parsedItems = PlayTypeExpander.convertItems(_parsedItems, singleBaseAmount: singleBaseAmount);
      }
    });
    ToastUtil.success(context, 'AI识别成功，识别到${result.length}条');
    if (_aiCoordinator.lastFilterInfo != null) {
      ToastUtil.warning(context, _aiCoordinator.lastFilterInfo!);
    }
  }

  int get _totalBetCount => _parsedItems.length;

  double get _totalAmount {
    double total = 0;
    for (final item in _parsedItems) {
      total += item.multiplier * item.baseAmount;
    }
    return total;
  }

  Future<void> _saveBets() async {
    if (_parsedItems.isEmpty) {
      if (!mounted) return;
      ToastUtil.warning(context, '请先输入投注内容');
      return;
    }
    try {
      final rawText = _inputController.text.trim();
      final globalLotteryType = Provider.of<SettingsProvider>(context, listen: false).defaultLotteryType;
      final settings = Provider.of<SettingsProvider>(context, listen: false);

      final hasPrefix = RegExp(r'(^|\n)\s*(福|体|排列三|体彩|福彩):').hasMatch(rawText);

      if (!hasPrefix) {
        final batchId = 'B${DateTime.now().millisecondsSinceEpoch}';
        final bets = <BetRecord>[];
        for (final item in _parsedItems) {
          bets.add(BetRecord(
            number: item.number,
            playType: item.playType,
            playTypeName: item.playTypeName,
            lotteryType: globalLotteryType,
            multiplier: item.multiplier,
            baseAmount: item.baseAmount,
            batchId: batchId,
          ));
          if (_saveToBoth) {
            bets.add(BetRecord(
              number: item.number,
              playType: item.playType,
              playTypeName: item.playTypeName,
              lotteryType: globalLotteryType == 1 ? 2 : 1,
              multiplier: item.multiplier,
              baseAmount: item.baseAmount,
              batchId: batchId,
            ));
          }
          if (_saveSingleGroupBoth && item.playType == 'single') {
            final groupRecords = _expandSingleToGroup(item, globalLotteryType, batchId, settings);
            bets.addAll(groupRecords);
            if (_saveToBoth) {
              for (final gr in groupRecords) {
                bets.add(BetRecord(
                  number: gr.number,
                  playType: gr.playType,
                  playTypeName: gr.playTypeName,
                  lotteryType: gr.lotteryType == 1 ? 2 : 1,
                  multiplier: gr.multiplier,
                  baseAmount: gr.baseAmount,
                  batchId: batchId,
                ));
              }
            }
          }
          if (_saveSingleGroupBoth && (item.playType == 'group3' || item.playType == 'group6')) {
            final singleRecords = _expandGroupToSingle(item, globalLotteryType, batchId, settings);
            bets.addAll(singleRecords);
            if (_saveToBoth) {
              for (final sr in singleRecords) {
                bets.add(BetRecord(
                  number: sr.number,
                  playType: sr.playType,
                  playTypeName: sr.playTypeName,
                  lotteryType: sr.lotteryType == 1 ? 2 : 1,
                  multiplier: sr.multiplier,
                  baseAmount: sr.baseAmount,
                  batchId: batchId,
                ));
              }
            }
          }
        }
        await Provider.of<BetProvider>(context, listen: false).addBetsBatch(bets);
        if (!mounted) return;
        if (_saveToBoth && _saveSingleGroupBoth) {
          final fcCount = bets.where((b) => b.lotteryType == 1).length;
          final tcCount = bets.where((b) => b.lotteryType == 2).length;
          final directCount = bets.where((b) => b.playType == 'single').length;
          final groupCount = bets.where((b) => b.playType == 'group3' || b.playType == 'group6').length;
          ToastUtil.success(context, '保存成功（福彩$fcCount条 + 体彩$tcCount条，直选$directCount条 + 组选$groupCount条）');
        } else if (_saveToBoth) {
          final fcCount = bets.where((b) => b.lotteryType == 1).length;
          final tcCount = bets.where((b) => b.lotteryType == 2).length;
          ToastUtil.success(context, '同时保存成功（福彩$fcCount条 + 体彩$tcCount条）');
        } else if (_saveSingleGroupBoth) {
          final directCount = bets.where((b) => b.playType == 'single').length;
          final groupCount = bets.where((b) => b.playType == 'group3' || b.playType == 'group6').length;
          ToastUtil.success(context, '保存成功（直选$directCount条 + 组选$groupCount条）');
        } else {
          ToastUtil.success(context, '成功保存 ${bets.length} 条记录');
        }
        _inputController.clear();
        if (mounted) setState(() => _parsedItems = []);
        return;
      }

      final lines = rawText.split('\n');
      final fcLines = <String>[];
      final tcLines = <String>[];
      final defaultLines = <String>[];

      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        if (RegExp(r'^福(彩)?:').hasMatch(trimmed)) {
          fcLines.add(trimmed.replaceFirst(RegExp(r'^福(彩)?:\s*'), ''));
        } else if (RegExp(r'^(体|排列三|体彩):').hasMatch(trimmed)) {
          tcLines.add(trimmed.replaceFirst(RegExp(r'^(体|排列三|体彩):\s*'), ''));
        } else {
          defaultLines.add(trimmed);
        }
      }

      final allBets = <BetRecord>[];
      final baseTimestamp = DateTime.now().millisecondsSinceEpoch;
      final perBetAmount = double.tryParse(_multiplierController.text) ?? 2.0;
      final forcePlayType = _selectedPlayType == 'auto' ? null : _selectedPlayType;

      final customRules = Provider.of<CustomParseRuleProvider>(context, listen: false).rules;

      // 同步赔率数据到BatchParser，用于赔率换算
      BatchParser.setOddsMap(
        oddsMap: CheckService.oddsMap,
        baseAmountMap: _getBaseAmountMap(),
        singleOddsPerYuan: 925.0,
      );

      void addGroup(List<String> groupLines, int lotteryType, String groupTag) {
        if (groupLines.isEmpty) return;
        final text = groupLines.join('\n');
        var items = BatchParser.parse(text,
          forcePlayType: forcePlayType,
          defaultMultiplier: 1.0,
          customRules: customRules,
        );
        for (final item in items) {
          item.baseAmount = settings.getPlayTypeAmount(item.playType);
          if (!item.isMultiplierCustomized && (item.multiplier - 1.0).abs() < 0.001) {
            item.multiplier = item.baseAmount > 0 ? perBetAmount / item.baseAmount : 1.0;
          }
        }
        // 自动转直选
        if (settings.autoConvertToSingle) {
          items = PlayTypeExpander.convertItems(items, singleBaseAmount: settings.getPlayTypeAmount('single'));
        }
        for (final item in items) {
          allBets.add(BetRecord(
            number: item.number,
            playType: item.playType,
            playTypeName: item.playTypeName,
            lotteryType: lotteryType,
            multiplier: item.multiplier,
            baseAmount: item.baseAmount,
            batchId: 'B${baseTimestamp}_$groupTag',
          ));
        }
      }

      addGroup(fcLines, 1, 'fc');
      addGroup(tcLines, 2, 'tc');
      if (defaultLines.isNotEmpty) {
        addGroup(defaultLines, globalLotteryType, 'df');
      }

      if (allBets.isEmpty) {
        if (!mounted) return;
        ToastUtil.warning(context, '解析失败，请检查输入格式');
        return;
      }

      await Provider.of<BetProvider>(context, listen: false).addBetsBatch(allBets);
      if (!mounted) return;
      final fcCount = allBets.where((b) => b.lotteryType == 1).length;
      final tcCount = allBets.where((b) => b.lotteryType == 2).length;
      final msgParts = <String>[];
      if (fcCount > 0) msgParts.add('福彩${fcCount}条');
      if (tcCount > 0) msgParts.add('体彩${tcCount}条');
      ToastUtil.success(context, '成功保存 ${msgParts.join(' + ')}');
      _inputController.clear();
      if (mounted) setState(() => _parsedItems = []);
    } catch (e) {
      if (!mounted) return;
      ToastUtil.error(context, '保存失败: $e');
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _inputController.dispose();
    _multiplierController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncedMultiplier || _multiplierController.text.isEmpty) {
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      _syncedMultiplier = true;
      _multiplierController.text = settings.defaultMultiplier.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('投注录入', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  Text('开发者：杰哥网络科技', style: TextStyle(fontSize: 10, color: AppColors.textLight)),
                ],
              ),
            ),
            _buildTemplateBar(),
            const SizedBox(height: 4),
            PlayTypeChips(selectedPlayType: _selectedPlayType, onChanged: (code) {
              setState(() {
                _selectedPlayType = code;
                final settings = Provider.of<SettingsProvider>(context, listen: false);
                final perBetAmount = double.tryParse(_multiplierController.text) ?? 2.0;
                for (final item in _parsedItems) {
                  item.baseAmount = settings.getPlayTypeAmount(item.playType);
                  if (!item.isMultiplierCustomized) {
                    item.multiplier = item.baseAmount > 0 ? perBetAmount / item.baseAmount : 1.0;
                  }
                }
              });
            }),
            RuleHintBox(playTypeCode: _selectedPlayType),
            const SizedBox(height: 4),
            // 福彩3D/排列三切换按钮，放在输入框正上方
            _buildLotterySwitcher(),
            BatchInput(controller: _inputController, onChanged: _onInputChanged, onAiRecognize: _onAiRecognize, onAiForceRecognize: _onAiForceRecognize, isAiProcessing: _aiCoordinator.isProcessing),
            const SizedBox(height: 4),
            _buildMultiplierSection(),
            const SizedBox(height: 12),
            PreviewList(
              items: _parsedItems,
              saveToBoth: _saveToBoth,
              saveSingleGroupBoth: _saveSingleGroupBoth,
              onItemUpdated: (index, item) {
                setState(() {});
              },
            ),
            if (_parsedItems.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildSummaryCard(),
            ],
            const SizedBox(height: 12),
            _buildSaveToBothToggle(),
            const SizedBox(height: 8),
            _buildSaveSingleGroupBothToggle(),
            const SizedBox(height: 8),
            _buildSaveButton(),
            const SizedBox(height: 24),
            const BetHistoryList(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(AppStyles.radiusXs),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Column(children: [
            Text('$_totalBetCount', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primary)),
            Text('总注数', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ]),
          Container(width: 1, height: 30, color: AppColors.border),
          Column(children: [
            Text('${_totalAmount.toStringAsFixed(2)} 元', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.danger)),
            Text('总金额', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ]),
        ],
      ),
    );
  }

  Widget _buildTemplateBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomRuleManagePage())),
              icon: const Icon(Icons.rule_folder, size: 16),
              label: const Text('自定义规则', style: TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLotterySwitcher() {
    final lotteryType = Provider.of<SettingsProvider>(context).defaultLotteryType;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Row(children: [
        Expanded(child: GestureDetector(
          onTap: () => Provider.of<SettingsProvider>(context, listen: false).updateLotteryType(1),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: lotteryType == 1 ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(AppStyles.radiusXs)),
            child: Text('福彩 3D', textAlign: TextAlign.center, style: TextStyle(color: lotteryType == 1 ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        )),
        Expanded(child: GestureDetector(
          onTap: () => Provider.of<SettingsProvider>(context, listen: false).updateLotteryType(2),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: lotteryType == 2 ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(AppStyles.radiusXs)),
            child: Text('排列三', textAlign: TextAlign.center, style: TextStyle(color: lotteryType == 2 ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        )),
      ]),
    );
  }

  Widget _buildMultiplierSection() {
    final perBetAmount = double.tryParse(_multiplierController.text) ?? 2.0;
    String amountHint = '';
    if (_selectedPlayType != 'auto') {
      final config = PlayTypes.getByCode(_selectedPlayType);
      if (config != null) {
        final base = config.baseAmount;
        final multiplier = base > 0 ? perBetAmount / base : 1.0;
        amountHint = '(${multiplier.toStringAsFixed(2)}倍)';
      }
    } else {
      amountHint = '(倍数根据玩法自动计算)';
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm), boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('每注金额(元)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          Row(
            children: [
              SizedBox(width: 80, height: 36, child: TextField(controller: _multiplierController, keyboardType: const TextInputType.numberWithOptions(decimal: true), textAlign: TextAlign.center, decoration: InputDecoration(contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), isDense: true))),
              const SizedBox(width: 8),
              Text(amountHint, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: context.watch<SettingsProvider>().quickAmounts.map((m) => ActionChip(label: Text('${m}元'), labelStyle: const TextStyle(fontSize: 12), onPressed: () => _multiplierController.text = m)).toList())
      ]),
    );
  }

  Widget _buildSaveToBothToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _saveToBoth ? AppColors.warning.withAlpha(20) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppStyles.radiusXs),
          border: Border.all(
            color: _saveToBoth ? AppColors.warning.withAlpha(100) : AppColors.border,
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: _saveToBoth,
              onChanged: (value) {
                setState(() {
                  _saveToBoth = value ?? false;
                });
              },
              activeColor: AppColors.warning,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '同时录入福彩3D和排列三',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _saveToBoth ? AppColors.warning : AppColors.textPrimary,
                    ),
                  ),
                  if (_saveToBoth)
                    Text(
                      '每条记录将同时保存到两个彩票类型',
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
            if (_saveToBoth)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.warning,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text('✕2', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaveSingleGroupBothToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _saveSingleGroupBoth ? AppColors.warning.withAlpha(20) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppStyles.radiusXs),
          border: Border.all(
            color: _saveSingleGroupBoth ? AppColors.warning.withAlpha(100) : AppColors.border,
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: _saveSingleGroupBoth,
              onChanged: (value) {
                setState(() {
                  _saveSingleGroupBoth = value ?? false;
                });
              },
              activeColor: AppColors.warning,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '同时录入直选和组选',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _saveSingleGroupBoth ? AppColors.warning : AppColors.textPrimary,
                    ),
                  ),
                  if (_saveSingleGroupBoth)
                    Text(
                      '每条直选记录将额外生成对应组选记录',
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
            if (_saveSingleGroupBoth)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.warning,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text('✕2', style: TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
      ),
    );
  }

  bool _isBaoziNumber(String number) {
    return number.length == 3 && RegExp(r'^\d{3}$').hasMatch(number) && number[0] == number[1] && number[1] == number[2];
  }

  List<BetRecord> _expandSingleToGroup(ParsedItem item, int lotteryType, String batchId, SettingsProvider settings) {
    if (item.number.length != 3) return [];
    if (_isBaoziNumber(item.number)) return [];
    final hasDup = BatchParser.hasDuplicateDigit(item.number);
    final groupCode = hasDup ? 'group3' : 'group6';
    final groupName = hasDup ? '组三' : '组六';
    final config = PlayTypes.getByCode(groupCode);
    final baseAmount = settings.getPlayTypeAmount(groupCode);
    return [BetRecord(
      number: item.number,
      playType: groupCode,
      playTypeName: config?.name ?? groupName,
      lotteryType: lotteryType,
      multiplier: item.multiplier,
      baseAmount: baseAmount,
      batchId: batchId,
    )];
  }

  List<BetRecord> _expandGroupToSingle(ParsedItem item, int lotteryType, String batchId, SettingsProvider settings) {
    if (item.number.length != 3) return [];
    if (_isBaoziNumber(item.number)) return [];
    if (item.playType != 'group3' && item.playType != 'group6') return [];
    final config = PlayTypes.getByCode('single');
    final baseAmount = settings.getPlayTypeAmount('single');
    return [BetRecord(
      number: item.number,
      playType: 'single',
      playTypeName: config?.name ?? '直选',
      lotteryType: lotteryType,
      multiplier: item.multiplier,
      baseAmount: baseAmount,
      batchId: batchId,
    )];
  }

  Widget _buildSaveButton() {
    final multiplier = (_saveToBoth ? 2 : 1) * (_saveSingleGroupBoth ? 2 : 1);
    final displayCount = _parsedItems.length * multiplier;
    final displayAmount = _totalAmount * multiplier;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(width: double.infinity, child: ElevatedButton.icon(
        onPressed: _saveBets,
        icon: const Icon(Icons.save, size: 18),
        label: Text('保存投注 ($displayCount 注 / ${displayAmount.toStringAsFixed(2)} 元)', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      )),
    );
  }
}

