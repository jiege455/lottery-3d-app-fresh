class ChangelogEntry {
  final String entryVersion;
  final String entryBuildTime;
  final String changeSummary;

  const ChangelogEntry({
    required this.entryVersion,
    required this.entryBuildTime,
    required this.changeSummary,
  });

  factory ChangelogEntry.fromMap(Map<String, String> map) {
    final version = (map['version'] ?? '').trim();
    final buildTime = (map['buildTime'] ?? '').trim();
    final summary = (map['summary'] ?? '').trim();
    return ChangelogEntry(
      entryVersion: version.isEmpty ? 'unknown' : version,
      entryBuildTime: buildTime.isEmpty ? '—' : buildTime,
      changeSummary: summary.isEmpty ? '暂无' : summary,
    );
  }

  Map<String, String> toMap() => {
        'version': entryVersion,
        'buildTime': entryBuildTime,
        'summary': changeSummary,
      };
}