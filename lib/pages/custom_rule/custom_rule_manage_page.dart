import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/play_types.dart';
import '../../models/custom_parse_rule.dart';
import '../../providers/custom_parse_rule_provider.dart';
import '../../widgets/toast.dart';

class CustomRuleManagePage extends StatefulWidget {
  const CustomRuleManagePage({super.key});

  @override
  State<CustomRuleManagePage> createState() => _CustomRuleManagePageState();
}

class _CustomRuleManagePageState extends State<CustomRuleManagePage> {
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
          const Text('点击右上角 + 添加规则', style: TextStyle(fontSize: 12, color: AppColors.textLight)),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showEditDialog(),
            icon: const Icon(Icons.add),
            label: const Text('添加规则'),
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

  void _showEditDialog({CustomParseRule? rule}) {
    final isEdit = rule != null;
    final nameController = TextEditingController(text: rule?.name ?? '');
    final regexController = TextEditingController(text: rule?.regexPattern ?? '');
    final numberGroupController = TextEditingController(text: (rule?.numberGroup ?? 1).toString());
    final multiplierGroupController = TextEditingController(text: rule?.multiplierGroup?.toString() ?? '');
    String selectedPlayType = rule?.playType ?? 'single';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(isEdit ? '编辑规则' : '添加规则'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                } catch (e) {
                  setState(() {
                    testResult = '测试出错: $e';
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
