import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/ai_config_provider.dart';
import '../../../services/ai/ai_config_service.dart';
import '../../../services/ai/ai_provider_registry.dart';
import '../../../services/ai/ai_recognize_models.dart';
import '../../../services/ai/pattern/user_pattern_store.dart';
import '../../../widgets/toast.dart';

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  final _timeoutController = TextEditingController();
  final Map<String, TextEditingController> _apiKeyControllers = {};
  final Map<String, TextEditingController> _modelControllers = {};
  final Map<String, bool> _keyEdited = {};
  final Map<String, bool> _obscureKey = {};
  final Set<String> _expandedProviders = {};
  final Set<String> _testingProviderIds = {};
  AiLastUsedInfo? _lastUsedInfo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initFields());
  }

  void _initFields() {
    if (!mounted) return;
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    setState(() {
      _timeoutController.text = provider.timeoutSeconds.toString();
    });
    _loadLastUsed();
  }

  Future<void> _loadLastUsed() async {
    final info = await AiConfigService.getLastUsedProvider();
    if (!mounted) return;
    setState(() => _lastUsedInfo = info);
  }

  TextEditingController _apiKeyControllerFor(String providerId) =>
      _apiKeyControllers.putIfAbsent(providerId, () => TextEditingController());

  TextEditingController _modelControllerFor(String providerId) =>
      _modelControllers.putIfAbsent(providerId, () => TextEditingController());

  void _syncProviderFields(AiConfigProvider provider, String providerId) {
    final hasKey = provider.hasApiKeyFor(providerId);
    _apiKeyControllerFor(providerId).text =
        hasKey ? provider.maskedApiKeyFor(providerId) : '';
    _modelControllerFor(providerId).text = provider.modelFor(providerId);
    _keyEdited[providerId] = false;
  }

  @override
  void dispose() {
    _timeoutController.dispose();
    for (final c in _apiKeyControllers.values) {
      c.dispose();
    }
    for (final c in _modelControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _toggleExpanded(AiConfigProvider provider, String providerId) {
    setState(() {
      if (_expandedProviders.contains(providerId)) {
        _expandedProviders.remove(providerId);
      } else {
        _expandedProviders.add(providerId);
        _syncProviderFields(provider, providerId);
      }
    });
  }

  Future<void> _onProviderEnabledChanged(
      AiConfigProvider provider, String providerId, bool value) async {
    final config = AiProviderRegistry.byId(providerId);
    final primaryBefore = provider.activeProviderId;
    await provider.setProviderEnabled(providerId, value);
    if (!mounted) return;
    if (!value && primaryBefore == providerId) {
      final primaryAfter = provider.activeProviderId;
      if (primaryAfter != providerId) {
        final next = AiProviderRegistry.byId(primaryAfter);
        ToastUtil.success(
            context, '${config.displayName}已禁用，主选已切换至${next.displayName}');
      } else {
        ToastUtil.warning(context, '当前无可用于识别的提供商');
      }
      return;
    }
    ToastUtil.success(context, '${config.displayName}已${value ? '启用' : '禁用'}');
  }

  Future<void> _setPrimary(String providerId) async {
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    final config = AiProviderRegistry.byId(providerId);
    if (!provider.canSetPrimary(providerId)) {
      ToastUtil.warning(context, '需先启用并配置${config.displayName}的API Key');
      return;
    }
    final ok = await provider.setPrimaryProvider(providerId);
    if (!mounted) return;
    if (ok) {
      ToastUtil.success(context, '已设为主选，下次识别优先使用${config.displayName}');
    }
  }

  Future<void> _saveApiKeyFor(String providerId) async {
    final value = _apiKeyControllerFor(providerId).text.trim();
    if (value.isEmpty) {
      ToastUtil.warning(context, 'API Key不能为空');
      return;
    }
    if (!(_keyEdited[providerId] ?? false)) {
      ToastUtil.warning(context, '请修改API Key后再保存');
      return;
    }
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    final success = await provider.saveApiKeyFor(providerId, value);
    if (!mounted) return;
    if (success) {
      ToastUtil.success(context, 'API Key已保存');
      setState(() {
        _apiKeyControllerFor(providerId).text =
            provider.maskedApiKeyFor(providerId);
        _keyEdited[providerId] = false;
      });
    } else {
      ToastUtil.error(context, '保存失败');
    }
  }

  Future<void> _testConnectionFor(String providerId) async {
    if (_testingProviderIds.contains(providerId)) return;
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    final config = AiProviderRegistry.byId(providerId);
    if (!provider.hasApiKeyFor(providerId)) {
      ToastUtil.warning(context, '请先保存${config.displayName}的API Key');
      return;
    }
    setState(() => _testingProviderIds.add(providerId));
    try {
      final ok = await provider.testConnectionFor(providerId);
      if (!mounted) return;
      if (ok) {
        ToastUtil.success(context, '${config.displayName} API连接正常');
      } else {
        ToastUtil.error(context, '连接失败，请检查${config.displayName}的API Key');
      }
    } catch (e) {
      if (mounted) ToastUtil.error(context, '测试失败: $e');
    } finally {
      if (mounted) {
        setState(() => _testingProviderIds.remove(providerId));
      }
    }
  }

  Future<void> _saveModelFor(String providerId) async {
    final provider = Provider.of<AiConfigProvider>(context, listen: false);
    await provider.saveModelFor(
        providerId, _modelControllerFor(providerId).text.trim());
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
        content: const Text(
            '将清除全部提供商（DeepSeek/智谱/Agnes AI）的API Key并禁用AI识别，提供商开关将复位为默认启用，确定继续？'),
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
                _expandedProviders.clear();
                _keyEdited.clear();
                for (final c in _apiKeyControllers.values) {
                  c.clear();
                }
              });
              await _loadLastUsed();
              if (mounted) ToastUtil.success(context, '已清除AI配置');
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
            _buildInfoCard(provider),
            const SizedBox(height: 16),
            for (final config in AiProviderRegistry.all) ...[
              _buildProviderCard(provider, config),
              const SizedBox(height: 12),
            ],
            _buildTimeoutCard(),
            const SizedBox(height: 16),
            _buildEnableCard(provider),
            const SizedBox(height: 16),
            _buildClearCard(),
            const SizedBox(height: 12),
            _buildClearUserPatternsCard(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(AiConfigProvider provider) {
    final primary = AiProviderRegistry.byId(provider.activeProviderId);
    final lastUsed = _lastUsedInfo;
    String? lastUsedName;
    String? primaryName;
    if (lastUsed != null) {
      lastUsedName = AiProviderRegistry.exists(lastUsed.providerId)
          ? AiProviderRegistry.byId(lastUsed.providerId).shortName
          : lastUsed.providerId;
      primaryName = AiProviderRegistry.exists(lastUsed.primaryProviderId)
          ? AiProviderRegistry.byId(lastUsed.primaryProviderId).shortName
          : lastUsed.primaryProviderId;
    }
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
                Text('AI 识别（主选：${primary.displayName}）',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 4),
                Text(
                  '识别优先使用主选，主选失败自动切换其他已启用提供商',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                if (lastUsed != null && lastUsedName != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    lastUsed.fallbackHappened
                        ? '上次识别：$lastUsedName（由$primaryName切换）'
                        : '上次识别：$lastUsedName',
                    style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderCard(AiConfigProvider provider, AiProviderConfig config) {
    final id = config.providerId;
    final enabled = provider.enabledFor(id);
    final hasKey = provider.hasApiKeyFor(id);
    final isPrimary = provider.activeProviderId == id;
    final expanded = _expandedProviders.contains(id);
    final testing = _testingProviderIds.contains(id);

    final statusLabel = !hasKey ? '未配置' : (enabled ? '已启用' : '已禁用');
    final statusColor = !hasKey
        ? AppColors.textSecondary
        : (enabled ? AppColors.success : AppColors.warning);
    final keyDisplay = hasKey ? provider.maskedApiKeyFor(id) : '未配置';
    final modelDisplay = provider.modelFor(id);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  height: 24,
                  width: 42,
                  child: FittedBox(
                    child: Switch(
                      value: enabled,
                      onChanged: (value) =>
                          _onProviderEnabledChanged(provider, id, value),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(config.displayName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 14),
                                overflow: TextOverflow.ellipsis),
                          ),
                          if (config.freeNote != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.success.withAlpha(26),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(config.freeNote!,
                                  style: const TextStyle(
                                      fontSize: 10, color: AppColors.success)),
                            ),
                          ],
                          const SizedBox(width: 6),
                          Text(statusLabel,
                              style:
                                  TextStyle(fontSize: 10, color: statusColor)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text('Key: $keyDisplay ｜ 模型: $modelDisplay',
                          style: TextStyle(
                              fontSize: 11, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                if (isPrimary)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withAlpha(26),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text('主选',
                        style: TextStyle(
                            fontSize: 10,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600)),
                  )
                else
                  TextButton(
                    onPressed: () => _setPrimary(id),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text('设为主选',
                        style: TextStyle(fontSize: 11, color: AppColors.primary)),
                  ),
                IconButton(
                  icon: Icon(expanded ? Icons.expand_less : Icons.expand_more,
                      size: 20, color: AppColors.textSecondary),
                  onPressed: () => _toggleExpanded(provider, id),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            if (expanded)
              AbsorbPointer(
                absorbing: !enabled,
                child: Opacity(
                  opacity: enabled ? 1.0 : 0.5,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(config.keyGuide,
                            style: TextStyle(
                                fontSize: 11, color: AppColors.textSecondary)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _apiKeyControllerFor(id),
                          obscureText: _obscureKey[id] ?? true,
                          onChanged: (_) => setState(() => _keyEdited[id] = true),
                          decoration: InputDecoration(
                            hintText: '输入${config.displayName} API Key',
                            hintStyle: TextStyle(
                                fontSize: 13, color: AppColors.textLight),
                            suffixIcon: IconButton(
                              icon: Icon(
                                  (_obscureKey[id] ?? true)
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                  size: 20),
                              onPressed: () => setState(() =>
                                  _obscureKey[id] = !(_obscureKey[id] ?? true)),
                            ),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: (_keyEdited[id] ?? false)
                                    ? () => _saveApiKeyFor(id)
                                    : null,
                                icon: const Icon(Icons.save, size: 16),
                                label: const Text('保存Key',
                                    style: TextStyle(fontSize: 13)),
                                style: ElevatedButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: testing ? null : () => _testConnectionFor(id),
                                icon: testing
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
                                    : const Icon(Icons.wifi_tethering, size: 16),
                                label: Text(testing ? '测试中...' : '测试连接',
                                    style: const TextStyle(fontSize: 13)),
                                style: OutlinedButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final m in config.presetModels)
                              ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                labelPadding:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                label: Text(m.label,
                                    style: const TextStyle(fontSize: 11)),
                                selected: _modelControllerFor(id).text.trim() ==
                                    m.modelId,
                                onSelected: (_) {
                                  setState(
                                      () => _modelControllerFor(id).text = m.modelId);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _modelControllerFor(id),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: config.defaultModel,
                            hintStyle: TextStyle(
                                fontSize: 13, color: AppColors.textLight),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8)),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _saveModelFor(id),
                            icon: const Icon(Icons.save, size: 16),
                            label: const Text('保存模型',
                                style: TextStyle(fontSize: 13)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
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
            const Text('超时时间(秒)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 4),
            Text('范围10-60秒，默认30秒',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: _timeoutController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: '30',
                hintStyle: TextStyle(fontSize: 13, color: AppColors.textLight),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
          provider.isEnabled ? '已启用，关闭后所有提供商均不参与识别' : '未启用，所有提供商均不参与识别',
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

  /// 清除用户习惯记录（仅 learned_patterns 单表，幂等；不影响 Key/提供商/投注记录）
  Future<void> _clearUserPatterns() async {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清除用户习惯记录'),
        content: const Text(
            '将清空全部已学习的输入习惯映射（不影响API Key、提供商配置与投注记录），清除后AI识别将重新开始学习，确定继续？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              Navigator.pop(ctx);
              await UserPatternStore.clear();
              if (!mounted) return;
              ToastUtil.success(context, '已清除用户习惯记录');
            },
            child: const Text('确认清除', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildClearUserPatternsCard() {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.danger.withAlpha(26),
          child: const Icon(Icons.psychology, color: AppColors.danger),
        ),
        title: const Text('清除用户习惯记录', style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: const Text(
          '清空已学习的输入习惯映射，下次识别重新学习',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: _clearUserPatterns,
      ),
    );
  }
}