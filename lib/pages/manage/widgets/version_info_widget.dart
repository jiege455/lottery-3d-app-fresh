import 'package:flutter/material.dart';
import '../../../core/constants/build_info.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/version_info_formatter.dart';
import 'changelog_dialog.dart';

class VersionInfoWidget extends StatelessWidget {
  const VersionInfoWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final text = VersionInfoFormatter.format(
      versionName: BuildInfo.versionName,
      buildNumber: BuildInfo.buildNumber,
      commitShortHash: BuildInfo.commitShortHash,
      buildTime: BuildInfo.buildTime,
    );

    return Center(
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () {
          showDialog(
            context: context,
            builder: (_) => ChangelogDialog(
              currentVersion: 'v${BuildInfo.versionName}+${BuildInfo.buildNumber}',
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
          child: Text(
            text,
            style: const TextStyle(fontSize: 11, color: AppColors.textLight),
          ),
        ),
      ),
    );
  }
}