import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/play_types.dart';
import '../../models/custom_parse_rule.dart';
import '../../providers/custom_parse_rule_provider.dart';
import '../../widgets/toast.dart';

class _PresetRule {
  final String label;
  final String name;
  final String regex;
  final int numGroup;
  final int multGroup;
  final String playType;
  final String playTypeName;
  final String example;

  const _PresetRule({
    required this.label,
    required this.name,
    required this.regex,
    required this.numGroup,
    required this.multGroup,
    required this.playType,
    required this.playTypeName,
    required this.example,
  });
}

class CustomRuleManagePage extends StatefulWidget {
  const CustomRuleManagePage({super.key});

  @override
  State<CustomRuleManagePage> createState() => _CustomRuleManagePageState();
}

class _CustomRuleManagePageState extends State<CustomRuleManagePage> {
  static const List<_PresetRule> _presets = [
    _PresetRule(
      label: '打X倍',
      name: '打X倍格式',
      regex: r'(\d{3})打(\d+)倍',
      numGroup: 1, multGroup: 2,
      playType: 'single', playTypeName: '直选',
      example: '358打2倍',
    ),
    _PresetRule(
      label: '空格+倍数',
      name: '空格倍数格式',
      regex: r'(\d{3})\s+(\d+)倍',
      numGroup: 1, multGroup: 2,
      playType: 'single', playTypeName: '直选',
      example: '358 3倍',
    ),
    _PresetRule(
      label: 'x/X倍数',
      name: 'x连接倍数',
      regex: r'(\d{3})[xX](\d+)',
      numGroup: 1, multGroup: 2,
      playType: 'single', playTypeName: '直选',
      example: '358x5',
    ),
    _PresetRule(
      label: '组三+倍数',
      name: '组三格式',
      regex: r'组三(\d{3})打(\d+)倍',
      numGroup: 1, multGroup: 2,
      playType: 'g3', playTypeName: '组三',
      example: '组三358打2倍',
    ),
    _PresetRule(
      label: '组六+倍数',
      name: '组六格式',
      regex: r'组六(\d{3})打(\d+)倍',
      numGroup: 1, multGroup: 2,
      playType: 'g6', playTypeName: '组六',
      example: '组六461打1倍',
    ),
    _PresetRule(
      label: '金额格式',
      name: '金额格式',
      regex: r'(\d{3})\s*(\d+)元',
      numGroup: 1, multGroup: 2,
      playType: 'single', playTypeName: '直选',
      example: '358 2元',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<CustomParseRuleProvider>(context, listen: false).loadRules();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('自定义识别规则'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: '查看示例',
            onPressed: () => _showHelpDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showEditDialog(),
          ),
        ],
      ),
      body: Consumer<CustomParseRuleProvider>(
        builder: (context, provider, child) {
          if (!provider.isLoaded) {
            return const Center(child: CircularProgressIndicator());
          }
          if (provider.rules.isEmpty) {
            return _buildEmptyState();
          }
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: provider.rules.length,
            itemBuilder: (context, index) {
              final rule = provider.rules[index];
              return _buildRuleCard(rule);
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.rule_folder_outlined, size: 64, color: AppColors.textLight.withAlpha(100)),
          const SizedBox(height: 16),
          const Text('暂无自定义规则', style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          const Text('添加正则规则可自动识别特定格式的号码', style: TextStyle(fontSize: 12, color: AppColors.textLight)),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showHelpDialog(context),
                icon: const Icon(Icons.help_outline, size: 18),
                label: const Text('查看示例'),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () => _showEditDialog(),
                icon: const Icon(Icons.add),
                label: const Text('添加规则'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRuleCard(CustomParseRule rule) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    rule.name,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getPlayTypeColor(rule.playType).withAlpha(30),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    rule.playTypeName,
                    style: TextStyle(fontSize: 12, color: _getPlayTypeColor(rule.playType)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                rule.regexPattern,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '号码捕获组: ${rule.numberGroup}${rule.multiplierGroup != null ? '  |  倍数捕获组: ${rule.multiplierGroup}' : ''}',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => _showTestDialog(rule),
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('测试'),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.edit, size: 18, color: AppColors.primary),
                  onPressed: () => _showEditDialog(rule: rule),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, size: 18, color: AppColors.danger),
                  onPressed: () => _confirmDelete(rule),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _getPlayTypeColor(String playType) {
    final config = PlayTypes.getByCode(playType);
    return config?.color ?? AppColors.primary;
  }

  void _showEditDialog({CustomParseRule? rule, bool prefill = false}) {
    final isEdit = rule != null && !prefill;
    final nameController = TextEditingController(text: rule?.name ?? '');
    final regexController = TextEditingController(text: rule?.regexPattern ?? '');
    final numberGroupController = TextEditingController(text: (rule?.numberGroup ?? 1).toString());
    final multiplierGroupController = TextEditingController(text: rule?.multiplierGroup?.toString() ?? '');
    String selectedPlayType = rule?.playType ?? 'single';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(isEdit ? '编辑规则' : (prefill ? '从示例添加规则' : '添加规则')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 快速示例选择 - 卡片式
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.auto_fix_high, size: 18, color: AppColors.primary),
                        const SizedBox(width: 6),
                        const Text('选择你要识别的格式（点击自动填入）', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ..._presets.map((preset) => _buildPresetCard(
                      setState, nameController, regexController,
                      numberGroupController, multiplierGroupController,
                      selectedPlayType, (v) => selectedPlayType = v,
                      preset: preset,
                    )),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 12),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: '规则名称',
                    hintText: '例如：打X倍格式',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: regexController,
                  decoration: const InputDecoration(
                    labelText: '正则表达式',
                    hintText: '例如：^(\d{3})打(\d+)倍\$',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: numberGroupController,
                        decoration: const InputDecoration(
                          labelText: '号码捕获组',
                          hintText: '1',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: multiplierGroupController,
                        decoration: const InputDecoration(
                          labelText: '倍数捕获组(可选)',
                          hintText: '留空则无',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('对应玩法:', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: SingleChildScrollView(
                    child: Column(
                      children: PlayTypes.all.map((pt) => RadioListTile<String>(
                        title: Text(pt.name, style: const TextStyle(fontSize: 14)),
                        subtitle: Text(pt.ruleText, style: const TextStyle(fontSize: 11, color: AppColors.textLight)),
                        value: pt.code,
                        groupValue: selectedPlayType,
                        onChanged: (v) => setState(() => selectedPlayType = v!),
                        dense: true,
                        activeColor: pt.color,
                      )).toList(),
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
                final name = nameController.text.trim();
                final regex = regexController.text.trim();
                final numberGroup = int.tryParse(numberGroupController.text) ?? 1;
                final multiplierGroup = multiplierGroupController.text.trim().isEmpty
                    ? null
                    : int.tryParse(multiplierGroupController.text);

                if (name.isEmpty || regex.isEmpty) {
                  ToastUtil.warning(ctx, '请填写完整信息');
                  return;
                }

                // 验证正则是否合法
                try {
                  RegExp(regex);
                } catch (e) {
                  ToastUtil.error(ctx, '正则表达式不合法');
                  return;
                }

                final config = PlayTypes.getByCode(selectedPlayType);
                final newRule = CustomParseRule(
                  id: rule?.id,
                  name: name,
                  regexPattern: regex,
                  numberGroup: numberGroup,
                  multiplierGroup: multiplierGroup,
                  playType: selectedPlayType,
                  playTypeName: config?.name ?? '直选',
                );

                Navigator.pop(ctx);
                if (isEdit) {
                  await Provider.of<CustomParseRuleProvider>(context, listen: false).updateRule(newRule);
                  if (mounted) ToastUtil.success(context, '规则已更新');
                } else {
                  final id = await Provider.of<CustomParseRuleProvider>(context, listen: false).addRule(newRule);
                  if (id > 0 && mounted) ToastUtil.success(context, '规则已添加');
                }
              },
              child: Text(isEdit ? '保存' : '添加'),
            ),
          ],
        ),
      ),
    );
  }

  void _showTestDialog(CustomParseRule rule) {
    final testController = TextEditingController();
    String? testResult;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('测试规则'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('规则: ${rule.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('正则: ${rule.regexPattern}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              TextField(
                controller: testController,
                decoration: const InputDecoration(
                  labelText: '输入测试文本',
                  hintText: '例如：358打2倍',
                ),
              ),
              const SizedBox(height: 12),
              if (testResult != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: testResult!.startsWith('匹配成功')
                        ? AppColors.success.withAlpha(20)
                        : AppColors.danger.withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(testResult!, style: TextStyle(
                    color: testResult!.startsWith('匹配成功') ? AppColors.success : AppColors.danger,
                  )),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
            ElevatedButton(
              onPressed: () {
                final text = testController.text.trim();
                if (text.isEmpty) return;

                try {
                  final regExp = RegExp(rule.regexPattern);
                  final match = regExp.firstMatch(text);

                  if (match != null) {
                    final numbers = match.group(rule.numberGroup);
                    final multiplier = rule.multiplierGroup != null
                        ? match.group(rule.multiplierGroup!)
                        : null;

                    setState(() {
                      testResult = '匹配成功!\n号码: $numbers\n倍数: ${multiplier ?? "默认1倍"}\n玩法: ${rule.playTypeName}';
                    });
                  } else {
                    setState(() {
                      testResult = '匹配失败：文本不符合正则表达式';
                    });
                  }
                } on FormatException {
                  setState(() {
                    testResult = '正则表达式语法错误，请检查括号是否配对、特殊字符是否正确';
                  });
                } on RangeError {
                  setState(() {
                    testResult = '捕获组编号超出范围，请检查号码捕获组和倍数捕获组的编号是否正确';
                  });
                } catch (e) {
                  setState(() {
                    testResult = '测试异常：${e.toString().replaceAll(RegExp(r'\s+'), ' ')}';
                  });
                }
              },
              child: const Text('测试'),
            ),
          ],
        ),
      ),
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.help_outline, color: AppColors.primary),
            SizedBox(width: 8),
            Text('填写示例'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('正则表达式用于匹配输入文本中的号码和倍数。', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 4),
              const Text('用括号 () 捕获你要提取的内容：', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 12),
              _buildHelpItem(
                title: '打X倍格式',
                desc: '输入如 "358打2倍" 时自动识别',
                regex: r'(\d{3})打(\d+)倍',
                numberGroup: 1,
                multiplierGroup: 2,
                playType: 'single',
                playTypeName: '直选',
              ),
              _buildHelpItem(
                title: '空格+倍数格式',
                desc: '输入如 "358 3倍" 或 "461 1倍" 时自动识别',
                regex: r'(\d{3})\s+(\d+)倍',
                numberGroup: 1,
                multiplierGroup: 2,
                playType: 'single',
                playTypeName: '直选',
              ),
              _buildHelpItem(
                title: 'x/X连接倍数',
                desc: '输入如 "358x5" 或 "461X2" 时自动识别',
                regex: r'(\d{3})[xX](\d+)',
                numberGroup: 1,
                multiplierGroup: 2,
                playType: 'single',
                playTypeName: '直选',
              ),
              _buildHelpItem(
                title: '组三+倍数',
                desc: '输入如 "组三358打2倍" 时自动识别为组三',
                regex: r'组三(\d{3})打(\d+)倍',
                numberGroup: 1,
                multiplierGroup: 2,
                playType: 'g3',
                playTypeName: '组三',
              ),
              _buildHelpItem(
                title: '组六+倍数',
                desc: '输入如 "组六461打1倍" 时自动识别为组六',
                regex: r'组六(\d{3})打(\d+)倍',
                numberGroup: 1,
                multiplierGroup: 2,
                playType: 'g6',
                playTypeName: '组六',
              ),
              _buildHelpItem(
                title: '金额格式',
                desc: '输入如 "358 2元" 或 "461 10元" 时自动识别',
                regex: r'(\d{3})\s*(\d+)元',
                numberGroup: 1,
                multiplierGroup: 2,
                playType: 'single',
                playTypeName: '直选',
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.warning.withAlpha(60)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.tips_and_updates, size: 18, color: AppColors.warning),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '提示：\d{3} 匹配3位数字，\d+ 匹配1位或多位数字，() 用于捕获内容。号码捕获组填1表示取第一个括号的值。',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
        ],
      ),
    );
  }

  Widget _buildPresetCard(
    StateSetter setState,
    TextEditingController nameController,
    TextEditingController regexController,
    TextEditingController numberGroupController,
    TextEditingController multiplierGroupController,
    String currentPlayType,
    void Function(String) onPlayTypeChanged, {
    required _PresetRule preset,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () {
          setState(() {
            nameController.text = preset.name;
            regexController.text = preset.regex;
            numberGroupController.text = preset.numGroup.toString();
            multiplierGroupController.text = preset.multGroup.toString();
            onPlayTypeChanged(preset.playType);
          });
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primaryLight.withAlpha(40),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  preset.label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '示例：${preset.example}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '识别为 ${preset.playTypeName}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textLight),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: AppColors.textLight),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHelpItem({
    required String title,
    required String desc,
    required String regex,
    required int numberGroup,
    required int? multiplierGroup,
    required String playType,
    required String playTypeName,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryLight.withAlpha(60),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(playTypeName, style: TextStyle(fontSize: 10, color: AppColors.primary)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(desc, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              regex,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: AppColors.primary),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '号码组: $numberGroup${multiplierGroup != null ? '  |  倍数组: $multiplierGroup' : ''}',
            style: const TextStyle(fontSize: 11, color: AppColors.textLight),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                final rule = CustomParseRule(
                  name: title,
                  regexPattern: regex,
                  numberGroup: numberGroup,
                  multiplierGroup: multiplierGroup,
                  playType: playType,
                  playTypeName: playTypeName,
                );
                _showEditDialog(rule: rule, prefill: true);
              },
              icon: const Icon(Icons.add, size: 16),
              label: const Text('使用此示例', style: TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(CustomParseRule rule) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定要删除规则"${rule.name}"吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (rule.id != null) {
                await Provider.of<CustomParseRuleProvider>(context, listen: false).deleteRule(rule.id!);
                if (mounted) ToastUtil.success(context, '规则已删除');
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }
}
