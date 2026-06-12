import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/settings_provider.dart';
import '../../../widgets/toast.dart';

class QuickAmountSettingsPage extends StatefulWidget {
  const QuickAmountSettingsPage({super.key});

  @override
  State<QuickAmountSettingsPage> createState() => _QuickAmountSettingsPageState();
}

class _QuickAmountSettingsPageState extends State<QuickAmountSettingsPage> {
  final List<TextEditingController> _controllers = [];
  static const _defaultAmounts = '2,5,10,0.1,0.2,0.05';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _load() {
    final amounts = Provider.of<SettingsProvider>(context, listen: false).quickAmounts;
    _controllers.clear();
    for (final a in amounts) {
      _controllers.add(TextEditingController(text: a));
    }
    if (_controllers.isEmpty) {
      for (final a in _defaultAmounts.split(',')) {
        _controllers.add(TextEditingController(text: a));
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addRow() {
    setState(() => _controllers.add(TextEditingController()));
  }

  void _removeRow(int index) {
    setState(() {
      _controllers[index].dispose();
      _controllers.removeAt(index);
    });
  }

  void _resetToDefault() {
    for (final c in _controllers) {
      c.dispose();
    }
    _controllers.clear();
    for (final a in _defaultAmounts.split(',')) {
      _controllers.add(TextEditingController(text: a));
    }
    setState(() {});
  }

  Future<void> _save() async {
    final validAmounts = <String>[];
    for (final c in _controllers) {
      final text = c.text.trim();
      if (text.isEmpty) continue;
      if (double.tryParse(text) == null) {
        if (mounted) ToastUtil.warning(context, '「$text」不是有效数字');
        return;
      }
      validAmounts.add(text);
    }
    if (validAmounts.isEmpty) {
      if (mounted) ToastUtil.warning(context, '至少保留一个金额');
      return;
    }
    await Provider.of<SettingsProvider>(context, listen: false)
        .updateQuickAmounts(validAmounts.join(','));
    if (mounted) {
      ToastUtil.success(context, '快捷金额已更新');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('快捷金额设置'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        actions: [
          TextButton(onPressed: _save, child: const Text('保存', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600))),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: AppColors.primary.withAlpha(15),
            child: const Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: AppColors.textSecondary),
                SizedBox(width: 8),
                Expanded(child: Text('设置录入页面「每注金额」的快捷按钮，每行一个金额（元）', style: TextStyle(fontSize: 13, color: AppColors.textSecondary))),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _controllers.length,
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controllers[index],
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            hintText: '金额（元）',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () => _removeRow(index),
                        icon: const Icon(Icons.remove_circle, color: AppColors.danger, size: 22),
                        tooltip: '删除此行',
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _addRow,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('添加一行'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _resetToDefault,
                    icon: const Icon(Icons.restore, size: 18),
                    label: const Text('恢复默认'),
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.warning),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
