import 'package:flutter/material.dart';
import '../../../core/constants/changelog_data.dart';
import '../../../core/theme/app_theme.dart';

class ChangelogDialog extends StatelessWidget {
  final String currentVersion;

  const ChangelogDialog({super.key, required this.currentVersion});

  @override
  Widget build(BuildContext context) {
    final entries = ChangelogData.parsedEntries;
    final currentPlain = currentVersion.startsWith('v') ? currentVersion.substring(1) : currentVersion;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      title: Row(
        children: [
          const Expanded(
            child: Text('更新日志', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: entries.isEmpty
            ? Center(
                child: Text('暂无更新日志', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              )
            : ListView.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  final isCurrent = entry.entryVersion == currentPlain ||
                      'v${entry.entryVersion}' == currentVersion;
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isCurrent ? AppColors.primaryLight : AppColors.bg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(
                          color: isCurrent ? AppColors.primary : AppColors.border,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'v${entry.entryVersion}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: isCurrent ? AppColors.primary : AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              entry.entryBuildTime,
                              style: const TextStyle(fontSize: 11, color: AppColors.textLight),
                            ),
                            if (isCurrent) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text('当前', style: TextStyle(fontSize: 10, color: Colors.white)),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          entry.changeSummary,
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.5),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}