class AppSettings {
  const AppSettings({
    this.trackingEnabled = false,
    int intervalMinutes = 60,
    this.wifiOnly = false,
    int minDistanceMeters = 0,
    this.driveFolderName = defaultDriveFolderName,
    this.driveFolderId,
    this.exportCurrentJson = true,
    this.exportHistoryJsonl = true,
    this.exportSummaryMarkdown = true,
    int summaryMaxEntries = 100,
    this.deviceLabel = '',
  }) : intervalMinutes = intervalMinutes < 15 ? 15 : intervalMinutes,
       minDistanceMeters = minDistanceMeters < 0 ? 0 : minDistanceMeters,
       summaryMaxEntries = summaryMaxEntries < 10 ? 10 : summaryMaxEntries;

  static const String defaultDriveFolderName = 'AI_Location_Context';

  final bool trackingEnabled;
  final int intervalMinutes;
  final bool wifiOnly;
  final int minDistanceMeters;
  final String driveFolderName;
  final String? driveFolderId;
  final bool exportCurrentJson;
  final bool exportHistoryJsonl;
  final bool exportSummaryMarkdown;
  final int summaryMaxEntries;
  final String deviceLabel;

  String get intervalLabel {
    if (intervalMinutes < 60) {
      return '$intervalMinutes min';
    }
    if (intervalMinutes % 60 == 0) {
      final hours = intervalMinutes ~/ 60;
      return hours == 1 ? '1 hora' : '$hours horas';
    }
    final hours = intervalMinutes ~/ 60;
    final mins = intervalMinutes % 60;
    return '${hours}h ${mins}min';
  }

  String get cleanFolderName {
    final trimmed = driveFolderName.trim();
    return trimmed.isEmpty ? defaultDriveFolderName : trimmed;
  }

  bool get hasAnyExportEnabled =>
      exportCurrentJson || exportHistoryJsonl || exportSummaryMarkdown;

  AppSettings copyWith({
    bool? trackingEnabled,
    int? intervalMinutes,
    bool? wifiOnly,
    int? minDistanceMeters,
    String? driveFolderName,
    String? driveFolderId,
    bool clearDriveFolderId = false,
    bool? exportCurrentJson,
    bool? exportHistoryJsonl,
    bool? exportSummaryMarkdown,
    int? summaryMaxEntries,
    String? deviceLabel,
  }) {
    final nextInterval = (intervalMinutes ?? this.intervalMinutes).clamp(
      15,
      10080,
    );
    final nextDistance = (minDistanceMeters ?? this.minDistanceMeters).clamp(
      0,
      50000,
    );
    final nextSummaryMax = (summaryMaxEntries ?? this.summaryMaxEntries).clamp(
      10,
      1000,
    );

    return AppSettings(
      trackingEnabled: trackingEnabled ?? this.trackingEnabled,
      intervalMinutes: nextInterval,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      minDistanceMeters: nextDistance,
      driveFolderName: driveFolderName ?? this.driveFolderName,
      driveFolderId: clearDriveFolderId
          ? null
          : (driveFolderId ?? this.driveFolderId),
      exportCurrentJson: exportCurrentJson ?? this.exportCurrentJson,
      exportHistoryJsonl: exportHistoryJsonl ?? this.exportHistoryJsonl,
      exportSummaryMarkdown:
          exportSummaryMarkdown ?? this.exportSummaryMarkdown,
      summaryMaxEntries: nextSummaryMax,
      deviceLabel: deviceLabel ?? this.deviceLabel,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'trackingEnabled': trackingEnabled,
      'intervalMinutes': intervalMinutes,
      'wifiOnly': wifiOnly,
      'minDistanceMeters': minDistanceMeters,
      'driveFolderName': driveFolderName,
      'driveFolderId': driveFolderId,
      'exportCurrentJson': exportCurrentJson,
      'exportHistoryJsonl': exportHistoryJsonl,
      'exportSummaryMarkdown': exportSummaryMarkdown,
      'summaryMaxEntries': summaryMaxEntries,
      'deviceLabel': deviceLabel,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      trackingEnabled: json['trackingEnabled'] == true,
      intervalMinutes: (json['intervalMinutes'] as num?)?.toInt() ?? 60,
      wifiOnly: json['wifiOnly'] == true,
      minDistanceMeters: (json['minDistanceMeters'] as num?)?.toInt() ?? 0,
      driveFolderName:
          (json['driveFolderName'] as String?) ?? defaultDriveFolderName,
      driveFolderId: json['driveFolderId'] as String?,
      exportCurrentJson: json['exportCurrentJson'] != false,
      exportHistoryJsonl: json['exportHistoryJsonl'] != false,
      exportSummaryMarkdown: json['exportSummaryMarkdown'] != false,
      summaryMaxEntries: (json['summaryMaxEntries'] as num?)?.toInt() ?? 100,
      deviceLabel: (json['deviceLabel'] as String?) ?? '',
    );
  }
}
