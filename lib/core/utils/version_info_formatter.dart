class VersionInfoFormatter {
  static String format({
    required String versionName,
    required String buildNumber,
    required String commitShortHash,
    required String buildTime,
  }) {
    return 'v$versionName+$buildNumber · $commitShortHash · $buildTime';
  }
}