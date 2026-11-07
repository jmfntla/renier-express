class DataRetention {
  const DataRetention({
    required this.enabled,
    required this.settings,
    this.lastRun,
  });

  final bool enabled;
  final Map<String, int> settings;
  final RetentionRun? lastRun;

  factory DataRetention.fromJson(Map<String, dynamic> json) => DataRetention(
    enabled: json['enabled'] == true,
    settings: (json['settings'] as Map<String, dynamic>).map(
      (key, value) => MapEntry(key, (value as num).toInt()),
    ),
    lastRun: json['lastRun'] == null
        ? null
        : RetentionRun.fromJson(json['lastRun'] as Map<String, dynamic>),
  );
}

class RetentionRun {
  const RetentionRun({
    required this.finishedAt,
    required this.classes,
    this.skippedReason,
  });

  final DateTime finishedAt;
  final String? skippedReason;
  final Map<String, Map<String, dynamic>> classes;

  factory RetentionRun.fromJson(Map<String, dynamic> json) => RetentionRun(
    finishedAt: DateTime.parse(json['finishedAt'] as String),
    skippedReason: json['skippedReason'] as String?,
    classes: (json['classes'] as Map<String, dynamic>).map(
      (key, value) => MapEntry(key, Map<String, dynamic>.from(value as Map)),
    ),
  );
}

class RetentionPreview {
  const RetentionPreview(this.counts);

  final Map<String, int> counts;

  factory RetentionPreview.fromJson(Map<String, dynamic> json) =>
      RetentionPreview(
        json.map((key, value) => MapEntry(key, (value as num).toInt())),
      );
}
