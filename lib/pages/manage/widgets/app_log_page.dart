import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../services/app_log_service.dart';
import '../../../widgets/toast.dart';

class AppLogPage extends StatefulWidget {
  const AppLogPage({super.key});

  @override
  State<AppLogPage> createState() => _AppLogPageState();
}

class _AppLogPageState extends State<AppLogPage> {
  AppLogLevel? _levelFilter;
  String _keyword = '';
  final Set<AppLogEntry> _expanded = {};
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<AppLogEntry> get _visibleEntries {
    final all = AppLogService.instance.entries.reversed.toList();
    final keyword = _keyword.trim().toLowerCase();
    return all.where((entry) {
      if (_levelFilter != null && entry.level != _levelFilter) return false;
      if (keyword.isEmpty) return true;
      return entry.message.toLowerCase().contains(keyword) ||
          entry.tag.toLowerCase().contains(keyword) ||
          (entry.detail ?? '').toLowerCase().contains(keyword);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _visibleEntries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('运行日志'),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {}),
          ),
          IconButton(
            tooltip: '复制全部',
            icon: const Icon(Icons.copy_all),
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: await AppLogService.instance.buildReport()),
              );
              if (!context.mounted) return;
              ToastUtil.success(context, '日志已复制');
            },
          ),
          IconButton(
            tooltip: '分享日志文件',
            icon: const Icon(Icons.ios_share),
            onPressed: () async {
              final file = await AppLogService.instance.exportToFile();
              if (!context.mounted) return;
              if (file == null) {
                ToastUtil.error(context, '导出日志失败');
                return;
              }
              await Share.shareXFiles([XFile(file.path)], text: '运行日志');
            },
          ),
          IconButton(
            tooltip: '清空日志',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmClear(),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          if (!AppLogService.instance.isFileLoggingEnabled)
            Container(
              width: double.infinity,
              color: AppColors.warning.withAlpha(20),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                '文件日志不可用，仅保留本次运行的内存日志',
                style: TextStyle(fontSize: 11, color: AppColors.warning),
              ),
            ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_long, size: 48, color: Colors.grey[300]),
                        const SizedBox(height: 8),
                        Text(
                          '暂无日志记录',
                          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    itemCount: entries.length,
                    itemBuilder: (context, index) => _buildEntry(entries[index], index),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('全部', null),
                const SizedBox(width: 6),
                _chip('信息', AppLogLevel.info),
                const SizedBox(width: 6),
                _chip('警告', AppLogLevel.warning),
                const SizedBox(width: 6),
                _chip('错误', AppLogLevel.error),
                const SizedBox(width: 12),
                Text(
                  '共 ${_visibleEntries.length} 条',
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _searchCtrl,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              isDense: true,
              hintText: '搜索号码、玩法或错误关键字',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _keyword.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _keyword = '');
                      },
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
            onChanged: (value) => setState(() => _keyword = value),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, AppLogLevel? level) {
    final selected = _levelFilter == level;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => setState(() => _levelFilter = level),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildEntry(AppLogEntry entry, int index) {
    final color = switch (entry.level) {
      AppLogLevel.info => AppColors.primary,
      AppLogLevel.warning => AppColors.warning,
      AppLogLevel.error => AppColors.danger,
    };
    final hasDetail = entry.detail != null && entry.detail!.isNotEmpty;
    final expanded = _expanded.contains(entry);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: hasDetail
            ? () => setState(() {
                  if (expanded) {
                    _expanded.remove(entry);
                  } else {
                    _expanded.add(entry);
                  }
                })
            : null,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: color.withAlpha(26),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      entry.level.label,
                      style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      entry.tag,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      entry.formattedTime.substring(11),
                      style: TextStyle(fontSize: 10, color: AppColors.textLight),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(entry.message, style: const TextStyle(fontSize: 12)),
              if (hasDetail)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    expanded ? entry.detail! : '点击查看详情',
                    style: TextStyle(
                      fontSize: 11,
                      color: expanded ? AppColors.textSecondary : AppColors.primary,
                      fontFamily: expanded ? 'monospace' : null,
                    ),
                    maxLines: expanded ? null : 1,
                    overflow: expanded ? null : TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空日志'),
        content: const Text('确定清空内存日志和已保存的日志文件吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确定', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      // clear 内部先同步清空内存，再异步删文件；UI 不等待磁盘 IO
      final clearFuture = AppLogService.instance.clear();
      if (!mounted) return;
      setState(() {
        _expanded.clear();
      });
      ToastUtil.success(context, '日志已清空');
      await clearFuture;
    }
  }
}