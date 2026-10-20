import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/ai_config_provider.dart';
import '../../../services/ai/ai_provider_registry.dart';
import '../../../widgets/toast.dart';

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  final _apiKeyController = TextEditingController();
  final _modelController = TextEditingController();
  final _timeoutController = TextEditingController();
  bool _isTesting = false;
  bool _obscureKey = true;
  bool _keyEdited = false;
  String _selectedProviderId = AiProviderRegistry.defaultProviderId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initFields());
  }

  void _initFields() {
    if (!mounted) return;
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    setState(() {
      _selectedProviderId = provider.activeProviderId;
      _modelController.text = provider.modelFor(_selectedProviderId);
      _timeoutController.text = provider.timeoutSeconds.toString();
      _syncKeyField(provider);
    });
  }

  void _syncKeyField(AiConfigProvider provider) {
    if (provider.hasApiKeyFor(_selectedProviderId)) {
      _apiKeyController.text = provider.maskedApiKeyFor(_selectedProviderId);
    } else {
      _apiKeyController.clear();
    }
    _keyEdited = false;
  }

  Future<void> _onProviderChanged(String providerId) async {
    if (providerId == _selectedProviderId) return;
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    await provider.switchProvider(providerId);
    if (!mounted) return;
    setState(() {
      _selectedProviderId = providerId;
      _modelController.text = provider.modelFor(providerId);
      _syncKeyField(provider);
    });
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _modelController.dispose();
    _timeoutController.dispose();
    super.dispose();
  }

  Future<void> _saveApiKey() async {
    final value = _apiKeyController.text.trim();
    if (value.isEmpty) {
      ToastUtil.warning(context, 'API Key不能为空');
      return;
    }
    if (!_keyEdited) {
      ToastUtil.warning(context, '请修改API Key后再保存');
      return;
    }
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    final success = await provider.saveApiKeyFor(_selectedProviderId, value);
    if (!mounted) return;
    if (success) {
      ToastUtil.success(context, 'API Key已保存');
      setState(() {
        _apiKeyController.text = provider.maskedApiKeyFor(_selectedProviderId);
        _keyEdited = false;
      });
    } else {
      ToastUtil.error(context, '保存失败');
    }
  }

  Future<void> _testConnection() async {
    if (_isTesting) return;
    setState(() => _isTesting = true);
    try {
      final provider = Provider.of<AiConfigProvider>(context, listen: false);
      final config = AiProviderRegistry.byId(_selectedProviderId);
      if (!provider.hasApiKeyFor(_selectedProviderId)) {
        ToastUtil.warning(context, '请先保存${config.displayName}的API Key');
        return;
      }
      final ok = await provider.testConnection();
      if (!mounted) return;
      if (ok) {
        ToastUtil.success(context, '${config.displayName} API连接正常');
      } else {
        ToastUtil.error(context, '连接失败，请检查${config.displayName}的API Key');
      }
    } catch (e) {
      if (mounted) ToastUtil.error(context, '测试失败: $e');
    } finally {
      if (mounted) setState(() => _isTesting = false);
    }
  }

  Future<void> _saveModel() async {
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    await provider.saveModelFor(_selectedProviderId, _modelController.text.trim());
    if (mounted) ToastUtil.success(context, '模型已保存');
  }

  Future<void> _saveTimeout() async {
    final value = int.tryParse(_timeoutController.text.trim());
    if (value == null || value < 10 || value > 60) {
      ToastUtil.warning(context, '超时时间需在10-60秒之间');
      return;
    }
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    await provider.saveTimeout(value);
    if (mounted) ToastUtil.success(context, '超时设置已保存');
  }

  Future<void> _clearConfig() async {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清除AI配置'),
        content: const Text('将清除全部提供商（DeepSeek/智谱/Agnes AI）的API Key并禁用AI识别功能，确定继续？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(ctx);
              final provider = Provider.of<AiConfigProvider>(context, listen: false);
              await provider.clearConfig();
              if (!mounted) return;
              setState(() {
                _selectedProviderId = AiProviderRegistry.defaultProviderId;
                _apiKeyController.clear();
                _keyEdited = false;
                _modelController.text = provider.modelFor(_selectedProviderId);
              });
              ToastUtil.success(context, '已清除AI配置');
            },
            child: const Text('确认清除', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AiConfigProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI识别设置'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoCard(),
            const SizedBox(height: 16),
            _buildProviderCard(provider),
            const SizedBox(height: 16),
            _buildApiKeyCard(provider),
            const SizedBox(height: 16),
            _buildModelCard(),
            const SizedBox(height: 16),
            _buildTimeoutCard(),
            const SizedBox(height: 16),
            _buildEnableCard(provider),
            const SizedBox(height: 16),
            _buildClearCard(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    final config = AiProviderRegistry.byId(_selectedProviderId);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppColors.primary.withAlpha(50),
            child: const Icon(Icons.smart_toy, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${config.displayName} AI 识别', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Text(
                  '配置API Key后，规则解析失败时自动用AI理解非标准输入',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                if (config.freeNote != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    config.freeNote!,
                    style: const TextStyle(fontSize: 10, color: AppColors.success),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderCard(AiConfigProvider provider) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('AI提供商', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 4),
            Text(
              '切换后立即生效，下一次AI识别发往所选提供商',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  for (final p in provider.providers)
                    ButtonSegment<String>(
                      value: p.providerId,
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(p.shortName, style: const TextStyle(fontSize: 13)),
                          if (p.freeNote != null) ...[
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.success.withAlpha(26),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                '免费',
                                style: TextStyle(fontSize: 10, color: AppColors.success),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
                selected: {_selectedProviderId},
                onSelectionChanged: (selection) => _onProviderChanged(selection.first),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApiKeyCard(AiConfigProvider provider) {
    final config = AiProviderRegistry.byId(_selectedProviderId);
    final hasKey = provider.hasApiKeyFor(_selectedProviderId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('API Key', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 4),
            Text(config.keyGuide, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureKey,
              onChanged: (_) => setState(() => _keyEdited = true),
              decoration: InputDecoration(
                hintText: '输入${config.displayName} API Key',
                hintStyle: TextStyle(fontSize: 13, color: AppColors.textLight),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(_obscureKey ? Icons.visibility_off : Icons.visibility, size: 20),
                      onPressed: () => setState(() => _obscureKey = !_obscureKey),
                    ),
                  ],
                ),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _keyEdited ? _saveApiKey : null,
                    icon: const Icon(Icons.save, size: 16),
                    label: const Text('保存Key', style: TextStyle(fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isTesting ? null : _testConnection,
                    icon: _isTesting
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.wifi_tethering, size: 16),
                    label: Text(_isTesting ? '测试中...' : '测试连接', style: const TextStyle(fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
            if (hasKey && !_keyEdited) ...[
              const SizedBox(height: 8),
              Text(
                '当前: ${provider.maskedApiKeyFor(_selectedProviderId)}',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            ],
            if (!hasKey) ...[
              const SizedBox(height: 8),
              Text(
                '需为该提供商单独配置API Key',
                style: TextStyle(fontSize: 11, color: AppColors.warning),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildModelCard() {
    final config = AiProviderRegistry.byId(_selectedProviderId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('模型标识', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 4),
            Text(
              '${config.displayName}模型名称，默认${config.defaultModel}',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in config.presetModels)
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                    label: Text(m.label, style: const TextStyle(fontSize: 11)),
                    selected: _modelController.text.trim() == m.modelId,
                    onSelected: (_) {
                      setState(() => _modelController.text = m.modelId);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _modelController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: config.defaultModel,
                hintStyle: TextStyle(fontSize: 13, color: AppColors.textLight),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _saveModel,
                icon: const Icon(Icons.save, size: 16),
                label: const Text('保存模型', style: TextStyle(fontSize: 13)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeoutCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('超时时间(秒)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 4),
            Text('范围10-60秒，默认30秒', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: _timeoutController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: '30',
                hintStyle: TextStyle(fontSize: 13, color: AppColors.textLight),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _saveTimeout,
                icon: const Icon(Icons.save, size: 16),
                label: const Text('保存超时', style: TextStyle(fontSize: 13)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnableCard(AiConfigProvider provider) {
    final activeConfig = AiProviderRegistry.byId(provider.activeProviderId);
    return Card(
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: AppColors.success.withAlpha(26),
          child: const Icon(Icons.power_settings_new, color: AppColors.success),
        ),
        title: const Text('启用AI识别', style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          provider.isEnabled ? '已启用，规则解析失败时自动兜底' : '未启用',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        value: provider.isEnabled,
        onChanged: (value) async {
          if (value && !provider.hasApiKey) {
            ToastUtil.warning(context, '请先配置${activeConfig.displayName}的API Key');
            return;
          }
          await provider.saveEnabled(value);
          if (mounted) {
            ToastUtil.success(context, value ? 'AI识别已启用' : 'AI识别已禁用');
          }
        },
      ),
    );
  }

  Widget _buildClearCard() {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.danger.withAlpha(26),
          child: const Icon(Icons.delete_outline, color: AppColors.danger),
        ),
        title: const Text('清除配置', style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          '清除全部提供商的API Key并禁用AI识别',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: _clearConfig,
      ),
    );
  }
}