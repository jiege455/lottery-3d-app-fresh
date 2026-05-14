import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/play_types.dart';
import '../../core/utils/pattern_learner.dart';
import '../../models/learned_pattern.dart';
import '../../providers/learned_pattern_provider.dart';
import '../../widgets/toast.dart';

class PatternManagePage extends StatefulWidget {
  const PatternManagePage({super.key});

  @override
  State<PatternManagePage> createState() => _PatternManagePageState();
}

class _PatternManagePageState extends State<PatternManagePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Provider.of<LearnedPatternProvider>(context, listen: false).loadPatterns();
      }
    });
  }

  void _showAddPatternDialog() {
    final sampleCtrl = TextEditingController();
    final Set<String> selectedPlayTypes = {'single'};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('教系统识别新格式'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withAlpha(20),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '⚠️ 只有系统不认识的格式才需要添加。常见的「号码+倍数」「号码+玩法+金额」等格式系统已自动识别。',
                    style: TextStyle(fontSize: 11, height: 1.5),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('示例文本:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(
                  controller: sampleCtrl,
                  decoration: const InputDecoration(
                    hintText: '输入您的投注文本，如：358-2倍',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                const Text('这段文本应该识别为:（可多选）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: SingleChildScrollView(
                    child: Column(
                      children: PlayTypes.all.map((pt) => CheckboxListTile(
                        title: Text(pt.name, style: const TextStyle(fontSize: 14)),
                        subtitle: Text(pt.ruleText, style: const TextStyle(fontSize: 11, color: AppColors.textLight)),
                        value: selectedPlayTypes.contains(pt.code),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            selectedPlayTypes.add(pt.code);
                          } else {
                            if (selectedPlayTypes.length > 1) {
                              selectedPlayTypes.remove(pt.code);
                            }
                          }
                        }),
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
                final sample = sampleCtrl.text.trim();
                if (sample.isEmpty) {
                  ToastUtil.warning(ctx, '请输入示例文本');
                  return;
                }
                if (selectedPlayTypes.isEmpty) {
                  ToastUtil.warning(ctx, '请至少选择一种玩法');
                  return;
                }
                Navigator.pop(ctx);
                final primaryConfig = PlayTypes.getByCode(selectedPlayTypes.first);
                if (primaryConfig == null) return;
                final playTypeNames = selectedPlayTypes.map((code) => PlayTypes.getByCode(code)?.name ?? code).join('、');
                final id = await Provider.of<LearnedPatternProvider>(context, listen: false).addPattern(
                  sample,
                  selectedPlayTypes.first,
                  primaryConfig.name,
                  playTypes: selectedPlayTypes.toList(),
                );
                if (id > 0) {
                  if (mounted) ToastUtil.success(context, '已添加：$playTypeNames');
                } else {
                  if (mounted) ToastUtil.error(context, '添加失败');
                }
              },
              child: const Text('确认添加'),
            ),
          ],
        ),
      ),
    );
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(children: [
          Icon(Icons.help_outline, color: AppColors.primary),
          const SizedBox(width: 8),
          const Text('智能识别使用说明', style: TextStyle(fontSize: 16)),
        ]),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.success.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '系统内置了完善的识别引擎，以下格式全部自动识别，你不需要手动添加任何案例。',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
              ),
              const SizedBox(height: 14),
              const Text('系统已内置支持的格式（无需添加）', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _buildExampleItem('358-2倍', '号码+倍数', '直选'),
              _buildExampleItem('358组六-2倍', '号码+玩法+倍数', '组六'),
              _buildExampleItem('358直组各2倍', '直选+组选组合', '直选 + 组六'),
              _buildExampleItem('046 直选10元', '号码+玩法+金额', '直选'),
              _buildExampleItem('468 组六10元', '号码+玩法+金额', '组六'),
              _buildExampleItem('358 直2倍 组各2倍', '直选+组各', '直选 + 组三 + 组六'),
              _buildExampleItem('300-302-320直选2倍', '多号码统一玩法', '直选'),
              _buildExampleItem('02389组六10米', '俚语：米→元', '组六'),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('⚠️ ', style: TextStyle(fontSize: 14)),
                    Expanded(
                      child: Text(
                        '只有一种情况需要来这里：你输入了某种格式，首页识别不出来，才需要手动添加案例教系统学习。',
                        style: TextStyle(fontSize: 13, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text('需要手动添加的示例（系统不认识的格式）', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _buildExampleItem('打300=直 5倍', '特殊分隔符=，系统不识', '直选'),
              _buildExampleItem('300→302=组选', '特殊符号→，系统不识', '组选'),
              _buildExampleItem('300#直选*2', '特殊符号# *，系统不识', '直选'),
              const SizedBox(height: 12),
              Text('添加一次案例后，同类格式永久生效，不需要重复添加。', style: TextStyle(fontSize: 12, color: AppColors.textLight, height: 1.5)),
            ],
          ),
        ),
        actions: [
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
        ],
      ),
    );
  }

  Widget _buildExampleItem(String text, String desc, String playTypes) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(text, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(desc, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                Text('→ $playTypes', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.success)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showEditPatternDialog(LearnedPattern pattern) {
    final sampleCtrl = TextEditingController(text: pattern.sampleText);
    final Set<String> selectedPlayTypes = pattern.playTypes.isNotEmpty
        ? pattern.playTypes.toSet()
        : {pattern.playType};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('编辑识别案例'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('示例文本:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(
                  controller: sampleCtrl,
                  decoration: const InputDecoration(
                    hintText: '输入您的投注文本',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                const Text('这段文本应该识别为:（可多选）', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: SingleChildScrollView(
                    child: Column(
                      children: PlayTypes.all.map((pt) => CheckboxListTile(
                        title: Text(pt.name, style: const TextStyle(fontSize: 14)),
                        subtitle: Text(pt.ruleText, style: const TextStyle(fontSize: 11, color: AppColors.textLight)),
                        value: selectedPlayTypes.contains(pt.code),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            selectedPlayTypes.add(pt.code);
                          } else {
                            if (selectedPlayTypes.length > 1) {
                              selectedPlayTypes.remove(pt.code);
                            }
                          }
                        }),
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
                final sample = sampleCtrl.text.trim();
                if (sample.isEmpty) {
                  ToastUtil.warning(ctx, '请输入示例文本');
                  return;
                }
                if (selectedPlayTypes.isEmpty) {
                  ToastUtil.warning(ctx, '请至少选择一种玩法');
                  return;
                }
                Navigator.pop(ctx);
                final primaryConfig = PlayTypes.getByCode(selectedPlayTypes.first);
                if (primaryConfig == null) return;
                final playTypeNames = selectedPlayTypes.map((code) => PlayTypes.getByCode(code)?.name ?? code).join('、');

                // 删除旧的，添加新的
                if (pattern.id != null) {
                  await Provider.of<LearnedPatternProvider>(context, listen: false).deletePattern(pattern.id!);
                }
                final id = await Provider.of<LearnedPatternProvider>(context, listen: false).addPattern(
                  sample,
                  selectedPlayTypes.first,
                  primaryConfig.name,
                  playTypes: selectedPlayTypes.toList(),
                );
                if (id > 0) {
                  if (mounted) ToastUtil.success(context, '已更新：$playTypeNames');
                } else {
                  if (mounted) ToastUtil.error(context, '更新失败');
                }
              },
              child: const Text('确认更新'),
            ),
          ],
        ),
      ),
    );
  }

  void _deletePattern(LearnedPattern pattern) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除案例'),
        content: Text('确认删除案例"${pattern.sampleText}"？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(ctx);
              if (pattern.id != null) {
                await Provider.of<LearnedPatternProvider>(context, listen: false).deletePattern(pattern.id!);
                if (mounted) ToastUtil.success(context, '已删除');
              }
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  void _testPattern(LearnedPattern pattern) {
    final testCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('测试识别'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('案例: ${pattern.sampleText}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text('关键词: ${pattern.pattern}', style: const TextStyle(fontSize: 10, color: AppColors.textLight)),
            const SizedBox(height: 4),
            Text(
              '关联玩法: ${pattern.playTypes.isNotEmpty ? pattern.playTypes.map((code) => PlayTypes.getByCode(code)?.name ?? code).join('、') : pattern.playTypeName}',
              style: const TextStyle(fontSize: 10, color: AppColors.textLight),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: testCtrl,
              decoration: const InputDecoration(
                hintText: '输入测试文本',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () {
              final testText = testCtrl.text.trim();
              if (testText.isEmpty) return;
              Navigator.pop(ctx);

              final result = PatternLearner.tryMatchWithSimilarity(testText, pattern);
              if (result != null && result.items.isNotEmpty) {
                final playTypeNames = result.items.map((item) => item.playTypeName).join('、');
                ToastUtil.success(context, '匹配成功！识别为：$playTypeNames（相似度: ${(result.similarity * 100).toStringAsFixed(1)}%）');
              } else {
                // 显示相似度信息帮助用户理解
                final inputKeywords = PatternLearner.extractKeywords(testText);
                final patternKeywords = pattern.pattern.split(',').where((s) => s.isNotEmpty).toList();
                final similarity = PatternLearner.calculateSimilarity(inputKeywords, patternKeywords);
                ToastUtil.warning(context, '未能匹配（相似度: ${(similarity * 100).toStringAsFixed(1)}%），文本格式与案例不符');
              }
            },
            child: const Text('测试'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('识别管理', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                IconButton(
                  icon: Icon(Icons.help_outline, color: AppColors.primary, size: 24),
                  onPressed: _showHelpDialog,
                  tooltip: '使用帮助',
                ),
                Text('开发者：杰哥网络科技', style: TextStyle(fontSize: 10, color: AppColors.textLight)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withAlpha(20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: AppColors.warning),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '绝大部分格式系统已自动识别。只有当你遇到识别不了的格式时，才需要在这里手动添加案例教系统学习。',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _showAddPatternDialog,
                icon: const Icon(Icons.add),
                label: const Text('教它识别新格式'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Consumer<LearnedPatternProvider>(
              builder: (context, provider, child) {
                if (!provider.isLoaded) {
                  return const Center(child: CircularProgressIndicator());
                }

                final patterns = provider.patterns;

                if (patterns.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.psychology_outlined, size: 64, color: AppColors.textLight),
                        const SizedBox(height: 16),
                        const Text('暂无学习案例', style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
                        const SizedBox(height: 8),
                        const Text('说明日常格式系统都能自动识别', style: TextStyle(fontSize: 12, color: AppColors.textLight)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: patterns.length,
                  itemBuilder: (_, index) {
                    final pattern = patterns[index];
                    final config = PlayTypes.getByCode(pattern.playType);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppStyles.radiusSm),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: (config?.color ?? AppColors.primary).withAlpha(26),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            pattern.playTypes.isNotEmpty
                                                ? pattern.playTypes.map((code) => PlayTypes.getByCode(code)?.name ?? code).join('、')
                                                : pattern.playTypeName,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: config?.color ?? AppColors.primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '优先级: ${pattern.priority}',
                                          style: TextStyle(fontSize: 11, color: AppColors.textLight),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      pattern.sampleText,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '模式: ${pattern.pattern}',
                                      style: TextStyle(fontSize: 10, color: AppColors.textLight, fontFamily: 'monospace'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert, size: 20),
                                onSelected: (action) {
                                  if (action == 'test') {
                                    _testPattern(pattern);
                                  } else if (action == 'edit') {
                                    _showEditPatternDialog(pattern);
                                  } else if (action == 'delete') {
                                    _deletePattern(pattern);
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'test', child: Row(children: [Icon(Icons.play_arrow, size: 18), SizedBox(width: 8), Text('测试识别')])),
                                  const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, size: 18), SizedBox(width: 8), Text('编辑')])),
                                  const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, size: 18, color: AppColors.danger), SizedBox(width: 8), Text('删除', style: TextStyle(color: AppColors.danger))])),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
